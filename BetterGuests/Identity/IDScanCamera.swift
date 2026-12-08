import AVFoundation
import BetterGuestsUI
import Observation
import SwiftUI
import UIKit
import Vision

struct IDScanView: View {
    let side: IDSide
    let finish: (UIImage?) -> Void

    @State private var scanner: IDScanner
    @State private var taken: UIImage?
    @State private var hintHeight: CGFloat = 0

    init(side: IDSide, finish: @escaping (UIImage?) -> Void) {
        self.side = side
        self.finish = finish
        _scanner = State(initialValue: IDScanner(side: side))
    }

    var body: some View {
        VStack(spacing: BGSpace.control) {
            header
            stage
                .clipShape(RoundedRectangle(cornerRadius: BGRadius.photo, style: .continuous))
            controls
        }
        .padding(16)
        .padding(.top, 8)
        .foregroundStyle(BGColor.ink)
        .presentationDetents([.large])
        .presentationBackground(BGColor.ground)
        .presentationCornerRadius(BGRadius.sheet)
        .presentationDragIndicator(.visible)
        .task { await scanner.start() }
        .onDisappear { scanner.stop() }
        .onChange(of: scanner.shot) { _, shot in
            guard let shot else { return }
            taken = shot
            scanner.stop()
            AccessibilityNotification.Announcement("Photo taken").post()
        }
        .onChange(of: scanner.hint) { _, hint in
            AccessibilityNotification.Announcement(hint).post()
        }
    }

    private var header: some View {
        Text(side.title)
            .font(BGFont.sans(18, weight: .semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 52)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(alignment: .trailing) { BGCloseButton { finish(nil) } }
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var stage: some View {
        if let taken {
            IDTakenPhoto(image: taken, label: "Your \(side.name.lowercased()) photo")
        } else {
            ZStack {
                IDScanPreview(scanner: scanner)
                IDScanOverlay(side: side, isLocked: scanner.isLocked, isCaptured: scanner.isCaptured)
            }
            .overlay {
                if !scanner.isDenied { hint }
            }
            .background(Color.black)
        }
    }

    private var hint: some View {
        GeometryReader { proxy in
            let belowOutline = IDFraming.guide(in: proxy.size, side: side).maxY + 16
            IDScanHint(text: scanner.hint)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { hintHeight = $0 }
                .frame(maxWidth: .infinity)
                .offset(y: min(belowOutline, proxy.size.height - hintHeight - 8))
        }
    }

    @ViewBuilder private var controls: some View {
        if let taken {
            BGButton("Use this photo", variant: .accent, fullWidth: true) { finish(taken) }
            BGButton("Retake", variant: .secondary, fullWidth: true) {
                self.taken = nil
                Task { await scanner.start() }
            }
        } else if scanner.isDenied {
            Text("Allow the camera in Settings, or choose a photo instead.")
                .font(BGFont.sans(15))
            BGButton("Open Settings", variant: .accent, fullWidth: true) {
                if let settings = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(settings)
                }
            }
        } else {
            BGButton("Take photo", variant: .accent, fullWidth: true) { scanner.capture() }
        }
    }
}

private struct IDScanPreview: UIViewRepresentable {
    let scanner: IDScanner

    func makeUIView(context: Context) -> Surface {
        let surface = Surface()
        surface.video.session = scanner.session
        surface.video.videoGravity = .resizeAspectFill
        surface.onLayout = { [scanner] layer in scanner.lay(out: layer) }
        return surface
    }

    func updateUIView(_ surface: Surface, context: Context) {}

    final class Surface: UIView {
        override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        var video: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var onLayout: ((AVCaptureVideoPreviewLayer) -> Void)?

        override func layoutSubviews() {
            super.layoutSubviews()
            video.connection?.videoRotationAngle = 90
            onLayout?(video)
        }
    }
}

@MainActor
@Observable
final class IDScanner {
    private(set) var hint: String
    private(set) var isLocked = false
    private(set) var isCaptured = false
    private(set) var isDenied = false
    private(set) var shot: UIImage?

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let side: IDSide
    @ObservationIgnored private var rules: IDAutoCapture
    @ObservationIgnored private let engine: IDCameraEngine
    @ObservationIgnored private weak var preview: AVCaptureVideoPreviewLayer?
    @ObservationIgnored private var armedAt = Date.distantFuture
    @ObservationIgnored private var isCapturing = false
    @ObservationIgnored private var reveal: Task<Void, Never>?

    private static let settle: TimeInterval = 0.9
    private static let capturedHold = Duration.milliseconds(700)

    init(side: IDSide) {
        self.side = side
        let rules = IDAutoCapture(side: side)
        self.rules = rules
        hint = rules.hint
        engine = IDCameraEngine(side: side)
    }

    func start() async {
        shot = nil
        isCapturing = false
        isCaptured = false
        rules.reset()
        publish()
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            isDenied = true
            return
        }
        isDenied = false
        armedAt = Date().addingTimeInterval(Self.settle)
        engine.onSubject = { [weak self] subject, picture in
            Task { @MainActor in self?.see(subject, picture: picture) }
        }
        engine.onPhoto = { [weak self] image in
            Task { @MainActor in self?.receive(image) }
        }
        engine.start(session)
    }

