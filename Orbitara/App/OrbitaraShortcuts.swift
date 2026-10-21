import AppIntents
import OrbitaraCore

// Siri, Spotlight and the Shortcuts app. Each shortcut works from the first launch, with no
// setup: "Hey Siri, Orbitara today", "Ask Orbitara", "Moon tonight in Orbitara".

/// Opens today's reading.
struct OpenTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Today's Horoscope"
    static let description = IntentDescription("Opens your reading for today.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.tab = .home
        return .result()
    }
}

/// Opens Ask with a question, sent straight away.
struct AskOrbitaraIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Orbitara"
    static let description = IntentDescription("Asks your astrologer a question, answered from your own chart.")
    static let openAppWhenRun = true

    @Parameter(title: "Question", requestValueDialog: "What would you like to ask?")
    var question: String

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.send(question, topic: nil)
        return .result()
    }
}

/// Says tonight's Moon without opening the app: phase, how much is lit, and where it is.
struct MoonTonightIntent: AppIntent {
    static let title: LocalizedStringResource = "Moon Tonight"
    static let description = IntentDescription("Tells you tonight's Moon phase and the sign it is in.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let profile = ProfileStore.shared.profile
        let moon = Sky.shared.moon(
            latitude: profile?.latitude ?? 0,
            longitude: profile?.longitude ?? 0,
            zoneId: TimeZone.current.identifier,
            epochMs: Int64(Date().timeIntervalSince1970 * 1000),
            placeLabel: ""
        )
        let sign = moon.moonSignWestern.isEmpty ? "" : " in \(moon.moonSignWestern)"
        let waxing = moon.isWaxing ? "growing" : "shrinking"
        return .result(dialog: "Tonight's Moon is a \(moon.phaseName)\(sign), \(moon.illuminatedPercent)% lit and \(waxing).")
    }
}

/// The phrases Siri and Spotlight offer for the shortcuts above.
struct OrbitaraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenTodayIntent(),
            phrases: ["\(.applicationName) today", "Open my \(.applicationName) horoscope", "My horoscope in \(.applicationName)"],
            shortTitle: "Today",
            systemImageName: "sun.max"
        )
        AppShortcut(
            intent: AskOrbitaraIntent(),
            phrases: ["Ask \(.applicationName)", "Ask my astrologer in \(.applicationName)"],
            shortTitle: "Ask",
            systemImageName: "bubble.left"
        )
        AppShortcut(
            intent: MoonTonightIntent(),
            phrases: ["Moon tonight in \(.applicationName)", "What's the Moon doing in \(.applicationName)"],
            shortTitle: "Moon Tonight",
            systemImageName: "moon.stars"
        )
    }
}
