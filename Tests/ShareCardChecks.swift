import CoreGraphics
import CoreText
import Foundation
import ImageIO

@MainActor private final class ImageHarness {
    var uid = "reader-A"
    var continuations: [CheckedContinuation<Data, Error>] = []
    var choices: [ShareImageOptions] = []
    func draw(_ options: ShareImageOptions) async throws -> Data {
        choices.append(options)
        return try await withCheckedThrowingContinuation { continuations.append($0) }
    }
}
@main enum ShareCardChecks {
    @MainActor static func main() async throws {
        let fixtures = URL(fileURLWithPath: CommandLine.arguments[1]), output = URL(fileURLWithPath: CommandLine.arguments[2]), root = URL(fileURLWithPath: CommandLine.arguments[3])
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for name in ["cormorantgaramond_regular.ttf", "dmsans_regular.ttf", "cinzel_regular.ttf"] {
            CTFontManagerRegisterFontsForURL(root.appendingPathComponent("Fonts").appendingPathComponent(name) as CFURL, .process, nil)
        }
        let fonts = ShareCardRenderer.Fonts(display: CTFontCreateWithName("CormorantGaramond-Light" as CFString, 1, nil), sans: CTFontCreateWithName("DMSans-9ptRegular" as CFString, 1, nil), mark: CTFontCreateWithName("Cinzel-Regular" as CFString, 1, nil))
        let logoURL = root.deletingLastPathComponent().appendingPathComponent("Assets.xcassets/OrbitaraLogo.imageset/orbitara_logo_white.png")
        let logo = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(logoURL as CFURL, nil)!, 0, nil)
        func decodeImage(_ bytes: Data) -> CGImage { CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(bytes as CFData, nil)!, 0, nil)! }
        func rgba(_ image: CGImage) -> Data {
            let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return Data(bytes: context.data!, count: image.width * image.height * 4)
        }
        for index in 0..<10 {
            let spec = try JSONDecoder().decode(ShareCardSpec.self, from: Data(contentsOf: fixtures.appendingPathComponent("card-\(index).json")))
            for night in [true, false] {
                let assets = ShareCardRenderer.Assets.load(root: root, names: [spec.plate, spec.secondaryPlate], night: night, fonts: fonts, logo: logo)
                precondition(assets.charts[spec.plate] != nil && assets.plates[spec.plate] != nil, "Approved sky/engraving missing")
                var story: CGImage?
                for post in [false, true] {
                    let result = try ShareCardRenderer.render(spec, night: night, post: post, assets: assets)
                    let image = decodeImage(result.png)
                    precondition(image.width == 1080 && image.height == (post ? 1350 : 1920))
                    precondition(result.png.count < 10_000_000 && result.text.count >= 4)
                    for item in result.text {
                        precondition(item.rect.minX >= 90 && item.rect.maxX <= 984 && item.rect.minY >= 250 && item.rect.maxY <= 1580, "Text outside story/post safe band: \(item.words)")
                    }
                    for i in result.text.indices { for j in result.text.indices where j > i {
                        precondition(!result.text[i].rect.intersects(result.text[j].rect), "Overlapping text: \(result.text[i].words) / \(result.text[j].words)")
                    } }
                    if post, let story {
                        // Decode into the same explicit RGBA format; ImageIO's lazy providers
                        // need not expose the same byte layout for two different PNGs.
                        let expected = rgba(story.cropping(to: CGRect(x: 0, y: 240, width: 1080, height: 1350))!), actual = rgba(image)
                        for y in [0, 40, 300, 640, 1000, 1349] { for x in [0, 96, 540, 983, 1079] { for channel in 0..<4 {
                            let offset = (y * 1080 + x) * 4 + channel
                            precondition(abs(Int(expected[offset]) - Int(actual[offset])) <= 1, "Post must preserve the story safe-band crop")
                        } } }
                    } else { story = image }
                    if spec.kind == .journal { precondition(result.text.contains { $0.words == spec.headline }, "Every selected journal character must survive rendering") }
                    if spec.kind == .day {
                        for pick in spec.picks ?? [] {
                            precondition(result.text.contains { $0.words == pick.label.uppercased() })
                            precondition(result.text.contains { $0.words == pick.value }, "Typical daily picks must survive rendering in full")
                        }
                        precondition(!result.text.contains { $0.words == "LEAN INTO" || $0.words == "LET GO OF" })
                        if let focus = spec.dayFocus, !focus.isEmpty { precondition(result.text.contains { $0.words == focus }) }
                    }
                    let forbidden = ["Priya Shah", "Rohan Mehta", "26 October 2026"]
                    precondition(!result.text.contains { item in forbidden.contains(where: item.words.contains) })
                    let name = "\(index)-\(night ? "night" : "day")-\(post ? "post" : "story").png"
                    try result.png.write(to: output.appendingPathComponent(name))
                }
            }
        }
        // Actual production model races, with suspended fake rendering and no file operation.
        let h = ImageHarness(), bytes = Data("chosen-image".utf8)
        let model = ShareImageModel(owner: h.uid, options: .init(), account: { h.uid }, render: h.draw)
        func waitForDraw() async {
            for _ in 0..<1000 { if !h.continuations.isEmpty { return }; await Task.yield() }
            preconditionFailure("Renderer did not start")
        }
        let stale = Task { await model.refresh() }; await waitForDraw()
        var edited = model.options; edited.includeNames = true; model.select(edited)
        h.continuations.removeFirst().resume(returning: bytes); await stale.value
        precondition(model.image == nil && !model.working)
        let fresh = Task { await model.refresh() }; await waitForDraw()
        await model.refresh(); precondition(h.choices.count == 2, "Repeated taps must coalesce")
        h.continuations.removeFirst().resume(returning: bytes); await fresh.value
        precondition(model.image == bytes && !model.working)
        let changed = Task { await model.refresh() }; await waitForDraw()
        h.uid = "reader-B"; model.cancel(); h.continuations.removeFirst().resume(returning: bytes); await changed.value
        precondition(model.image == nil && !model.isCurrent)
        h.uid = "reader-A"
        let cancelled = Task { await model.refresh() }; await waitForDraw(); cancelled.cancel()
        h.continuations.removeFirst().resume(returning: bytes); await cancelled.value
        precondition(model.image == nil && !model.working)
        let failure = Task { await model.refresh() }; await waitForDraw()
        h.continuations.removeFirst().resume(throwing: CocoaError(.fileReadUnknown)); await failure.value
        precondition(model.image == nil && model.message != nil)
        let retry = Task { await model.refresh() }; await waitForDraw()
        h.continuations.removeFirst().resume(returning: bytes); await retry.value
        precondition(model.image == bytes && model.message == nil && !model.working)
        print("Share card checks passed: 40 real day/night/story/post renders, current daily picks/focus, approved assets, safe nonoverlapping text, exact post crop, journal character preservation, long names and privacy, plus option/account/cancellation/duplicate/retry races. No emulator, real share, Photos or production file operation was used. Proofs: \(output.path)")
    }
}
