import SwiftUI

/// One real review, with everything needed to stand behind it (Android: data/SocialProof.kt).
/// Only real words from real readers who agreed to be shown, quoted exactly, named as they agreed.
struct VerifiedReview: Hashable {
    enum Topic { case general, questions, love, year }
    let quote: String
    let author: String
    /// Age and country, only as the reviewer agreed to be described. Blank unless they said so.
    var about = ""
    /// The rating they actually gave, 1–5; 0 when they gave none.
    var ratingStars = 0
    /// ISO-8601, as on the source.
    let publishedOn: String
    var topics: Set<Topic> = [.general]
}

enum SocialProof {
    static let verifiedReviews: [VerifiedReview] = [
        // From the owner's beta testers, Nov 2026, as the tester agreed to be named (as on Android).
        VerifiedReview(
            quote: "I gave the relationship report PDF to my girlfriend for her birthday. She really loved the gift. Her smile made my day. Thank you Orbitara!!",
            author: "Levi", about: "22", publishedOn: "2026-11-18", topics: [.love, .general]),
    ]

    /// What Orbitara's early readers rated it in the private beta (November 2026). Theirs, said as
    /// theirs; never presented as a store rating.
    static let earlyReaderRating = "4.9"

    /// The page's own topic first, then general ones, newest first within each, capped.
    static func featured(_ topic: VerifiedReview.Topic, limit: Int) -> [VerifiedReview] {
        let newest = verifiedReviews.sorted { $0.publishedOn > $1.publishedOn }
        var seen = Set<VerifiedReview>()
        return (newest.filter { $0.topics.contains(topic) } + newest.filter { $0.topics.contains(.general) })
            .filter { seen.insert($0).inserted }
            .prefix(limit).map { $0 }
    }
}

/// What readers said, on the pages where something is bought (Pro, question packs, the 2027 and
/// compatibility reports; never the birth chart report). Each quote in the reading face between
/// hairlines, the name small under it, then the early readers' rating once.
struct ReaderVoices: View {
    let topic: VerifiedReview.Topic
    var limit = 3
    var showRating = true

    var body: some View {
        let reviews = SocialProof.featured(topic, limit: limit)
        VStack(alignment: .leading, spacing: 0) {
            if !reviews.isEmpty {
                Hairline()
                ForEach(reviews, id: \.self) { review in
                    VStack(alignment: .leading, spacing: 8) {
                        if (1...5).contains(review.ratingStars) {
                            Text(String(repeating: "★", count: review.ratingStars))
                                .textStyle(.todayCaption.size(12, lineHeight: 15)).kerning(2).foregroundStyle(.gold)
                        }
                        Text("“\(review.quote)”").textStyle(.todayReading).foregroundStyle(.ink)
                        Text(ReaderVoices.byline(review)).textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    }
                    .padding(.vertical, 16)
                    .accessibilityElement(children: .combine)
                    Hairline()
                }
                HStack(spacing: 8) {
                    Image(systemName: "heart").font(.system(size: 13)).foregroundStyle(.gold).accessibilityHidden(true)
                    Text("Not the made-up reviews other apps show. Real, by heart.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
                .padding(.top, 14)
                .padding(.bottom, showRating ? 10 : 0)
            }
            if showRating { EarlyReaderRating() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Sana, 27 · United Kingdom": the name and description exactly as the reviewer agreed.
    static func byline(_ review: VerifiedReview) -> String {
        [review.author, review.about].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// One quote, compact: for the small action area of a report page. Nothing when none exist.
struct ReaderVoiceLine: View {
    let topic: VerifiedReview.Topic

    var body: some View {
        if let review = SocialProof.featured(topic, limit: 1).first {
            VStack(spacing: 4) {
                Text("“\(review.quote)”")
                    .textStyle(.ritual.size(16, lineHeight: 22))
                    .foregroundStyle(.ink)
                    .lineLimit(3)
                Text(ReaderVoices.byline(review)).textStyle(.todayCaption.size(12, lineHeight: 16)).foregroundStyle(.inkMuted)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
    }
}

/// "★★★★★ 4.9 · rated by Orbitarians", the private beta's own result.
struct EarlyReaderRating: View {
    var centered = false

    var body: some View {
        (Text("★★★★★").font(OrbitaraFont.sans(13)).kerning(2).foregroundColor(.gold)
            + Text("   \(SocialProof.earlyReaderRating) · rated by Orbitarians").font(OrbitaraFont.custom(.serif, size: 17, italic: true)).foregroundColor(.inkSecondary))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rated \(SocialProof.earlyReaderRating) out of 5 by Orbitarians")
    }
}
