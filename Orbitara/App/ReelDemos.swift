import Foundation

#if DEBUG
/// Ask conversations for social reels, read for the sample reader (Capricorn Sun, Sagittarius Moon,
/// Capricorn rising) against the sky of November 2026: Venus retrograde in Libra (her 10th house)
/// and Mercury retrograde in Scorpio (her 11th), both turning direct on 14 November (India time). Opened with
/// `-orbitaraAskDemo retro`. Debug builds only.
extension AskDemo {
    static let reels: [String: Demo] = [
        "retro": Demo(
            question: "My ex texted me out of nowhere. Should I reply?",
            answer: """
            Not yet. Wait until the 14th.

            Venus and Mercury are both moving backwards until 14 November, Venus through Libra and Mercury through Scorpio. Retrogrades bring the past back for review, and that is what this message is: a review, not a return.

            For you, Mercury is crossing your 11th house, the house of the people around you, so it probably came through a mutual friend, a story view or a "saw this and thought of you". Venus in your 10th means they admire who you have become more than they miss who you were together.

            Your Venus in Aquarius needs honesty, not nostalgia. Wait until both planets turn direct. If you still want to reply on the 14th, keep it short and kind, and let them do the explaining. If the urge is gone by then, that is your answer too.
            [[ORBITARA_META]]
            {"followUps":["Will we get back together?","What should I say to them?","When will I meet someone new?"],"basis":{"label":"Read from your chart and today's sky","evidence":[{"title":"Venus retrograde in Libra, your 10th house","detail":"Admiration more than longing"},{"title":"Mercury retrograde in Scorpio, your 11th house","detail":"Old contacts through mutual friends"}]}}
            """,
            category: "Love"),
    ]
}
#endif
