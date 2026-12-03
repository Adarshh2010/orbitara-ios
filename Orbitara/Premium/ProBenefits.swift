import Foundation

/// Matches Android's PREMIUM_FAIR_USE_DAILY_QUESTIONS and backend PRO_DAILY_QUESTION_CAP.
/// Actual remaining allowances always come from the server, not this marketing fallback.
nonisolated enum ProBenefits {
    static let dailyQuestions = 10
    static var questionAllowance: String { "Up to \(dailyQuestions) questions a day" }
    static let chartReadings = "Full planet and house readings in your birth chart"
    static var membershipSummary: String { "\(questionAllowance). Deep Readings. \(chartReadings)." }
    static let separateReports = "Downloadable birth chart, compatibility and 2027 reports are separate."
    /// Everything Pro opens in the iPhone app, one line per gate (the owner asked for all of it to
    /// be named): AskModel (questions, Deep Readings, Intimacy), ChartAccess, TarotView,
    /// PalmReadingAccess, NumerologyPage, HoroscopeCardView's Rising half, and SoundView's locked tones (432 and 528 Hz are free).
    /// Android also lists no wait, longer questions and a free streak restore;
    /// add those here only when the iPhone app enforces them.
    static var inventory: [String] {
        [questionAllowance, "Deep Readings", "Longer questions with more context", "Intimacy questions", chartReadings,
         "Three-card tarot", "Full palm reading: life line and mounts",
         "Numerology: Life Path, Soul Urge and Destiny", "Every sound frequency",
         skyAhead, "Your full week and every New and Full Moon ritual", "Your whole Rising reading, every day", "And many more", badge]
    }
    /// Always the last line, with the seal itself after the words.
    static let badge = "A golden badge"
    /// SkyAheadViews: the timeline past its first two dates.
    static let skyAhead = "Your sky ahead: the next two years in your chart"
}
