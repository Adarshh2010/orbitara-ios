import Foundation

/// A named reference location for a geographic time zone, not the reader's location.
nonisolated struct SkyHorizon: Equatable, Sendable {
    let label: String
    let latitude: Double
    let longitude: Double

    private static let bundled: [String: Self] = {
        guard let url = Bundle.main.url(forResource: "moon_horizons", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        return catalog(from: text)
    }()

    static func reference(for zone: TimeZone) -> Self? { bundled[zone.identifier] }

    static func catalog(from text: String) -> [String: Self] {
        var locations: [String: Self] = [:]
        for line in text.split(whereSeparator: \.isNewline) where line.first != "#" {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 4, !fields[0].isEmpty, !fields[1].isEmpty,
                  let latitude = Double(fields[2]), (-90...90).contains(latitude),
                  let longitude = Double(fields[3]), (-180...180).contains(longitude) else { continue }
            locations[String(fields[0])] = Self(label: String(fields[1]), latitude: latitude, longitude: longitude)
        }
        return locations
    }
}
