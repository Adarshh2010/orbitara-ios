import CoreText
import SwiftUI
import UIKit

/// The Android app's type (theme/Type.kt), on the same font files.
///
/// DM Sans, Cormorant Garamond and Newsreader are variable fonts. Android pins their weight and
/// optical-size axes per style rather than letting the system fake weights from the default
/// instance (DM Sans' default is its 9pt caption cut, Cormorant's is Light), so this does the same
/// through Core Text variation attributes. Sizes follow Dynamic Type the way Android's sp follow the
/// system font scale.
enum OrbitaraFace: Hashable {
    /// DM Sans at its text optical size (opsz 14): everything the reader operates.
    case sans
    /// DM Sans at opsz 32: prices, big numerals, sheet titles.
    case displaySans
    /// Cormorant Garamond: anything the reader is told.
    case serif
    /// Newsreader at opsz 16: the "how this is made" notes and the day's reading.
    case note
    /// Newsreader Medium at opsz 36: titles of the notes.
    case noteTitle
    /// Cinzel: the wordmark, and nothing else.
    case wordmark
    /// Degrees and coordinates.
    case mono

    fileprivate var postScriptName: String? {
        switch self {
        case .sans, .displaySans: "DMSans-9ptRegular"
        case .serif: "CormorantGaramond-Light"
        case .note, .noteTitle: "Newsreader16pt-Regular"
        case .wordmark: "Cinzel-Regular"
        case .mono: nil
        }
    }

    fileprivate var opticalSize: CGFloat? {
        switch self {
        case .sans: 14
        case .displaySans: 32
        case .note: 16
        case .noteTitle: 36
        case .serif, .wordmark, .mono: nil
        }
    }

    /// Cinzel ships one static weight; asking for others would make iOS fake them.
    fileprivate var isVariable: Bool { self != .wordmark && self != .mono }
}

/// Font weights as Android's FontWeight values, which are the fonts' `wght` axis values.
enum OrbitaraWeight: CGFloat {
    case light = 300
    case regular = 400
    case medium = 500
    case semibold = 600
    case bold = 700
}

enum OrbitaraFont {
    private static let weightAxis = NSNumber(value: 0x7767_6874) // 'wght'
    private static let opticalSizeAxis = NSNumber(value: 0x6F70_737A) // 'opsz'

    /// Legacy emphasis for the other bundled faces. Cormorant uses its actual italic below.
    private static let fakeItalic = CGAffineTransform(a: 1, b: 0, c: 0.25, d: 1, tx: 0, ty: 0)

    private struct Key: Hashable {
        let face: OrbitaraFace
        let weight: OrbitaraWeight
        let size: CGFloat
        let italic: Bool
    }

    private static var cache: [Key: UIFont] = [:]

    static func uiFont(_ face: OrbitaraFace, _ weight: OrbitaraWeight, size: CGFloat, italic: Bool = false) -> UIFont {
        let key = Key(face: face, weight: weight, size: size, italic: italic)
        if let font = cache[key] { return font }

        let font: UIFont
        if face == .serif {
            let attributes = Dictionary(uniqueKeysWithValues: SerifTypeface.attributes(weight: weight.rawValue, italic: italic)
                .map { (UIFontDescriptor.AttributeName(rawValue: $0.key), $0.value) })
            font = UIFont(descriptor: UIFontDescriptor(fontAttributes: attributes), size: size)
        } else if let name = face.postScriptName {
            var attributes: [UIFontDescriptor.AttributeName: Any] = [.name: name]
            if face.isVariable {
                var axes: [NSNumber: NSNumber] = [weightAxis: NSNumber(value: Double(weight.rawValue))]
                if let opsz = face.opticalSize {
                    axes[opticalSizeAxis] = NSNumber(value: Double(opsz))
                }
                attributes[UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)] = axes
            }
            if italic {
                attributes[.matrix] = fakeItalic
            }
            font = UIFont(descriptor: UIFontDescriptor(fontAttributes: attributes), size: size)
        } else {
            font = .monospacedSystemFont(ofSize: size, weight: UIFont.Weight(weight))
        }
        cache[key] = font
        return font
    }

    /// A one-off size outside the named styles, still on the right axes.
    static func custom(_ face: OrbitaraFace, _ weight: OrbitaraWeight = .regular, size: CGFloat, italic: Bool = false) -> Font {
        Font(uiFont(face, weight, size: UIFontMetrics.default.scaledValue(for: size), italic: italic))
    }

    static func serif(_ size: CGFloat, _ weight: OrbitaraWeight = .regular) -> Font {
        custom(.serif, weight, size: OrbitaraScale.snap(size))
    }

    static func sans(_ size: CGFloat, _ weight: OrbitaraWeight = .regular) -> Font {
        custom(.sans, weight, size: OrbitaraScale.snap(size))
    }
}

/// The one type scale both apps set text in: 12, 13, 15, 16, 18, 21, 24, 30, 40, 44.
///
/// Every size asked for through `serif`, `sans` or a named style's `size` lands on the nearest
/// step, so no page can drift to a size of its own and nothing is set smaller than 12. Drawn
/// pieces that must fit a fixed space (chart wheels, card faces, the film) use `custom`, which
/// takes the size as given. Sizes above 50 are display numerals and pass through.
enum OrbitaraScale {
    static func snap(_ size: CGFloat) -> CGFloat {
        switch size {
        case ..<12.5: 12
        case ..<14: 13
        case ..<15.5: 15
        case ..<17: 16
        case ..<19.5: 18
        case ..<22.5: 21
        case ..<27: 24
        case ..<35: 30
        case ..<42: 40
        case ..<50: 44
        default: size
        }
    }
}

