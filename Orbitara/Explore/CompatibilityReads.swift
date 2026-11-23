import OrbitaraCore
import SwiftUI

/// The long reads behind Compatibility (Android: ui/compatibility/MatchStoryReader.kt): the free
/// story of the two of you, chapter by chapter, and one page for each of the four numbers. Every
/// line comes from the shared MatchStory and CompatibilityPoetry libraries, built from the two
/// real signs, so both phones tell a couple the same story.
struct MatchStoryReader: View {
    let story: MatchStory.Story
    let onAsk: ((String) -> Void)?

    var body: some View {
        ReadingPage {
            Eyebrow(story.eyebrow)
            Text(story.title)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 40, lineHeight: 46, tracking: -0.3))
                .foregroundStyle(.ink)
                .padding(.top, 10)
            Text("Free reading · \(story.minutes) min")
                .textStyle(.todayCaption)
                .foregroundStyle(.inkMuted)
                .padding(.top, 8)
            Text(story.lead)
                .textStyle(.todayReading)
                .foregroundStyle(.ink)
                .padding(.top, 24)
            ForEach(Array(story.chapters.enumerated()), id: \.offset) { index, chapter in
                Hairline().padding(.top, 36)
                Text("\(index + 1)")
                    .font(OrbitaraFont.custom(.wordmark, size: 13))
                    .foregroundStyle(.gold)
                    .padding(.top, 28)
                Text(chapter.title)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 30, lineHeight: 36, tracking: -0.2))
                    .foregroundStyle(.ink)
                    .padding(.top, 6)
                MatchStoryBlocks(blocks: chapter.blocks)
                    .padding(.top, 16)
            }
            Hairline().padding(.top, 36)
            Text(story.closing)
                .textStyle(.ritual.size(22, lineHeight: 30))
                .foregroundStyle(.ink)
                .padding(.top, 28)
            if let onAsk {
                PrimaryPill("Ask about the two of us") {
                    onAsk("I read the story of \(story.you) and \(story.them) (\(story.userSign) and \(story.partnerSign)). What should I understand most about us right now?")
                }
                .padding(.top, 32)
            }
        }
        .navigationTitle("The two of you")
    }
}

/// One of the four numbers, read in full: the score, its own passage, and the chapters of the
/// couple's story that speak to it.
struct CompatibilityFacetReading: View {
    let facet: CompatibilityFacet
    let story: MatchStory.Story?
    let onAsk: ((String) -> Void)?

    private var prose: CompatibilityPoetry.FacetProse? {
        CompatibilityPoetry.shared.allFacets.first { $0.heading.lowercased().hasPrefix(facet.label.lowercased()) }
    }

    /// Which chapters of the story belong to this number, matched on their titles.
    private var chapters: [MatchStory.Chapter] {
        let label = facet.label.lowercased()
        let wanted: [String] = if label.hasPrefix("passion") || label.hasPrefix("attraction") {
            ["why you notice", "the chemistry"]
        } else if label.hasPrefix("communication") {
            ["who leads"]
        } else if label.hasPrefix("trust") {
            ["when it gets hard"]
        } else {
            ["what you bring out"]
        }
        return (story?.chapters ?? []).filter { chapter in wanted.contains { chapter.title.lowercased().hasPrefix($0) } }
    }

