import Observation
import SwiftUI

/// Day and night, as on Android (theme/Theme.kt, ThemePreferences).
///
/// Parchment from 7:00 to 18:59 local time, obsidian otherwise. The day/night switch holds the
/// reader's choice only until the next 7:00 or 19:00, then the clock is in charge again, so one
/// tap never turns automatic switching off for good.
@Observable
final class Appearance {
    static let shared = Appearance()

    private(set) var isDark: Bool

    private static let dayHours = 7...18
    private static let overrideDarkKey = "orbitara.theme.overrideDark"
    private static let overrideUntilKey = "orbitara.theme.overrideUntil"

    private let defaults: UserDefaults
    private var boundaryTimer: Timer?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isDark = Self.resolve(defaults: defaults, now: .now)
        scheduleNextBoundary()
    }

    var colorScheme: ColorScheme { isDark ? .dark : .light }

    /// The day/night switch. Choosing what the clock already says clears any override.
    func set(dark: Bool) {
        if dark == Self.clockSaysDark(at: .now) {
            defaults.removeObject(forKey: Self.overrideUntilKey)
        } else {
            defaults.set(dark, forKey: Self.overrideDarkKey)
            defaults.set(Self.nextBoundary(after: .now).timeIntervalSince1970, forKey: Self.overrideUntilKey)
        }
        isDark = dark
    }

    /// Re-reads the clock; call when the app returns to the foreground.
    func refresh() {
        isDark = Self.resolve(defaults: defaults, now: .now)
        scheduleNextBoundary()
    }

    private func scheduleNextBoundary() {
        boundaryTimer?.invalidate()
        let fireAt = Self.nextBoundary(after: .now)
        boundaryTimer = Timer(fire: fireAt.addingTimeInterval(1), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(boundaryTimer!, forMode: .common)
    }

    private static func resolve(defaults: UserDefaults, now: Date) -> Bool {
        if let forced = DebugLaunch.dark { return forced }
        let until = defaults.double(forKey: overrideUntilKey)
        if until > now.timeIntervalSince1970 {
            return defaults.bool(forKey: overrideDarkKey)
        }
        return clockSaysDark(at: now)
    }

    private static func clockSaysDark(at date: Date) -> Bool {
        !dayHours.contains(Calendar.current.component(.hour, from: date))
    }

    /// The next local 7:00 or 19:00.
    private static func nextBoundary(after date: Date) -> Date {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let startOfDay = calendar.startOfDay(for: date)
        if hour < dayHours.lowerBound {
            return calendar.date(bySettingHour: dayHours.lowerBound, minute: 0, second: 0, of: startOfDay) ?? date
        }
        if hour <= dayHours.upperBound {
            return calendar.date(bySettingHour: dayHours.upperBound + 1, minute: 0, second: 0, of: startOfDay) ?? date
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? date
        return calendar.date(bySettingHour: dayHours.lowerBound, minute: 0, second: 0, of: tomorrow) ?? date
    }
}
