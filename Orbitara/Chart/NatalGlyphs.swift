import Foundation

nonisolated enum NatalGlyphs {
    static let signs = ["♈", "♉", "♊", "♋", "♌", "♍", "♎", "♏", "♐", "♑", "♒", "♓"].map { $0 + "\u{FE0E}" }

    /// Text presentation of a planet glyph (never the emoji form).
    static func glyph(for name: String) -> String {
        let g = switch name.trimmingCharacters(in: .whitespaces).lowercased() {
        case "sun": "☉"
        case "moon": "☽"
        case "mercury": "☿"
        case "venus": "♀"
        case "mars": "♂"
        case "jupiter": "♃"
        case "saturn": "♄"
        case "uranus": "♅"
        case "neptune": "♆"
        case "pluto": "♇"
        case "rahu", "north node": "☊"
        case "ketu", "south node": "☋"
        default: "•"
        }
        return g + "\u{FE0E}"
    }

}
