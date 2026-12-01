import BetterGuestsUI
import SwiftUI
import UIKit

extension UIImage {
    func uploadJPEG() -> Data? {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        let target = TripPhoto.fitted(pixels)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let data = UIGraphicsImageRenderer(size: target, format: format).jpegData(withCompressionQuality: 0.86) { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
        return data.count <= TripPhoto.maximumBytes ? data : nil
    }
}

struct PhotoCapture: View {
    let task: TripCashback.Task
    let isSending: Bool
    let skip: () -> Void
    let use: (Data) -> Void

    @State private var draft = LaunchOptions.flag("photo") ? UIImage.bundled("chore-kitchen.png") : nil
    @State private var showsCamera = false

    private static let outlineInset = 0.08

    private var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    var body: some View {
        VStack(spacing: BGSpace.control) {
            frame
            VStack(alignment: .leading, spacing: 6) {
                Text(task.label)
                    .font(BGFont.sans(22, weight: .medium, relativeTo: .title2))
                    .accessibilityAddTraits(.isHeader)
                note(task.hint)
                note(task.instructions)
                example
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            controls
        }
        .foregroundStyle(BGColor.ink)
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker { image in
                if let image { draft = image }
                showsCamera = false
            }
            .ignoresSafeArea()
        }
        .onChange(of: task.key) { draft = nil }
    }

    private var frame: some View {
        BGColor.sand
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                if let draft {
                    Image(uiImage: draft)
                        .resizable()
                        .scaledToFill()
                        .accessibilityLabel(Text("Your photo for \(task.label.lowercased())"))
                } else {
                    GeometryReader { proxy in
                        TaskOutline(taskKey: task.key)
                            .padding(.horizontal, proxy.size.width * Self.outlineInset)
                            .padding(.vertical, proxy.size.height * Self.outlineInset)
                    }
                    .opacity(0.75)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: BGRadius.photo, style: .continuous))
            .frame(maxHeight: 360)
            .opacity(isSending ? 0.7 : 1)
    }

    @ViewBuilder
    private func note(_ text: String?) -> some View {
        if let text, !text.isEmpty {
            Text(text).font(BGFont.sans(15)).foregroundStyle(BGColor.ink2)
        }
    }

    @ViewBuilder
    private var example: some View {
        if let url = task.exampleUrl.flatMap(URL.init(string:)) {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                BGSkeleton(height: 120, radius: BGRadius.chip)
            }
            .frame(maxHeight: 160)
            .clipShape(RoundedRectangle(cornerRadius: BGRadius.chip, style: .continuous))
            .accessibilityLabel(Text("Your host’s example of \(task.label.lowercased())"))
            Text("Your host’s example").font(BGFont.sans(13)).foregroundStyle(BGColor.ink3)
        }
    }

    @ViewBuilder
    private var controls: some View {
        if let draft {
            BGButton("Use this photo", isLoading: isSending, fullWidth: true) {
                if let data = draft.uploadJPEG() {
                    use(data)
                } else {
                    BGErrorToast.show("That photo is too large. Take another.")
                }
            }
            BGButton("Retake", variant: .ghost, size: .md) {
                self.draft = nil
            }
            .disabled(isSending)
        } else {
            BGButton("Open camera", fullWidth: true, action: openCamera)
            BGButton("Skip this one", variant: .ghost, size: .md, action: skip)
        }
    }

    private func openCamera() {
        if hasCamera {
            showsCamera = true
        } else {
            BGErrorToast.show("Camera did not open. Check this phone’s camera.")
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var useFrontCamera = false
    let finish: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        if useFrontCamera, UIImagePickerController.isCameraDeviceAvailable(.front) { picker.cameraDevice = .front }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (UIImage?) -> Void

        init(finish: @escaping (UIImage?) -> Void) {
            self.finish = finish
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            finish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            finish(nil)
        }
    }
}
