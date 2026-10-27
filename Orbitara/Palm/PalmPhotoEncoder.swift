import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Downsamples before decoding full-resolution pixels, applies EXIF orientation, flattens
/// transparency, then writes a fresh JPEG without source GPS, EXIF or camera metadata.
nonisolated enum PalmPhotoEncoder {
    enum Failure: LocalizedError {
        case tooLarge, unreadable, dimensions
        var errorDescription: String? {
            switch self {
            case .tooLarge: "That photo is too large. Please choose a smaller photo."
            case .unreadable: "That photo couldn’t be opened. Please choose another one."
            case .dimensions: "Choose a clear photo at least 200 pixels wide and high, with your open palm filling the frame."
            }
        }
    }

    static func prepare(_ data: Data) throws -> PalmPhoto {
        guard data.count <= 30_000_000 else { throw Failure.tooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0, width * height <= 100_000_000 else { throw Failure.unreadable }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1600,
            kCGImageSourceShouldCacheImmediately: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw Failure.unreadable }
        let ratio = Double(image.width) / Double(image.height)
        guard image.width >= 200, image.height >= 200, (0.4...2.5).contains(ratio) else { throw Failure.dimensions }
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw Failure.unreadable }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(rect)
        context.draw(image, in: rect)
        guard let flat = context.makeImage() else { throw Failure.unreadable }
        for quality in [0.85, 0.7, 0.55, 0.4] {
            let result = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else { throw Failure.unreadable }
            CGImageDestinationAddImage(destination, flat, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { throw Failure.unreadable }
            if result.length <= 2_100_000 {
                return PalmPhoto(jpeg: result as Data, width: image.width, height: image.height)
            }
        }
        throw Failure.tooLarge
    }
}
