import OrbitaraCore
import SwiftUI

/// The shared free reading sections for a one-off match and the reader’s saved person.
struct CompatibilityResultSections: View {
    let match: CompatibilityMatch
    var onAsk: ((String) -> Void)? = nil

    private var reading: CompatibilityReading { match.reading }
    private var userSign: String { match.userSign }

    var body: some View {
        let story = match.story
        Section {
            header
        }
        .listRowBackground(Color.card)

        if let story {
            Section {
                NavigationLink { MatchStoryReader(story: story, onAsk: onAsk) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Read more about the two of you")
                            .textStyle(.ritual.size(21, lineHeight: 27))
                            .foregroundStyle(.ink)
                        Text("Free reading · \(story.minutes) min")
                            .textStyle(.todayCaption)
                            .foregroundStyle(.gold)
                    }
                    .padding(.vertical, 6)
                }
            }
            .listRowBackground(Color.card)
        }

        Section("How you fit") {
            ForEach(Array(reading.facets.enumerated()), id: \.element.label) { order, facet in
                NavigationLink { CompatibilityFacetReading(facet: facet, story: story, onAsk: onAsk) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        ScoreLine(label: facet.label, score: Int(facet.score), order: order)
                        Text(facet.note).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listRowBackground(Color.card)

        if let moons = match.moons {
            Section {
                TwoMoons(yourName: match.profile.name.split(separator: " ").first.map(String.init) ?? "You",
                         theirName: match.subject.firstName, yours: moons.yours, theirs: moons.theirs)
            }
            .listRowBackground(Color.card)
        }

        Section("The two of you") {
            Text(CompatibilityPoetry.shared.aspectNarrative(aspect: reading.aspect))
                .textStyle(.todayReading)
                .foregroundStyle(.ink)
            let hold = CompatibilityPoetry.shared.holdAndWatch(aspect: reading.aspect, overallScore: reading.overall)
            LabeledContent {
                Text(hold.holdOnto).multilineTextAlignment(.trailing)
            } label: {
                Label("Hold on to", systemImage: "heart")
            }
            LabeledContent {
                Text(hold.watchFor).multilineTextAlignment(.trailing)
            } label: {
                Label("Watch for", systemImage: "eye")
            }
            Text(CompatibilityPoetry.shared.closingBlessing(overallScore: reading.overall))
                .textStyle(.ritual.size(19, lineHeight: 26))
                .foregroundStyle(.ink)
        }
        .listRowBackground(Color.card)

        Section {
            ShareCardButton(input: ShareCardInput(kind: .synastry, name: match.profile.name, partner: match.subject.name, sign: userSign, partnerSign: match.subject.sign,
                userDay: match.profile.birthDay, userMonth: match.profile.birthMonth, partnerDay: match.subject.day, partnerMonth: match.subject.month),
                title: "Send them your chemistry", explanation: "The best part is their reaction. Share your result and ask: does this feel like us?")
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    private var header: some View {
        VStack(spacing: 14) {
            MatchPair(yourSign: userSign, theirSign: match.subject.sign,
                      yourName: match.profile.name.split(separator: " ").first.map(String.init) ?? "You", theirName: match.subject.firstName)
            Text(CompatibilityPoetry.shared.titleLine(overallScore: reading.overall))
                .textStyle(.ritual.size(22, lineHeight: 28))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
            Text(reading.verdict)
                .textStyle(.todayBody.size(15))
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
            LivingHeart(score: Int(reading.overall)).padding(.top, 10)
            Text("\(reading.aspect) · \(reading.aspectNote)")
                .textStyle(.todayCaption)
                .foregroundStyle(.inkMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }
}