    func stop() {
        armedAt = .distantFuture
        reveal?.cancel()
        engine.stop(session)
    }

    func lay(out layer: AVCaptureVideoPreviewLayer) {
        preview = layer
    }

    func capture() {
        guard !isCapturing, let preview else { return }
        isCapturing = true
        let guide = IDFraming.guide(in: preview.bounds.size, side: side)
        let crop = preview.metadataOutputRectConverted(fromLayerRect: IDFraming.cropArea(around: guide))
        engine.capture(cropping: crop)
    }

    private func see(_ subject: CGRect?, picture: CGSize) {
        guard !isCapturing, Date() >= armedAt, let stage = preview?.bounds.size, stage.width > 0 else { return }
        let found = subject.map { IDFraming.onStage($0, picture: picture, stage: stage) }
        let ready = rules.see(found, guide: IDFraming.guide(in: stage, side: side))
        if ready {
            isLocked = true
            capture()
        } else {
            publish()
        }
    }

    private func publish() {
        hint = rules.hint
        isLocked = rules.sighting == .steady
    }

    private func receive(_ image: UIImage?) {
        guard let image else {
            isCapturing = false
            publish()
            BGErrorToast.show("We couldn’t take that photo. Try again.")
            return
        }
        isLocked = true
        isCaptured = true
        hint = "Got it"
        reveal = Task {
            try? await Task.sleep(for: Self.capturedHold)
            guard !Task.isCancelled else { return }
            shot = image
        }
    }
}

private final class IDCameraEngine: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate,
    AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    var onSubject: ((CGRect?, CGSize) -> Void)?
    var onPhoto: ((UIImage?) -> Void)?

    private let side: IDSide
    private let queue = DispatchQueue(label: "com.betterguests.id-camera")
    private let photos = AVCapturePhotoOutput()
    private let frames = AVCaptureVideoDataOutput()
    private var isConfigured = false
    private var crop = CGRect(x: 0, y: 0, width: 1, height: 1)
    private var analyzedAt = Date.distantPast

    private static let analysisInterval: TimeInterval = 0.15

    init(side: IDSide) {
        self.side = side
    }

    func start(_ session: AVCaptureSession) {
        queue.async { [self] in
            if !isConfigured { isConfigured = configure(session) }
            if isConfigured, !session.isRunning { session.startRunning() }
        }
    }

    func stop(_ session: AVCaptureSession) {
        queue.async {
            if session.isRunning { session.stopRunning() }
        }
    }

    func capture(cropping area: CGRect) {
        queue.async { [self] in
            guard photos.connection(with: .video) != nil else {
                onPhoto?(nil)
                return
            }
            crop = area
            photos.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    private func configure(_ session: AVCaptureSession) -> Bool {
        let position: AVCaptureDevice.Position = side == .selfie ? .front : .back
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(input), session.canAddOutput(photos), session.canAddOutput(frames) else { return false }
        session.addInput(input)
        session.addOutput(photos)
        session.addOutput(frames)
        frames.alwaysDiscardsLateVideoFrames = true
        frames.setSampleBufferDelegate(self, queue: queue)
        frames.connection(with: .video)?.videoRotationAngle = 90
        photos.connection(with: .video)?.videoRotationAngle = 90
        return true
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard Date().timeIntervalSince(analyzedAt) >= Self.analysisInterval,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        analyzedAt = Date()
        let picture = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        onSubject?(subject(in: buffer), picture)
    }

    private func subject(in buffer: CVPixelBuffer) -> CGRect? {
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer)
        if side == .selfie {
            let faces = VNDetectFaceRectanglesRequest()
            try? handler.perform([faces])
            return faces.results?.map(\.boundingBox).max { $0.width < $1.width }
        }
        let cards = VNDetectRectanglesRequest()
        cards.minimumAspectRatio = 0.5
        cards.maximumAspectRatio = 0.85
        cards.minimumSize = 0.3
        cards.minimumConfidence = 0.5
        cards.quadratureTolerance = 25
        cards.maximumObservations = 0
        try? handler.perform([cards])
        return cards.results?.max { area(of: $0.boundingBox) < area(of: $1.boundingBox) }?.boundingBox
    }

    private func area(of box: CGRect) -> CGFloat { box.width * box.height }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else {
            onPhoto?(nil)
            return
        }
        onPhoto?(image.cropped(toSensorArea: crop))
    }
}

private extension UIImage {
    func cropped(toSensorArea area: CGRect) -> UIImage {
        guard let cgImage else { return self }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        let pixels = CGRect(
            x: area.minX * width,
            y: area.minY * height,
            width: area.width * width,
            height: area.height * height
        ).integral
        guard let cut = cgImage.cropping(to: pixels) else { return self }
        return UIImage(cgImage: cut, scale: scale, orientation: imageOrientation)
    }
}
