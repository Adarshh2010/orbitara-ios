import Foundation
import OrbitaraCore

/// A confirmed civil date stays attached to this reading even if the device changes time zone.
struct CompatibilitySubject {
    let name: String
    let day: Int
    let month: Int
    let year: Int
    /// Optional: with both, the full report reads their exact Moon (as on Android).
    var time: String? = nil
    var place: BirthPlace? = nil

    init?(name: String, birthday: Date) {
        let date = Calendar(identifier: .gregorian).dateComponents([.day, .month, .year], from: birthday)
        self.init(name: name, date: date)
    }

    init?(name: String, date: DateComponents) {
        let calendar = Calendar(identifier: .gregorian)
        guard date.isValidDate(in: calendar), let birthday = calendar.date(from: date),
              let day = date.day, let month = date.month, let year = date.year else { return nil }
        guard YourPersonStore.validate(name: name, birthday: birthday) == nil else { return nil }
        self.name = YourPersonStore.cleanName(name)
        self.day = day
        self.month = month
        self.year = year
    }

    init(person: YourPersonStore.Person) {
        name = person.name
        day = person.day
        month = person.month
        year = person.year
        time = person.birthTime
        place = person.place
    }

    var dateKey: String { String(format: "%04d-%02d-%02d", year, month, day) }
    var sign: String { SunSign.name(month: month, day: day) }
    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }

    func westernChart() -> WesternChart? {
        ReportFacts.shared.chart(name: name, birthDate: dateKey,
            time24: place == nil ? nil : time, zoneId: place?.timeZoneId,
            latitude: place.map { KotlinDouble(double: $0.latitude) },
            longitude: place.map { KotlinDouble(double: $0.longitude) })
    }
}

struct CompatibilityMatch {
    let profile: UserProfile
    let subject: CompatibilitySubject
    let userSign: String
    let reading: CompatibilityReading
    let story: MatchStory.Story?
    /// The Moons they were born under: from the chart where the birth minute is known, else the date.
    let moons: (yours: BirthMoon, theirs: BirthMoon)?

    init?(profile: UserProfile, subject: CompatibilitySubject) {
        guard let userSign = Self.readerSign(profile: profile) else { return nil }
        let reading = CompatibilityEngine.shared.read(
            userSign: userSign, partnerSign: subject.sign,
            userDay: Int32(profile.birthDay), userMonth: Int32(profile.birthMonth),
            partnerDay: Int32(subject.day), partnerMonth: Int32(subject.month)
        )
        let chart = profile.mayAddBirthTime ? nil : ChartSnapshotBridge.calculate(ChartBirthInput(profile)).map(CastChart.init)
        let yours = BirthMoon(chart: chart) ?? Int(profile.birthYear).flatMap { BirthMoon(year: $0, month: profile.birthMonth, day: profile.birthDay) }
        if let yours, let theirs = BirthMoon(year: subject.year, month: subject.month, day: subject.day) { moons = (yours, theirs) }
        else { moons = nil }
        self.profile = profile
        self.subject = subject
        self.userSign = userSign
        self.reading = reading
        story = MatchStory.shared.build(userName: profile.name, partnerName: subject.name,
            userSign: userSign, partnerSign: subject.sign, reading: reading)
    }

    static func readerSign(profile: UserProfile) -> String? {
        let month = profile.birthMonth
        let day = profile.birthDay
        // Use a leap year to validate month and day when the reader's birth year is unavailable.
        guard (1 ... 12).contains(month), (1 ... 31).contains(day) else { return nil }
        let calendar = Calendar(identifier: .gregorian)
        let year = Int(profile.birthYear) ?? 2000
        guard (1900 ... calendar.component(.year, from: .now)).contains(year),
              DateComponents(year: year, month: month, day: day).isValidDate(in: calendar) else { return nil }
        return SunSign.name(profile: profile)
    }
}