    private var title: String {
        guard let heading = prose?.heading, let colon = heading.firstIndex(of: ":") else { return facet.label }
        return String(heading[heading.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
    }

    private var question: String {
        let them = story?.them ?? "my person"
        switch facet.label.lowercased() {
        case let l where l.hasPrefix("passion"): return "What keeps the attraction between \(them) and me alive?"
        case let l where l.hasPrefix("communication"): return "How can \(them) and I understand each other better?"
        case let l where l.hasPrefix("trust"): return "How can \(them) and I build more trust?"
        default: return "Will \(them) and I last?"
        }
    }

    var body: some View {
        ReadingPage {
            Eyebrow(story.map { "\($0.userSign) × \($0.partnerSign) · \(facet.label)" } ?? facet.label)
            Text(title)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 40, lineHeight: 46, tracking: -0.3))
                .foregroundStyle(.ink)
                .padding(.top, 10)
            HStack(alignment: .firstTextBaseline) {
                Text("\(facet.score)")
                    .font(OrbitaraFont.custom(.displaySans, .light, size: 56).monospacedDigit())
                    .foregroundStyle(.gold)
                Text("%").font(OrbitaraFont.sans(22)).foregroundStyle(.gold)
                Spacer()
            }
            .padding(.top, 18)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.hairline)
                    Capsule().fill(Color.gold).frame(width: geo.size.width * CGFloat(facet.score) / 100)
                }
            }
            .frame(height: 4)
            Text(facet.note)
                .textStyle(.ritual.size(22, lineHeight: 30))
                .foregroundStyle(.ink)
                .padding(.top, 24)
            if let prose {
                Text(prose.forScore(score: facet.score))
                    .textStyle(.todayReading)
                    .foregroundStyle(.ink)
                    .padding(.top, 16)
            }
            ForEach(Array(chapters.enumerated()), id: \.offset) { _, chapter in
                Hairline().padding(.top, 32)
                Eyebrow(chapter.title).padding(.top, 24)
                MatchStoryBlocks(blocks: chapter.blocks)
                    .padding(.top, 12)
            }
            if let onAsk {
                PrimaryPill(question) { onAsk(question) }
                    .padding(.top, 36)
            }
        }
        .navigationTitle(facet.label)
    }
}

/// The story's blocks, set as a long read.
struct MatchStoryBlocks: View {
    let blocks: [MatchStoryBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case let b as MatchStoryBlockLead:
                    Text(b.text).textStyle(.ritual.size(22, lineHeight: 30)).foregroundStyle(.ink)
                case let b as MatchStoryBlockPara:
                    Text(b.text).textStyle(.todayReading).foregroundStyle(.ink)
                case let b as MatchStoryBlockHeading:
                    Text(b.text.uppercased()).textStyle(.eyebrow).foregroundStyle(.gold).padding(.top, 8)
                case let b as MatchStoryBlockPull:
                    HStack(alignment: .top, spacing: 14) {
                        Rectangle().fill(Color.gold).frame(width: 2)
                        Text(b.text).textStyle(.ritual.size(21, lineHeight: 29)).foregroundStyle(.ink)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 6)
                case let b as MatchStoryBlockFacts:
                    VStack(spacing: 0) {
                        ForEach(Array(b.rows.enumerated()), id: \.offset) { _, row in
                            HStack(alignment: .firstTextBaseline) {
                                Text(String(describing: row.first ?? "")).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                                Spacer(minLength: 16)
                                Text(String(describing: row.second ?? "")).textStyle(.ritual.size(19, lineHeight: 25)).foregroundStyle(.ink)
                                    .multilineTextAlignment(.trailing)
                            }
                            .padding(.vertical, 10)
                            Hairline()
                        }
                    }
                case let b as MatchStoryBlockScore:
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(b.label).textStyle(.todayBody.weight(.medium)).foregroundStyle(.ink)
                            Spacer()
                            Text("\(b.score)%").textStyle(.todayBody).foregroundStyle(.gold).monospacedDigit()
                        }
                        Text(b.text).textStyle(.todayReading).foregroundStyle(.ink)
                    }
                case let b as MatchStoryBlockRecognise:
                    VStack(alignment: .leading, spacing: 8) {
                        Text(b.title.uppercased()).textStyle(.eyebrow).foregroundStyle(.gold)
                        ForEach(b.items, id: \.self) { item in
                            HStack(alignment: .top, spacing: 10) {
                                Text("—").foregroundStyle(.gold)
                                Text(item).foregroundStyle(.ink)
                            }
                            .textStyle(.todayReading)
                        }
                    }
                    .padding(.top, 6)
                case let b as MatchStoryBlockSky:
                    VStack(alignment: .leading, spacing: 8) {
                        Text(b.title.uppercased()).textStyle(.eyebrow).foregroundStyle(.gold)
                        Text(b.text).textStyle(.todayReading).foregroundStyle(.inkSecondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.hairline, lineWidth: 0.8))
                default:
                    EmptyView()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The page the long reads sit on: Orbitara's canvas, a quiet engraving, a measure that reads well.
private struct ReadingPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: 600, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background {
            ZStack {
                Color.canvas
                EngravedSky(plate: .pegasus, placement: .headerEnd, intensity: 0.35)
            }
            .ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
        .tint(.gold)
    }
}
