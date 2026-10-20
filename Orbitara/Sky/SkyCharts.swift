import SwiftUI
import UIKit

/// One constellation's patch of real sky (Android: SkyChart), from Resources/Sky/sky_charts.json:
/// the Yale Bright Star catalogue via d3-celestial (BSD), in plate-width units.
struct SkyChart {
    /// x, y, magnitude per star.
    let stars: [Float]
    /// x1, y1, x2, y2 per line of the surrounding sky.
    let lines: [Float]
    /// x1, y1, x2, y2 per line of the constellation itself.
    let own: [Float]
    let ownLengths: [Float]
    let ownTotal: Float

    init(stars: [Float], lines: [Float], own: [Float]) {
        self.stars = stars
        self.lines = lines
        self.own = own
        ownLengths = stride(from: 0, to: own.count - 3, by: 4).map { i in
            let dx = own[i + 2] - own[i]
            let dy = own[i + 3] - own[i + 1]
            // Plate-width units; only the ratios matter for tracing.
            return max((dx * dx + dy * dy).squareRoot(), 1e-4)
        }
        ownTotal = ownLengths.reduce(0, +)
    }
}

/// The charts, parsed once, and which plates have already drawn themselves this session.
enum SkyCharts {
    private static let charts: [String: SkyChart] = {
        guard let url = Bundle.main.url(forResource: "sky_charts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]]
        else { return [:] }
        func floats(_ any: Any?) -> [Float] { (any as? [NSNumber])?.map(\.floatValue) ?? [] }
        return root.mapValues { SkyChart(stars: floats($0["s"]), lines: floats($0["l"]), own: floats($0["p"])) }
    }()

    private static var revealed: Set<String> = []

    static func chart(_ key: String) -> SkyChart? { charts[key] }
    static func hasRevealed(_ key: String) -> Bool { revealed.contains(key) }
    static func markRevealed(_ key: String) { revealed.insert(key) }
}

/// Every engraved figure in the app (Android: SkyPlate). Hevelius's atlas (1690, public domain);
/// a night plate printed in ivory and a day plate in sepia ink.
enum SkyPlate: String, CaseIterable {
    case aries, taurus, gemini, cancer, leo, virgo, libra, scorpio, sagittarius, capricorn, aquarius, pisces
    /// Ask: the swan, the messenger.
    case cygnus
    /// Journal: the winged horse of the Muses.
    case pegasus
    /// Explore: the ship Argo.
    case argo
    /// Profile: the seated queen.
    case cassiopeia
    /// Tarot: the dragon that guards the pole.
    case draco
    /// Everywhere else: the hunter, the constellation most people can find.
    case orion

    /// The plate for a Sun sign name, matched on its first three letters as Android does.
    static func forSign(_ name: String) -> SkyPlate? {
        let n = name.trimmingCharacters(in: .whitespaces).lowercased()
        return allCases.prefix(12).first { n.hasPrefix(String($0.rawValue.prefix(3))) }
    }

    private static var images: [String: UIImage] = [:]

    func image(dark: Bool) -> UIImage? {
        let name = dark ? "engraving_\(rawValue)" : "engraving_\(rawValue)_ink"
        if let cached = Self.images[name] { return cached }
        guard let path = Bundle.main.path(forResource: name, ofType: "webp"),
              let image = UIImage(contentsOfFile: path)?.withRenderingMode(.alwaysTemplate)
        else { return nil }
        Self.images[name] = image
        return image
    }
}

/// Where the plate sits. Offsets are in plate widths; the sky around it follows.
enum SkyPlacement {
    /// Top right, behind a large title, cropped by the edge. Home, Journal, Profile.
    case headerEnd
    /// Top left, mirrored composition. Explore.
    case headerStart
    /// Middle of the page, where an empty conversation or a centred title sits.
    case center
    /// The whole figure, small and centred, for a short strip such as an offer sheet's art.
    case vignette
    /// The whole figure, large and centred from the top of its box: a page's one picture.
    case feature
    /// Lower half: for screens whose top is busy.
    case low
    /// Bottom left, cropped by the edge: the quieter second plate of a page.
    case footerStart
    /// Bottom right, mirrored.
    case footerEnd

    var widthFraction: CGFloat {
        switch self {
        case .headerEnd, .headerStart: 0.80
        case .center: 0.86
        case .vignette: 0.40
        case .feature: 0.74
        case .low: 0.90
        case .footerStart, .footerEnd: 0.72
        }
    }

    var alignX: CGFloat {
        switch self {
        case .headerEnd, .footerEnd: 1
        case .headerStart, .footerStart: 0
        case .center, .vignette, .feature, .low: 0.5
        }
    }

    var offsetX: CGFloat {
        switch self {
        case .headerEnd: 0.14
        case .headerStart: -0.16
        case .center, .vignette, .feature: 0
        case .low: 0.06
        case .footerStart: -0.20
        case .footerEnd: 0.18
        }
    }

    var topFraction: CGFloat {
        switch self {
        case .center: 0.24
        case .low: 0.48
        case .footerStart, .footerEnd: 0.56
        default: 0
        }
    }

    var topOffset: CGFloat {
        switch self {
        case .headerEnd: 30
        case .headerStart: 40
        case .vignette: 6
        case .feature: 4
        default: 0
        }
    }

    var isLower: Bool { self == .footerStart || self == .footerEnd || self == .low }
}

/// Animation curves the Android sky uses.
enum SkyEasing {
    /// CubicBezierEasing(0.22, 1, 0.36, 1): the reveal.
    static func reveal(_ t: CGFloat) -> CGFloat { cubicBezier(t, 0.22, 1, 0.36, 1) }

    /// Compose's cubic-bezier easing: y for a given x on the curve through (0,0) and (1,1).
    static func cubicBezier(_ x: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> CGFloat {
        let x = min(max(x, 0), 1)
        func bez(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat {
            3 * a * (1 - t) * (1 - t) * t + 3 * b * (1 - t) * t * t + t * t * t
        }
        var lo: CGFloat = 0
        var hi: CGFloat = 1
        for _ in 0 ..< 24 {
            let mid = (lo + hi) / 2
            if bez(mid, x1, x2) < x { lo = mid } else { hi = mid }
        }
        return bez((lo + hi) / 2, y1, y2)
    }
}
