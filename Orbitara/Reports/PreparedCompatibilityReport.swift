import Foundation
import OrbitaraCore

struct PreparedCompatibilityReport: PreparedReport {
    var kind: ReportKind { .compatibility }
    let facts: CompatFacts
    let payload: [String: Any]
    let key: String
    let preview: ReportDocument

    init?(profile: UserProfile, name: String, birthday: Date) {
        guard YourPersonStore.validate(name: name, birthday: birthday) == nil,
              let year = Int(profile.birthYear) else { return nil }
        let partnerDate = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: birthday)
        let date = String(format: "%04d-%02d-%02d", year, profile.birthMonth, profile.birthDay)
        let otherDate = String(format: "%04d-%02d-%02d", partnerDate.year ?? 0, partnerDate.month ?? 0, partnerDate.day ?? 0)
        guard let user = ReportFacts.shared.chart(name: profile.name, birthDate: date,
            time24: profile.birthTime, zoneId: profile.timeZoneId,
            latitude: profile.latitude.map { KotlinDouble(double: $0) }, longitude: profile.longitude.map { KotlinDouble(double: $0) }),
              let partner = ReportFacts.shared.chart(name: YourPersonStore.cleanName(name), birthDate: otherDate,
                time24: nil, zoneId: nil, latitude: nil, longitude: nil) else { return nil }
        let facts = ReportFacts.shared.compatibility(user: user, partner: partner, locale: Locale.current.identifier.replacingOccurrences(of: "_", with: "-"))
        guard let data = ReportFacts.shared.json(f: facts).data(using: .utf8),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let key = ReportArchive.key(facts: payload),
              let document = Self.document(facts: facts, prose: nil), document.isComplete else { return nil }
        self.facts = facts
        self.payload = payload
        self.key = key
        preview = document.preview
    }

    static func document(facts: CompatFacts, prose: [String: Any]?) -> ReportDocument? {
        let json = prose.flatMap { try? JSONSerialization.data(withJSONObject: $0) }.flatMap { String(data: $0, encoding: .utf8) }
        return ReportContent.shared.document(facts: facts, proseJson: json).data(using: .utf8)
            .flatMap { try? JSONDecoder().decode(ReportDocument.self, from: $0) }
    }

    func document(prose: [String: Any]?) -> ReportDocument? { Self.document(facts: facts, prose: prose) }
}

