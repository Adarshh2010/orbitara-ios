import Foundation

@main enum TodayMoonPlanChecks {
    static func main() {
        let iso = ISO8601DateFormatter()
        let zone = TimeZone(identifier: "America/New_York")!
        let locations = SkyHorizon.catalog(from: try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8))
        let newYork = locations[zone.identifier]!
        precondition(newYork.label == "New York" && newYork.latitude == 40.714167)
        precondition(newYork == locations["US/Eastern"] && newYork == SkyHorizon.reference(for: zone))
        precondition(locations["Asia/Calcutta"] == locations["Asia/Kolkata"])
        precondition(locations["Asia/Calcutta"]?.label == "Kolkata")
        precondition(locations["Europe/London"]?.longitude == -0.125278)
        precondition(locations["Etc/UTC"] == nil && locations["EST"] == nil && locations["GMT+05:30"] == nil)
        precondition(SkyHorizon.catalog(from: "Bad/Latitude\tCity\tnan\t10\nBad/Longitude\tCity\t30\t181").isEmpty)
        let fixtures = [
            ("2026-03-08T16:00:00Z", "2026-03-09T01:00:00Z", "2026-03-08T02:00:00Z", 23.0),
            ("2026-11-01T17:00:00Z", "2026-11-02T02:00:00Z", "2026-11-01T01:00:00Z", 25.0),
        ]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        for (reference, tonight, last, elapsedHours) in fixtures {
            let now = iso.date(from: reference)!
            let plan = TodayMoonPlan(now: now, zone: zone, horizon: newYork)
            let dates = (0..<7).compactMap { plan.evening(nightsAgo: $0) }
            precondition(plan.horizon == newYork && dates.count == 7 && Set(dates).count == 7)
            precondition(dates == dates.sorted(by: >))
            precondition(dates[0] == iso.date(from: tonight) && dates[1] == iso.date(from: last))
            precondition(dates[0].timeIntervalSince(dates[1]) == elapsedHours * 3600)
            precondition(dates.allSatisfy { calendar.component(.hour, from: $0) == 21 })
            let changedZone = TodayMoonPlan(now: now, zone: .gmt, horizon: SkyHorizon.reference(for: .gmt))
            precondition(changedZone.horizon == nil && plan.evening(nightsAgo: 0) != changedZone.evening(nightsAgo: 0))
        }
        print("Moon plan checks passed: seven local evenings, clock changes, bundled reference cities, aliases and fixed-offset fallback.")
    }
}
