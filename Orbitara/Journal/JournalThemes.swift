import Foundation

/// The journal's themes and their questions (Android: ui/journal/JournalPrompts.kt, word for word).
/// One question is shown at a time; it holds for the day and "Another question" moves along.
enum JournalTheme: String, CaseIterable, Identifiable {
    case yourDay, gratitude, letGo, dreams, connection, purpose, innerLife, change

    var id: String { rawValue }

    var label: String {
        switch self {
        case .yourDay: "Your day"
        case .gratitude: "Small joys"
        case .letGo: "Let it out"
        case .dreams: "Becoming"
        case .connection: "Relationships"
        case .purpose: "Work & purpose"
        case .innerLife: "Inner life"
        case .change: "New chapters"
        }
    }

    var invitation: String {
        switch self {
        case .yourDay: "Start with one moment you want to understand"
        case .gratitude: "Give an ordinary good thing a little more attention"
        case .letGo: "Put down what has been taking up too much room"
        case .dreams: "Look at what matters, then choose one small next step"
        case .connection: "Make space for the people and conversations that matter"
        case .purpose: "Separate what fills your day from what gives it meaning"
        case .innerLife: "Listen for the thought underneath the first answer"
        case .change: "Notice what is ending, what is staying, and what comes next"
        }
    }

    var starters: [String] {
        switch self {
        case .yourDay: [
            "What stayed with you today?",
            "Where did you feel most like yourself today?",
            "What is one thing you want to remember about today?",
            "What did today teach you about yourself?",
            "Which part of today would you live a little more slowly?",
            "What took more out of you than you expected?",
            "What surprised you about your own reaction today?",
            "What did you handle better than you would have a year ago?",
            "What did you need today that you found hard to ask for?",
            "Which conversation are you still thinking about?",
            "What happened between the plan you made and the day you actually had?",
            "If today were a letter to your future self, what would you include?",
        ]
        case .gratitude: [
            "What small thing made today feel a little lighter?",
            "Who made you feel seen recently?",
            "What ordinary moment would you love to keep?",
            "What is something you have now that you once wished for?",
            "Which kindness mattered more to you than the person realised?",
            "What went well today, and what helped it happen?",
            "What is one comfort you would miss if it disappeared tomorrow?",
            "Who makes it easier for you to be yourself?",
            "What place helps you feel at home, and what do you notice there?",
            "What did your body help you experience today that you appreciated?",
            "Which small pleasure deserves a place in next week?",
            "What would you like to thank someone for, in words you have not said yet?",
        ]
        case .letGo: [
            "What have you been holding in that needs somewhere to go?",
            "What would you tell a friend who felt the way you do?",
            "What is taking up more space in your mind than it deserves?",
            "What can you give yourself permission to leave unfinished?",
            "What are you tired of explaining?",
            "What would you say if you did not have to make it sound polite?",
            "Which expectation is yours, and which one did you inherit?",
            "What are you blaming yourself for that deserves a gentler look?",
            "What would a boundary make room for right now?",
            "Which worry needs a practical step, and which needs a little distance?",
            "What can remain unanswered tonight?",
            "What would feel different if you stopped trying to earn your rest?",
        ]
        case .dreams: [
            "What would you try if you trusted yourself a little more?",
            "What would you like tomorrow to feel like?",
            "What are you quietly proud of right now?",
            "What is one small promise you would like to make to yourself?",
            "What does success look like when nobody else is watching?",
            "Which version of your future feels like your own?",
            "What do you keep returning to, even when it would be easier to stop?",
            "What is one thing you want to learn without needing to be good at it yet?",
            "What are you ready to begin before you feel completely ready?",
            "Which habit would make your everyday life kinder?",
            "What have you outgrown that once helped you belong?",
            "What would you do this week if progress could be small and still count?",
        ]
        case .connection: [
            "Who have you been meaning to check on, and what would you say?",
            "When did you last feel listened to without having to defend yourself?",
            "What kind of care do you give easily but struggle to receive?",
            "Which relationship lets you be quiet without feeling awkward?",
            "What do you wish someone understood about the way you love?",
            "What does feeling safe with another person look like to you?",
            "Which small disagreement is asking for a clearer conversation?",
            "What have you learned about yourself through someone you care about?",
            "Where are you saying yes when you want to say something else?",
            "What would you like to ask instead of trying to guess?",
            "Who brings out a side of you that you want to make more room for?",
            "What is one way you could show appreciation without waiting for an occasion?",
        ]
        case .purpose: [
            "Which part of your work makes you forget to check the time?",
            "What effort are you making that nobody else gets to see?",
            "What would make tomorrow feel worthwhile even if it were not productive?",
            "Where do you want more challenge, and where do you need less pressure?",
            "What are you measuring that no longer tells you what matters?",
            "Which skill have you earned slowly, through showing up?",
            "What would you keep doing if it did not come with a title?",
            "Which unfinished task is asking for clarity rather than more effort?",
            "What do you want your time to say about your priorities?",
            "What has changed in your definition of enough?",
            "When did you last feel proud of how you worked, regardless of the result?",
            "What would a sustainable pace look like for the next month?",
        ]
        case .innerLife: [
            "What do you know about yourself that you rarely put into words?",
            "When do you feel most at ease in your own company?",
            "What are you protecting when you pretend something does not matter?",
            "Which part of yourself do you edit around other people?",
            "What do you want to believe about yourself, and what evidence can you notice?",
            "Which feeling has been visiting often, and what seems to bring it closer?",
            "What would you like to be less hard on yourself about?",
            "What kind of attention leaves you feeling nourished rather than watched?",
            "When does your inner voice sound kindest?",
            "What does your mind return to when the day finally gets quiet?",
            "What feels true even when you cannot explain it neatly?",
            "What question would you ask yourself if you were willing to hear the answer?",
        ]
        case .change: [
            "What is changing in your life that you have not quite named yet?",
            "Which part of the old chapter do you want to carry into the new one?",
            "What are you allowed to miss without wanting it back?",
            "What has become easier since the last time you faced uncertainty?",
            "What would help you feel steadier while you wait?",
            "Which decision needs more information, and which needs your permission?",
            "What are you learning to do differently this time?",
            "Who could you let support you through this change?",
            "What can you choose today even if the bigger picture is unclear?",
            "What are you making room for by letting something end?",
            "What is one sign of progress that you would have missed before?",
            "What would you like to tell yourself at the beginning of this chapter?",
        ]
        }
    }

    /// The question for [date] in this theme: stable for the day, moved along by [offset].
    func question(on date: Date, offset: Int = 0) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let epoch = calendar.date(from: DateComponents(year: 1970, month: 1, day: 1)) ?? .distantPast
        let day = calendar.dateComponents([.day], from: epoch, to: calendar.startOfDay(for: date)).day ?? 0
        let n = starters.count
        return starters[(((day + offset) % n) + n) % n]
    }
}
