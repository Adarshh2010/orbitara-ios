import CoreFoundation
import Foundation

/// The backup and the account's identity mirror have both carried birth details.
enum CloudProfileDecoder {
    static func profile(from fields: [String: Any], fallbackName: String? = nil) -> UserProfile? {
        guard let name = text(fields, "profile_name", "name") ?? fallbackName.flatMap(nonemptyText),
              let date = birthDate(in: fields) else { return nil }
        var value = UserProfile()
        value.name = name
        value.birthYear = String(date.year)
        value.birthMonth = date.month
        value.birthDay = date.day
        value.birthTime = text(fields, "profile_birthTime", "birthTime") ?? ""
        value.birthPlace = text(fields, "profile_birthPlace", "birthPlace") ?? ""
        value.gender = text(fields, "profile_gender", "gender") ?? ""
        value.professionalStatus = text(fields, "profile_prof_status", "professionalStatus") ?? ""
        value.coreFocus = text(fields, "profile_coreFocus", "coreFocus") ?? ""
        value.lifeScore = integer(fields["profile_lifeScore"]).flatMap { (0...10).contains($0) ? $0 : nil } ?? -1
        return value
    }

    static func restore(backup: [String: Any], mirror: [String: Any], fallbackName: String?) -> ProfileReadResult {
        // A name by itself is not a profile. Prefer an intact backup, then a valid mirror.
        let accountName = fallbackName.flatMap(nonemptyText) ?? "Reader"
        if let value = profile(from: backup, fallbackName: text(mirror, "profile_name", "name") ?? accountName) {
            return .profile(value)
        }
        if let value = profile(from: mirror, fallbackName: text(backup, "profile_name", "name") ?? accountName) {
            return .profile(value)
        }
        // Incomplete birth fields are evidence that a profile may exist. Keep recovery open.
        let birthKeys = ["profile_birthDate", "birthDate", "dateOfBirth",
                         "profile_birthDay", "profile_birthMonth", "profile_birthYear",
                         "birthDay", "birthMonth", "birthYear",
                         "profile_birthTime", "profile_birthPlace", "birthTime", "birthPlace"]
        return birthKeys.contains { key in
            [backup[key], mirror[key]].contains { value in
                guard let value, !(value is NSNull) else { return false }
                if let value = value as? String { return nonemptyText(value) != nil }
                return true
            }
        } ? .failed : .missing
    }

    private struct BirthDate {
        let year: Int
        let month: Int
        let day: Int

        init?(year: Int?, month: Int?, day: Int?) {
            guard let year, let month, let day,
                  UserProfile.isValidBirthDate(year: year, month: month, day: day) else { return nil }
            self.year = year
            self.month = month
            self.day = day
        }
    }

    private static func birthDate(in fields: [String: Any]) -> BirthDate? {
        for prefix in ["profile_", ""] {
            if let date = BirthDate(year: integer(fields[prefix + "birthYear"]),
                                    month: integer(fields[prefix + "birthMonth"]),
                                    day: integer(fields[prefix + "birthDay"])) { return date }
        }
        for key in ["profile_birthDate", "birthDate", "dateOfBirth"] {
            guard let raw = text(fields, key) else { continue }
            let parts = raw.split(separator: "-", omittingEmptySubsequences: false)
            guard parts.count == 3, parts[0].count == 4 else { continue }
            if let date = BirthDate(year: Int(parts[0]), month: Int(parts[1]), day: Int(parts[2])) { return date }
        }
        return nil
    }

    private static func integer(_ value: Any?) -> Int? {
        if let raw = value as? String { return Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
        return value as? Int
    }

    private static func text(_ fields: [String: Any], _ keys: String...) -> String? {
        for key in keys {
            if let raw = fields[key] as? String, let value = nonemptyText(raw) { return value }
        }
        return nil
    }

    private static func nonemptyText(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
