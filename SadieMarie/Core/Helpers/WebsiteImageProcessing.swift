import CoreGraphics
import UIKit

enum WebsiteImageProcessing {
    /// Longest edge of a cropped upload, in pixels. Keeps iPhone photos
    /// under the server's 4.5MB function limit.
    private static let maxPixelEdge: CGFloat = 2400
    private static let maxJPEGBytes = 3_500_000

    static func jpegData(from image: UIImage, quality: CGFloat = 0.88) -> Data? {
        let bounded = image.bounded(maxPixelEdge: maxPixelEdge)
        var q = quality
        var data = bounded.jpegData(compressionQuality: q)
        while let current = data, current.count > maxJPEGBytes, q > 0.5 {
            q -= 0.12
            data = bounded.jpegData(compressionQuality: q)
        }
        return data
    }

    /// Renders the visible region inside an aspect-ratio crop frame.
    static func croppedJPEGData(
        from image: UIImage,
        aspectRatio: CGFloat,
        scale: CGFloat,
        offset: CGSize,
        cropSize: CGSize,
        compressionQuality: CGFloat = 0.88
    ) -> Data? {
        let cropped = croppedImage(
            from: image,
            aspectRatio: aspectRatio,
            scale: scale,
            offset: offset,
            cropSize: cropSize
        )
        return jpegData(from: cropped, quality: compressionQuality)
    }

    static func croppedImage(
        from image: UIImage,
        aspectRatio: CGFloat,
        scale: CGFloat,
        offset: CGSize,
        cropSize: CGSize
    ) -> UIImage {
        let normalized = image.normalizedOrientation()
        let longest = max(cropSize.width, cropSize.height)
        let pixelScale = min(3, maxPixelEdge / max(longest, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = pixelScale
        let renderer = UIGraphicsImageRenderer(size: cropSize, format: format)
        return renderer.image { context in
            context.cgContext.translateBy(x: cropSize.width / 2 + offset.width, y: cropSize.height / 2 + offset.height)
            context.cgContext.scaleBy(x: scale, y: scale)
            let drawSize = fittedSize(for: normalized.size, in: cropSize)
            normalized.draw(
                in: CGRect(
                    x: -drawSize.width / 2,
                    y: -drawSize.height / 2,
                    width: drawSize.width,
                    height: drawSize.height
                )
            )
        }
    }

    static func cropFrameSize(
        aspectRatio: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat
    ) -> CGSize {
        guard aspectRatio > 0 else { return CGSize(width: maxWidth, height: maxWidth) }

        if aspectRatio >= 1 {
            let width = maxWidth
            let height = width / aspectRatio
            if height <= maxHeight {
                return CGSize(width: width, height: height)
            }
            let fittedHeight = maxHeight
            return CGSize(width: fittedHeight * aspectRatio, height: fittedHeight)
        }

        let height = min(maxHeight, maxWidth / aspectRatio)
        return CGSize(width: height * aspectRatio, height: height)
    }

    private static func fittedSize(for imageSize: CGSize, in cropSize: CGSize) -> CGSize {
        let widthScale = cropSize.width / max(imageSize.width, 1)
        let heightScale = cropSize.height / max(imageSize.height, 1)
        let fill = max(widthScale, heightScale)
        return CGSize(width: imageSize.width * fill, height: imageSize.height * fill)
    }
}

private extension UIImage {
    func bounded(maxPixelEdge: CGFloat) -> UIImage {
        let pixelWidth = size.width * scale
        let pixelHeight = size.height * scale
        let longest = max(pixelWidth, pixelHeight)
        guard longest > maxPixelEdge, longest > 0 else { return self }
        let ratio = maxPixelEdge / longest
        let target = CGSize(width: pixelWidth * ratio, height: pixelHeight * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    func normalizedOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
