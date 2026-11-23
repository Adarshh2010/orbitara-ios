import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main enum SerifTypefaceChecks {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for name in ["cormorantgaramond_regular.ttf", "cormorantgaramond_italic.ttf"] {
            var error: Unmanaged<CFError>?
            precondition(CTFontManagerRegisterFontsForURL(root.appendingPathComponent(name) as CFURL, .process, &error), "Bundled font registration failed")
        }
        func font(_ size: CGFloat, _ weight: CGFloat, _ italic: Bool) -> CTFont {
            CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(SerifTypeface.attributes(weight: weight, italic: italic) as CFDictionary), size, nil)
        }
        for weight: CGFloat in [300, 400, 500, 600, 700] {
            for italic in [false, true] {
                let actual = font(24, weight, italic)
                let name = CTFontCopyPostScriptName(actual) as String
                precondition(name.hasPrefix("CormorantGaramond-") && name.contains("Italic") == italic, "Font silently fell back: \(name)")
                precondition(CTFontGetSymbolicTraits(actual).contains(.traitItalic) == italic)
                precondition(CTFontGetMatrix(actual).isIdentity, "The italic must not be synthesized with a skew matrix")
                let axes = CTFontCopyVariation(actual) as? [NSNumber: NSNumber]
                let available = CTFontCopyVariationAxes(actual) as! [[String: Any]]
                let weightAxis = available.first { ($0[kCTFontVariationAxisIdentifierKey as String] as? NSNumber)?.intValue == 0x7767_6874 }!
                precondition((weightAxis[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber)?.intValue == 300)
                precondition((weightAxis[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber)?.intValue == 700)
                // Core Text omits axes still at the font's default (Light = 300).
                let applied = axes?[NSNumber(value: 0x7767_6874)] ?? weightAxis[kCTFontVariationAxisDefaultValueKey as String] as! NSNumber
                precondition(applied.doubleValue == Double(weight), "Weight axis was not applied: requested \(weight), \(name), \(String(describing: axes))")
                let source = CTFontCopyAttribute(actual, kCTFontURLAttribute) as! URL
                precondition(source.lastPathComponent == (italic ? "cormorantgaramond_italic.ttf" : "cormorantgaramond_regular.ttf"))
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Your day · café · résumé", attributes: [.init(kCTFontAttributeName as String): actual]))
                let runs = CTLineGetGlyphRuns(line) as! [CTRun]
                precondition(runs.allSatisfy { run in
                    let attributes = CTRunGetAttributes(run) as NSDictionary
                    let runFont = attributes[kCTFontAttributeName] as! CTFont
                    return (CTFontCopyFamilyName(runFont) as String) == "Cormorant Garamond"
                }, "Ordinary reading text unexpectedly used fallback glyphs")
            }
        }
        func outline(_ actual: CTFont) -> CGPath {
            var character = UniChar(97), glyph = CGGlyph()
            precondition(CTFontGetGlyphsForCharacters(actual, &character, &glyph, 1))
            return CTFontCreatePathForGlyph(actual, glyph, nil)!
        }
        let upright = outline(font(40, 500, false)), italic = outline(font(40, 500, true))
        var skew = CGAffineTransform(a: 1, b: 0, c: 0.25, d: 1, tx: 0, ty: 0)
        precondition(italic != upright && italic != upright.copy(using: &skew), "Real italic letterforms must differ from the old synthetic slant")

        let width = 1360, height = 720
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.textMatrix = .identity
        for dark in [false, true] {
            let left: CGFloat = dark ? 680 : 0
            let paper = dark ? CGColor(red: 0.07, green: 0.075, blue: 0.08, alpha: 1) : CGColor(red: 0.97, green: 0.96, blue: 0.93, alpha: 1)
            let ink = dark ? CGColor(red: 0.92, green: 0.9, blue: 0.85, alpha: 1) : CGColor(red: 0.16, green: 0.15, blue: 0.12, alpha: 1)
            context.setFillColor(paper); context.fill(CGRect(x: left, y: 0, width: 680, height: CGFloat(height)))
            func draw(_ words: String, _ actual: CTFont, _ top: CGFloat) {
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: words,
                    attributes: [.init(kCTFontAttributeName as String): actual, .init(kCTForegroundColorAttributeName as String): ink]))
                precondition(CTLineGetTypographicBounds(line, nil, nil, nil) < 592, "Proof text exceeds its column")
                context.textPosition = CGPoint(x: left + 44, y: CGFloat(height) - top)
                CTLineDraw(line, context)
            }
            draw(dark ? "DARK · BUNDLED FONT PROOF" : "LIGHT · BUNDLED FONT PROOF", CTFontCreateWithName("Helvetica" as CFString, 13, nil), 42)
            draw("Your chart, your story", font(36, 400, false), 106)
            draw("Real italic · medium · 20 pt", CTFontCreateWithName("Helvetica" as CFString, 13, nil), 162)
            draw("What is asking for your attention today?", font(20, 500, true), 201)
            draw("Real italic · medium · 26 pt", CTFontCreateWithName("Helvetica" as CFString, 13, nil), 258)
            draw("A little space to begin again.", font(26, 500, true), 304)
            draw("Larger reading accent · 36 pt", CTFontCreateWithName("Helvetica" as CFString, 13, nil), 365)
            draw("One good thing that happened", font(36, 500, true), 422)
            draw("Upright heading · regular · 26 pt", CTFontCreateWithName("Helvetica" as CFString, 13, nil), 483)
            draw("The sky now", font(26, 400, false), 529)
            draw("Accents · medium italic · 24 pt", CTFontCreateWithName("Helvetica" as CFString, 13, nil), 590)
            draw("Your day · café · résumé", font(24, 500, true), 637)
        }
        let image = context.makeImage()!
        let file = output.appendingPathComponent("serif-light-dark.png")
        let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        precondition(CGImageDestinationFinalize(destination))
        print("Serif checks passed: bundled registration, upright/real-italic selection, all five weight axes, unskewed distinct glyph outlines, Latin accents and light/dark rendering. Proof: \(file.path)")
    }
}
