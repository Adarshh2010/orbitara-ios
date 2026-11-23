import OrbitaraCore
import SwiftUI

/// The shared free reading sections for a one-off match and the reader’s saved person.
struct CompatibilityResultSections: View {
    let match: CompatibilityMatch
    var onAsk: ((String) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var typeSize

    private var reading: CompatibilityReading { match.reading }
    private var userSign: String { match.userSign }

    var body: some View {
        let story = match.story
        Section {
            header
        } footer: {
            Text("This comparison uses your Sun signs.")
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
            ForEach(reading.facets, id: \.label) { facet in
                NavigationLink { CompatibilityFacetReading(facet: facet, story: story, onAsk: onAsk) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent {
                            Text("\(facet.score)%").monospacedDigit().foregroundStyle(.inkSecondary)
                        } label: {
                            Text(facet.label).textStyle(.todayBody.weight(.medium)).foregroundStyle(.ink)
                        }
                        ProgressView(value: Double(facet.score), total: 100)
                            .tint(.gold)
                            .accessibilityHidden(true)
                        Text(facet.note).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listRowBackground(Color.card)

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
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 18))
        return VStack(spacing: 14) {
            layout {
                signColumn(name: "You", sign: userSign)
                ZStack {
                    Circle().stroke(Color.hairline, lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: CGFloat(reading.overall) / 100)
                        .stroke(Color.gold, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(reading.overall)%")
                        .font(.system(size: 26, weight: .light, design: .serif))
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText())
                }
                .frame(width: 96, height: 96)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Compatibility score, \(reading.overall) percent")
                signColumn(name: match.subject.firstName, sign: match.subject.sign)
            }
            Text(CompatibilityPoetry.shared.titleLine(overallScore: reading.overall))
                .textStyle(.ritual.size(22, lineHeight: 28))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
            Text(reading.verdict)
                .textStyle(.todayBody.size(15))
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
            Text("\(reading.aspect) · \(reading.aspectNote)")
                .textStyle(.todayCaption)
                .foregroundStyle(.inkMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }

    private func signColumn(name: String, sign: String) -> some View {
        VStack(spacing: 4) {
            FeatureEngraving(name: sign.lowercased())
                .frame(width: 64, height: 58)
            Text(name).textStyle(.todayCaption.weight(.medium)).foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
            Text(sign).textStyle(.editorialTitle.size(17, lineHeight: 21)).foregroundStyle(.ink)
        }
        .frame(maxWidth: .infinity)
    }
}
