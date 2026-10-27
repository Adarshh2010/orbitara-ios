import AppKit
import Foundation
import SwiftUI

@main enum SkyActivityRenderChecks {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1]), output = URL(fileURLWithPath: CommandLine.arguments[2])
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let moon = try JSONDecoder().decode([SkyLiveSnapshot].self, from: Data(contentsOf: folder.appendingPathComponent("moon.json")))
        let windows = try JSONDecoder().decode([SkyLiveSnapshot].self, from: Data(contentsOf: folder.appendingPathComponent("windows.json")))
        let moments = try JSONDecoder().decode([SkyLiveSnapshot].self, from: Data(contentsOf: folder.appendingPathComponent("moments.json")))
        let cases: [(String, SkyLiveSnapshot, Bool, CGFloat, DynamicTypeSize)] = [
            ("moon", moon[0], false, 393, .large),
            ("window-small", windows[0], false, 320, .large),
            ("stale-peak", moments[0], true, 393, .large),
            ("meteor-night", windows.last!, false, 393, .large),
            ("moon-large-text", moon[0], false, 320, .accessibility1),
        ]
        for (name, state, stale, width, type) in cases {
            let card = SkyActivityCard(snapshot: state, stale: stale, now: state.capturedDate)
                .frame(width: width).background(Palette.night).environment(\.colorScheme, .dark).dynamicTypeSize(type)
            let renderer = ImageRenderer(content: card); renderer.scale = 2
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
                  let png = bitmap.representation(using: .png, properties: [:]) else { preconditionFailure("Could not render \(name)") }
            try png.write(to: output.appendingPathComponent(name + ".png"))
            print("\(name): \(image.size.width) × \(image.size.height) points")
            precondition(abs(image.size.width - width) < 1 && image.size.height <= 160, "Live Activity exceeds Lock Screen height: \(name)")
        }
        print("Five native component renders fit the Lock Screen budget. These are host fixture proofs, not ActivityKit runtime checks.")
    }
}