private extension UIFont.Weight {
    init(_ weight: OrbitaraWeight) {
        switch weight {
        case .light: self = .light
        case .regular: self = .regular
        case .medium: self = .medium
        case .semibold: self = .semibold
        case .bold: self = .bold
        }
    }
}

/// A named text style from the Android app: face, weight, size, line height and tracking.
struct OrbitaraTextStyle {
    let face: OrbitaraFace
    let weight: OrbitaraWeight
    let size: CGFloat
    let lineHeight: CGFloat
    let tracking: CGFloat
    var italic = false

    // theme/Type.kt, Orbitara's own styles
    static let eyebrow = Self(face: .sans, weight: .medium, size: 12, lineHeight: 15, tracking: 1.8)
    static let wordmark = Self(face: .wordmark, weight: .medium, size: 18, lineHeight: 23, tracking: 5)
    static let ritual = Self(face: .serif, weight: .medium, size: 21, lineHeight: 30, tracking: 0.1, italic: true)
    /// Upright serif for names, section headings and values; ritual is the italic accent.
    static let editorialTitle = Self(face: .serif, weight: .regular, size: 21, lineHeight: 30, tracking: 0.1)
    static let technical = Self(face: .mono, weight: .medium, size: 12, lineHeight: 16, tracking: 0.5)
    static let heroHeadline = Self(face: .serif, weight: .regular, size: 30, lineHeight: 36, tracking: -0.5)
    static let embrace = Self(face: .sans, weight: .medium, size: 16, lineHeight: 22, tracking: 0)
    static let embraceLabel = Self(face: .sans, weight: .regular, size: 13, lineHeight: 16, tracking: 0.8)
    static let question = Self(face: .serif, weight: .regular, size: 18, lineHeight: 26, tracking: 0.1)
    static let numeric = Self(face: .sans, weight: .semibold, size: 21, lineHeight: 25, tracking: -0.2)

    // theme/Type.kt, the Material scale
    static let displayLarge = Self(face: .sans, weight: .bold, size: 30, lineHeight: 36, tracking: -0.4)
    static let displayMedium = Self(face: .sans, weight: .bold, size: 30, lineHeight: 36, tracking: -0.3)
    static let displaySmall = Self(face: .sans, weight: .semibold, size: 24, lineHeight: 30, tracking: -0.2)
    static let headlineLarge = Self(face: .sans, weight: .semibold, size: 21, lineHeight: 27, tracking: -0.2)
    static let headlineMedium = Self(face: .sans, weight: .semibold, size: 21, lineHeight: 26, tracking: -0.15)
    static let headlineSmall = Self(face: .sans, weight: .semibold, size: 16, lineHeight: 21, tracking: -0.2)
    static let titleLarge = Self(face: .sans, weight: .semibold, size: 21, lineHeight: 26, tracking: -0.15)
    static let titleMedium = Self(face: .sans, weight: .semibold, size: 16, lineHeight: 21, tracking: -0.2)
    static let titleSmall = Self(face: .sans, weight: .semibold, size: 15, lineHeight: 20, tracking: -0.1)
    static let bodyLarge = Self(face: .sans, weight: .regular, size: 16, lineHeight: 24, tracking: -0.1)
    static let bodyMedium = Self(face: .sans, weight: .regular, size: 15, lineHeight: 22, tracking: 0)
    static let bodySmall = Self(face: .sans, weight: .regular, size: 13, lineHeight: 19, tracking: 0)
    static let labelLarge = Self(face: .sans, weight: .medium, size: 15, lineHeight: 20, tracking: 0)
    static let labelMedium = Self(face: .sans, weight: .medium, size: 12, lineHeight: 16, tracking: 0.1)
    static let labelSmall = Self(face: .sans, weight: .regular, size: 12, lineHeight: 15, tracking: 0.2)

    // ui/home/today/TodayDesign.kt
    static let todayBody = Self(face: .sans, weight: .regular, size: 16, lineHeight: 25, tracking: 0.1)
    static let todayReading = Self(face: .note, weight: .regular, size: 18, lineHeight: 28, tracking: 0)
    static let todayCaption = Self(face: .sans, weight: .regular, size: 13, lineHeight: 19, tracking: 0.1)

    func weight(_ weight: OrbitaraWeight) -> Self {
        Self(face: face, weight: weight, size: size, lineHeight: lineHeight, tracking: tracking, italic: italic)
    }

    func size(_ size: CGFloat, lineHeight: CGFloat? = nil) -> Self {
        let snapped = OrbitaraScale.snap(size)
        let leading = (lineHeight ?? self.lineHeight * size / self.size) * snapped / size
        return Self(face: face, weight: weight, size: snapped, lineHeight: leading, tracking: tracking, italic: italic)
    }
}

private struct OrbitaraTextStyleModifier: ViewModifier {
    let style: OrbitaraTextStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        let metrics = UIFontMetrics.default
        let size = metrics.scaledValue(for: style.size, compatibleWith: traits)
        let lineHeight = metrics.scaledValue(for: style.lineHeight, compatibleWith: traits)
        let font = OrbitaraFont.uiFont(style.face, style.weight, size: size, italic: style.italic)
        content
            .font(Font(font))
            .tracking(style.tracking)
            .lineSpacing(max(0, lineHeight - font.lineHeight))
    }
}

extension View {
    /// Sets one of the Android app's named text styles.
    func textStyle(_ style: OrbitaraTextStyle) -> some View {
        modifier(OrbitaraTextStyleModifier(style: style))
    }
}
