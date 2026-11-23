import Foundation
import WidgetKit

/// What the widgets show, left for them in the shared App Group (read by WidgetSnapshot in the
/// OrbitaraWidgets extension, same keys).
struct WidgetSnapshot: Codable {
    var name = ""
    var sign = ""
    var dateKey = ""
    var headline = ""
    var mood = ""
    var luckyColor = ""
    var luckyNumber = 0
    var latitude: Double?
    var longitude: Double?
}

enum WidgetBridge {
    private static let group = "group.com.orbitara.astrology"
    private static let key = "orbitara.widget.snapshot"

    /// Hands today's reading to the widgets and asks them to redraw.
    static func save(profile: UserProfile, sign: String, reading: DailyReading?, picks: DailyReading?, dateKey: String) {
        let published = reading?.isPublished == true ? reading : nil
        let publishedPicks = picks?.isPublished == true ? picks : nil
        var snapshot = WidgetSnapshot()
        snapshot.name = profile.name.split(separator: " ").first.map(String.init) ?? ""
        snapshot.sign = sign
        snapshot.dateKey = dateKey
        snapshot.headline = published.map { TodayText.sentenceCase($0.headline) } ?? ""
        snapshot.mood = publishedPicks?.mood ?? ""
        snapshot.luckyColor = publishedPicks?.luckyColor ?? ""
        snapshot.luckyNumber = publishedPicks?.luckyNumber ?? 0
        snapshot.latitude = profile.latitude
        snapshot.longitude = profile.longitude
        guard let defaults = UserDefaults(suiteName: group), let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Signing out: the widgets stop showing this reader's sign.
    static func clear() {
        UserDefaults(suiteName: group)?.removeObject(forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
