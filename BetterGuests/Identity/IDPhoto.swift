import UIKit

enum IDPhoto {
    static let contentType = "image/jpeg"
    static let maximumBytes = 10 << 20
    static let maximumEdge: CGFloat = 2560

    static func fitted(_ size: CGSize) -> CGSize {
        let scale = min(1, maximumEdge / max(size.width, size.height, 1))
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }
}

extension UIImage {
    func uploadJPEG() -> Data? {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        let target = IDPhoto.fitted(pixels)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let data = UIGraphicsImageRenderer(size: target, format: format).jpegData(withCompressionQuality: 0.86) { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
        return data.count <= IDPhoto.maximumBytes ? data : nil
    }
}
