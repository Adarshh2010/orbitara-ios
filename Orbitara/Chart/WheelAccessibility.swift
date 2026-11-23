import Foundation

/// Spoken facts for the same valid bodies the wheel draws. Does not infer missing houses.
nonisolated enum WheelAccessibility {
    static func planetLabel(_ body: WheelBody, displayName: String? = nil) -> String? {
        let name = (displayName ?? body.name).trimmingCharacters(in: .whitespacesAndNewlines)
        guard body.isPlottable, !name.isEmpty else { return nil }
        let longitude = norm360(body.longitude)
        let sign = ZodiacNames.western[Int(longitude / 30) % 12]
        let degrees = Int(longitude.truncatingRemainder(dividingBy: 30))
        var facts = ["\(name) in \(sign)", "\(degrees) \(degrees == 1 ? "degree" : "degrees")"]
        if (1...12).contains(body.house) { facts.append("House \(body.house)") }
        if body.isRetrograde, !["rahu", "ketu"].contains(body.name.lowercased()) {
            facts.append("Retrograde")
        }
        return facts.joined(separator: ". ")
    }

    static func summary(title: String, bodies: [WheelBody]) -> String {
        var words = [title]
        for name in ["Sun", "Moon"] {
            if let body = bodies.first(where: { $0.isPlottable && $0.name.lowercased() == name.lowercased() }) {
                let sign = ZodiacNames.western[Int(norm360(body.longitude) / 30) % 12]
                words.append("\(name) in \(sign)")
            }
        }
        return words.joined(separator: ". ") + "."
    }
}
