import UIKit
import Vision

/// 第一版的照片判断。产品说明允许用简单判断：太小，或没有人脸，就视为不合格。
/// 是否正面只能做到「检测到人脸」。以后换成服务端判断时，页面仍走「上传试妆照片」。
@MainActor
enum TryOnPhotoCheck {
    static func evaluate(jpeg: Data) -> TryOnPhotoResult {
        guard let image = UIImage(data: jpeg) else {
            return .unclear
        }
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        guard min(pixelWidth, pixelHeight) >= 180 else {
            return .unclear
        }
        guard let prepared = normalized(image, maxSide: 1024), let cgImage = prepared.cgImage else {
            return .unclear
        }
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return .unclear
        }
        let faces = request.results ?? []
        return faces.isEmpty ? .unclear : .accepted
    }

    /// 先把方向摆正并缩小，避免直接拿原图做人脸检测。
    private static func normalized(_ image: UIImage, maxSide: CGFloat) -> UIImage? {
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        guard pixelWidth > 1, pixelHeight > 1 else { return nil }
        let longest = max(pixelWidth, pixelHeight)
        let ratio = min(1, maxSide / longest)
        let size = CGSize(width: floor(pixelWidth * ratio), height: floor(pixelHeight * ratio))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
