import CoreText
import Foundation

/// Shared by UIKit's font descriptor and the file-based rendering checks. These are the actual
/// bundled variable fonts; the italic has its own letterforms rather than a skewed upright.
nonisolated enum SerifTypeface {
    static func attributes(weight: CGFloat, italic: Bool) -> [String: Any] {
        [
            kCTFontNameAttribute as String: italic ? "CormorantGaramond-LightItalic" : "CormorantGaramond-Light",
            kCTFontVariationAttribute as String: [NSNumber(value: 0x7767_6874): NSNumber(value: Double(weight))]
        ]
    }
}
