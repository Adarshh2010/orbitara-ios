import Foundation

/// The reader, as the Android app stores them (data/UserProfile.kt).
///
/// Birth year and time are strings because that is how onboarding collects them: the time can be
/// "unknown", and both travel to the backend as typed.
struct UserProfile: Codable, Equatable {
    var name = ""
    var birthDay = 0
    var birthMonth = 0
    var birthYear = ""
    var birthTime = ""
    var birthPlace = ""
    var gender = ""
    var professionalStatus = ""
    var coreFocus = ""
    var latitude: Double?
    var longitude: Double?
    /// The birth place's time zone, from the place search. Android looks it up when casting.
    var timeZoneId: String?
    var avatarId = ""
    var lifeScore = -1
}

/// Trimmed, with runs of spaces collapsed (Android: normalizeDisplayName).
func normalizeDisplayName(_ raw: String) -> String {
    raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
}

/// Up to two initials, or "?" (Android: initialsFor).
func initials(for name: String) -> String {
    let letters = normalizeDisplayName(name)
        .split(separator: " ")
        .prefix(2)
        .compactMap { $0.first?.uppercased() }
        .joined()
    return letters.isEmpty ? "?" : letters
}

extension UserProfile {
    var hasValidBirthDate: Bool {
        Self.isValidBirthDate(year: Int(birthYear), month: birthMonth, day: birthDay)
    }

    static func isValidBirthDate(year: Int?, month: Int, day: Int) -> Bool {
        guard let year, (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return DateComponents(year: year, month: month, day: day).isValidDate(in: calendar)
    }

    var mayAddBirthTime: Bool {
        let value = birthTime.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || value.caseInsensitiveCompare("unknown") == .orderedSame
    }

    var mayAddBirthPlace: Bool {
        guard !birthPlace.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let latitude, latitude.isFinite, (-90...90).contains(latitude),
              let longitude, longitude.isFinite, (-180...180).contains(longitude),
              let timeZoneId, TimeZone(identifier: timeZoneId) != nil else { return true }
        return false
    }
}
