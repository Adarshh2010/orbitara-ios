import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main enum PalmPhotoChecks {
    static func main() throws {
        func image(_ width: Int, _ height: Int, dark: Bool = false) -> CGImage {
            let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(CGColor(gray: dark ? 0.1 : 0.9, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: width, height: height))
            c.setFillColor(CGColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
            return c.makeImage()!
        }
        func encode(_ image: CGImage, orientation: Int = 1) -> Data {
            let data = NSMutableData()
            let d = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
            let props: [CFString: Any] = [kCGImagePropertyOrientation: orientation,
                kCGImageDestinationLossyCompressionQuality: 1.0,
                kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 25.0, kCGImagePropertyGPSLatitudeRef: "N",
                    kCGImagePropertyGPSLongitude: 88.0, kCGImagePropertyGPSLongitudeRef: "E"]]
            CGImageDestinationAddImage(d, image, props as CFDictionary)
            precondition(CGImageDestinationFinalize(d))
            return data as Data
        }
        func redAt(_ image: CGImage, x: Int, y: Int) -> Bool {
            let c = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let p = c.data!.assumingMemoryBound(to: UInt8.self)
            let i = (y * image.width + x) * 4
            return Int(p[i]) > Int(p[i + 1]) + 50 && Int(p[i]) > Int(p[i + 2]) + 50
        }
        for dark in [false, true] {
            let raw = encode(image(500, 300, dark: dark), orientation: 6)
            let originalSource = CGImageSourceCreateWithData(raw as CFData, nil)!
            let originalProps = CGImageSourceCopyPropertiesAtIndex(originalSource, 0, nil) as! [CFString: Any]
            precondition(originalProps[kCGImagePropertyGPSDictionary] != nil)
            let prepared = try PalmPhotoEncoder.prepare(raw)
            precondition(prepared.width == 300 && prepared.height == 500)
            precondition(prepared.jpeg.base64EncodedString().count < 3_000_000)
            precondition(prepared.jpeg.prefix(2) == Data([0xff, 0xd8]))
            let source = CGImageSourceCreateWithData(prepared.jpeg as CFData, nil)!
            let expected = CGImageSourceCreateThumbnailAtIndex(originalSource, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1600] as CFDictionary)!
            let actual = CGImageSourceCreateImageAtIndex(source, 0, nil)!
            for (x, y) in [(30, 50), (270, 50), (30, 450), (270, 450)] {
                precondition(redAt(expected, x: x, y: y) == redAt(actual, x: x, y: y), "Image orientation must match the preview and trace coordinates")
            }
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [CFString: Any]
            precondition(props[kCGImagePropertyGPSDictionary] == nil)
            precondition((props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1 == 1)
        }
        let large = try PalmPhotoEncoder.prepare(encode(image(3600, 2400)))
        precondition(max(large.width, large.height) <= 1600)
        for raw in [Data(), Data("not a photo".utf8), Data(count: 30_000_001), encode(image(100, 100)), encode(image(2000, 200))] {
            do { _ = try PalmPhotoEncoder.prepare(raw); preconditionFailure("An unusable image was accepted") }
            catch { }
        }
        let photo = PalmPhoto(jpeg: Data(count: 500), width: 300, height: 500)
        let session = PalmSession(owner: "reader", requestID: UUID().uuidString, createdAt: .now, photo: photo,
            userName: "Asha", gender: "", goal: "Growth", response: nil)
        precondition(session.isUsable(owner: "reader"))
        precondition(!session.isUsable(owner: "someone-else"))
        precondition(!session.isUsable(owner: "reader", now: .now.addingTimeInterval(86_401)))
        precondition(!session.isUsable(owner: "reader", now: .now.addingTimeInterval(-301)))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("palm-storage-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = PalmSessionStorage(directory: directory)
        precondition(storage.save(session))
        precondition(storage.load(uid: "reader")?.photo == photo)
        precondition(storage.load(uid: "another-reader") == nil)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        precondition(files.count == 1 && !files[0].lastPathComponent.contains("reader"))
        let old = PalmSession(owner: "reader", requestID: session.requestID, createdAt: .now.addingTimeInterval(-86_401),
            photo: photo, userName: "Asha", gender: "", goal: "", response: nil)
        try JSONEncoder().encode(old).write(to: files[0], options: .atomic)
        storage.pruneExpired()
        let remaining = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        precondition(remaining.isEmpty)
        precondition(storage.save(session))
        storage.clear(uid: "reader")
        precondition(storage.load(uid: "reader") == nil)
        print("Palm photo checks passed: size bounds, orientation, metadata removal, bright/dark photos, invalid images and account/expiry boundaries.")
    }
}
