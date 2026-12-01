import BetterGuestsUI
import PhotosUI
import SwiftUI
import UIKit

enum CropShape: Equatable {
    case avatar
    case banner

    var aspect: CGFloat { self == .avatar ? 1 : 3 }
    var outputWidth: CGFloat { self == .avatar ? 800 : 1800 }
    var title: String { self == .avatar ? "Change your photo" : "Change your banner" }
}

/// Pan and zoom geometry kept apart from the view so it can be tested.
struct CropFrame: Equatable {
    let image: CGSize
    let window: CGSize

    var fillScale: CGFloat { max(window.width / image.width, window.height / image.height) }

    func clamped(offset: CGSize, zoom: CGFloat) -> CGSize {
        let scale = fillScale * max(zoom, 1)
        let overflowX = max(image.width * scale - window.width, 0) / 2
        let overflowY = max(image.height * scale - window.height, 0) / 2
        return CGSize(
            width: min(max(offset.width, -overflowX), overflowX),
            height: min(max(offset.height, -overflowY), overflowY)
        )
    }

    /// The part of the image, in image points, that sits inside the window.
    func visibleRect(offset: CGSize, zoom: CGFloat) -> CGRect {
        let scale = fillScale * max(zoom, 1)
        let moved = clamped(offset: offset, zoom: zoom)
        let width = window.width / scale
        let height = window.height / scale
        return CGRect(
            x: (image.width - width) / 2 - moved.width / scale,
            y: (image.height - height) / 2 - moved.height / scale,
            width: width,
            height: height
        )
    }
}

extension UIImage {
    func normalized() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in draw(at: .zero) }
    }

    func cropped(_ rect: CGRect, outputWidth: CGFloat, aspect: CGFloat) -> Data? {
        let upright = normalized()
        let width = min(outputWidth, rect.width * upright.scale)
        let output = CGSize(width: width.rounded(), height: (width / aspect).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let factor = output.width / rect.width
        return UIGraphicsImageRenderer(size: output, format: format).jpegData(withCompressionQuality: 0.86) { _ in
            upright.draw(in: CGRect(
                x: -rect.minX * factor,
                y: -rect.minY * factor,
                width: upright.size.width * factor,
                height: upright.size.height * factor
            ))
        }
    }
}

struct ImageCropper: View {
    let image: UIImage
    let shape: CropShape
    let save: (Data) async throws -> Void
    let cancel: () -> Void

    @State private var zoom: CGFloat = 1
    @State private var settledZoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var settledOffset: CGSize = .zero
    @State private var isSaving = false
    @State private var failure: String?
    @State private var window = CGSize(width: 300, height: 300)

    private let upright: UIImage

    init(image: UIImage, shape: CropShape, save: @escaping (Data) async throws -> Void, cancel: @escaping () -> Void) {
        self.image = image
        self.shape = shape
        self.save = save
        self.cancel = cancel
        upright = image.normalized()
    }

    var body: some View {
        VStack(spacing: BGSpace.card) {
            Text(shape.title)
                .font(BGFont.sans(20, weight: .semibold, relativeTo: .title3))
                .accessibilityAddTraits(.isHeader)
            GeometryReader { proxy in
                let window = windowSize(in: proxy.size)
                let frame = CropFrame(image: upright.size, window: window)
                let _ = DispatchQueue.main.async { if self.window != window { self.window = window } }
                ZStack {
                    Image(uiImage: upright)
                        .resizable()
                        .frame(
                            width: upright.size.width * frame.fillScale * zoom,
                            height: upright.size.height * frame.fillScale * zoom
                        )
                        .offset(frame.clamped(offset: offset, zoom: zoom))
                        .frame(width: window.width, height: window.height)
                        .clipShape(shape == .avatar ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 12)))
                        .overlay {
                            (shape == .avatar ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 12)))
                                .stroke(.white.opacity(0.9), lineWidth: 2)
                        }
                        .contentShape(Rectangle())
                        .gesture(drag(frame).simultaneously(with: pinch))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onChange(of: proxy.size) { _, _ in offset = .zero; settledOffset = .zero }
            }
            .frame(height: shape == .avatar ? 320 : 200)
            Slider(value: $zoom, in: 1...4)
                .accessibilityLabel(Text("Zoom"))
                .onChange(of: zoom) { _, value in settledZoom = value }
            if let failure { BGBanner(.error, message: failure) }
            HStack(spacing: 12) {
                BGButton("Cancel", variant: .secondary, fullWidth: true) { cancel() }
                BGButton("Save", isLoading: isSaving, fullWidth: true) { Task { await commit() } }
            }
        }
        .padding(20)
        .background(BGColor.ground)
    }

    private func windowSize(in available: CGSize) -> CGSize {
        let width = min(available.width, shape == .avatar ? 300 : 340)
        return CGSize(width: width, height: width / shape.aspect)
    }

    private func drag(_ frame: CropFrame) -> some Gesture {
        DragGesture()
            .onChanged { value in
                offset = CGSize(
                    width: settledOffset.width + value.translation.width,
                    height: settledOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                settledOffset = frame.clamped(offset: offset, zoom: zoom)
                offset = settledOffset
            }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { zoom = min(max(settledZoom * $0.magnification, 1), 4) }
            .onEnded { _ in settledZoom = zoom }
    }

    private func commit() async {
        isSaving = true
        failure = nil
        defer { isSaving = false }
        let frame = CropFrame(image: upright.size, window: window)
        let rect = frame.visibleRect(offset: offset, zoom: zoom)
        guard let data = upright.cropped(rect, outputWidth: shape.outputWidth, aspect: shape.aspect),
              data.count <= ProfileImage.maximumBytes else {
            failure = "That picture is too large. Pick a smaller one."
            return
        }
        do {
            try await save(data)
        } catch is CancellationError {
        } catch {
            failure = ProfileImage.describe(error)
        }
    }
}
