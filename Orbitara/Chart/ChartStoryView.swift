import SwiftUI

private struct ChartStoryScroll: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

/// All of Android's authored chapters, with native chapter jumps, reading progress and headings.
struct ChartStoryView: View {
    let story: ChartSnapshot.Story
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress = 0.0
    private var ownsChart: Bool { AccountPresentation.shared.natalChartUnlocked }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow("All about you")
                Text("\(story.minutes) min read · \(story.chapters.count) chapters").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                ProgressView(value: progress).tint(.gold).accessibilityLabel("Reading progress")
            }.padding(.horizontal, 24).padding(.vertical, 10)
            GeometryReader { viewport in
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 28) {
                            cover(proxy).id("cover")
                            ForEach(Array(story.chapters.enumerated()), id: \.offset) { index, chapter in
                                chapterView(chapter, index: index, proxy: proxy).id("chapter-\(index)")
                            }
                            ending.id("ending")
                        }
                        .padding(.horizontal, 24).padding(.bottom, 40)
                        .frame(maxWidth: 640).frame(maxWidth: .infinity)
                        .background {
                            GeometryReader { geometry in
                                Color.clear.preference(key: ChartStoryScroll.self, value: geometry.frame(in: .named("chart-story")))
                            }
                        }
                    }
                    .coordinateSpace(name: "chart-story")
                    .onPreferenceChange(ChartStoryScroll.self) { frame in
                        let distance = frame.height - viewport.size.height
                        progress = distance > 0 ? min(1, max(0, -frame.minY / distance)) : 0
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Menu("Chapters") {
                                Button("The beginning") { jump("cover", proxy) }
                                ForEach(Array(story.chapters.enumerated()), id: \.offset) { index, chapter in
                                    Button("\(index + 1). \(chapter.title)") { jump("chapter-\(index)", proxy) }
                                }
                            }
                        }
                    }
                }
            }
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Read more about you").navigationBarTitleDisplayMode(.inline)
    }

    private func cover(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            EngravedSky(plate: SkyPlate.forSign(story.sun), placement: .vignette, intensity: 0.95, grain: false)
                .frame(height: 170).clipped().accessibilityHidden(true)
            Eyebrow(story.eyebrow)
            Text(story.title).textStyle(.ritual.size(36, lineHeight: 42)).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
            Text(story.lead).textStyle(.todayReading).foregroundStyle(.ink)
            Button { jump("chapter-0", proxy) } label: {
                HStack {
                    Text("Start reading").textStyle(.todayCaption).foregroundStyle(.gold)
                    Spacer()
                    Text(story.chapters.first?.title ?? "").textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    Image(systemName: "arrow.down").foregroundStyle(.gold)
                }.frame(minHeight: 48).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }

    private func chapterView(_ chapter: ChartSnapshot.Story.Chapter, index: Int, proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Hairline()
            Text("Chapter \(index + 1)").textStyle(.todayCaption).foregroundStyle(.inkMuted)
            Text(chapter.title).textStyle(.ritual.size(30, lineHeight: 35)).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
            ForEach(Array(chapter.blocks.enumerated()), id: \.offset) { _, block in ChartStoryBlock(block: block) }
            if let next = chapter.next {
                Button { jump(index + 1 < story.chapters.count ? "chapter-\(index + 1)" : "ending", proxy) } label: {
                    Text(next).textStyle(.ritual.size(17, lineHeight: 24)).foregroundStyle(.gold)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }

    private var ending: some View {
        VStack(alignment: .leading, spacing: 24) {
            Hairline()
            Text(story.closing).textStyle(.ritual.size(21, lineHeight: 29)).foregroundStyle(.ink)
            VStack(alignment: .leading, spacing: 16) {
                Eyebrow("The rest of your chart")
                Text("Written only for \(story.name ?? "you")").textStyle(.ritual.size(28, lineHeight: 33)).foregroundStyle(.ink)
                ForEach(["Your Venus: how you love, and what you need back", "Your Mars: what you will always fight for", "How your planets talk to each other", "A letter written only to you"], id: \.self) {
                    Text($0).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                }
                NavigationLink(value: ChartReaderRoute.studio(.poster)) {
                    Text(ownsChart ? "Open my birth chart report" : "See my full birth chart")
                        .textStyle(.todayBody.weight(.medium)).foregroundStyle(.gold)
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            .padding(20).background(Color.card, in: RoundedRectangle(cornerRadius: 20))
            Button("Back to my chart", action: onDone).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
    }

    private func jump(_ id: String, _ proxy: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { proxy.scrollTo(id, anchor: .top) }
    }
}

private struct ChartStoryBlock: View {
    let block: ChartSnapshot.Story.Block
    var body: some View {
        switch block.type {
        case "lead": Text(block.text ?? "").textStyle(.ritual.size(22, lineHeight: 30)).foregroundStyle(.ink)
        case "heading": Text(block.text ?? "").textStyle(.ritual.size(23, lineHeight: 28)).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
        case "pull":
            Text(block.text ?? "").textStyle(.ritual.size(23, lineHeight: 30)).foregroundStyle(.ink)
                .multilineTextAlignment(.center).padding(.vertical, 14).frame(maxWidth: .infinity)
                .overlay(alignment: .top) { Rectangle().fill(Color.gold).frame(width: 28, height: 1) }
        case "facts":
            VStack(alignment: .leading, spacing: 12) {
                Hairline()
                ForEach(Array(block.rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.label).textStyle(.todayCaption).foregroundStyle(.inkMuted)
                        Text(row.text).textStyle(.ritual.size(19, lineHeight: 26)).foregroundStyle(.ink)
                    }
                    Hairline()
                }
            }
        case "recognise":
            VStack(alignment: .leading, spacing: 12) {
                if let title = block.title { Eyebrow(title) }
                ForEach(Array(block.items.enumerated()), id: \.offset) { _, item in
                    Text(item).textStyle(.todayBody).foregroundStyle(.ink)
                    Hairline()
                }
            }
        case "sky":
            VStack(alignment: .leading, spacing: 8) {
                if let title = block.title { Eyebrow(title) }
                Text(block.text ?? "").textStyle(.todayReading).foregroundStyle(.inkSecondary)
            }
        case "score":
            VStack(alignment: .leading, spacing: 8) {
                if let score = block.score {
                    Text("\(block.title ?? "") · \(score)%").textStyle(.todayCaption).foregroundStyle(.gold)
                }
                Text(block.text ?? "").textStyle(.todayReading).foregroundStyle(.ink)
            }
        default: Text(block.text ?? "").textStyle(.todayReading).foregroundStyle(.ink)
        }
    }
}
