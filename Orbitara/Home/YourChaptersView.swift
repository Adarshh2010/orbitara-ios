import OrbitaraCore
import SwiftUI

/// The chapter the reader is in: where Saturn and Jupiter stand in their chart, with the real month
/// each stay began and ends (Android: YourChapters.kt). Without a birth time the chapters are named
/// by sign, and say so.
struct YourChaptersView: View {
    let profile: UserProfile
    let onAsk: (String) -> Void

    @Environment(AppRouter.self) private var router
    @State private var chapters: [SkyChapter] = []

    var body: some View {
        // An empty stack still runs the task that fills it.
        VStack(alignment: .leading, spacing: 0) {
            if !chapters.isEmpty {
                Text("The chapter you’re in")
                    .textStyle(.ritual.size(24, lineHeight: 30)).foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                ForEach(chapters, id: \.planet) { chapter in
                    row(chapter).padding(.top, 20)
                }
                Hairline().padding(.top, 8)
                Button { router.open(.skyAhead) } label: {
                    HStack(spacing: 12) {
                        Text("Every date ahead in your chart").textStyle(.editorialTitle.size(21, lineHeight: 26)).foregroundStyle(.ink)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium)).foregroundStyle(.inkMuted)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 56).contentShape(Rectangle())
                }
                .buttonStyle(.orbitaraRowPress)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: profile) {
            let sign = ReaderRising.sign(for: profile)
            let zone = TimeZone.current.identifier
            let ms = Int64(Date().timeIntervalSince1970 * 1000)
            let found = await Task.detached { YourSkyBridge.shared.chapters(risingSign: Int32(sign), epochMs: ms, zoneId: zone) }.value
            guard !Task.isCancelled else { return }
            chapters = found
        }
    }

    private func row(_ chapter: SkyChapter) -> some View {
        let body = chapter.planet.lowercased()
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Eyebrow("\(Self.month(chapter.since)) – \(Self.month(chapter.until))", color: .inkMuted)
                    Text(chapter.title).textStyle(.editorialTitle.size(24, lineHeight: 32)).foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if hasSkyBody(body) { SkyThumb(id: body, size: 44).padding(.trailing, 10) }
            }
            Text(chapter.body).textStyle(.todayBody.size(16, lineHeight: 26)).foregroundStyle(.inkSecondary)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            Button("Ask about this") {
                onAsk("What does \(chapter.title.lowercased()) mean for me until \(Self.month(chapter.until))?")
            }
            .textStyle(.todayCaption.size(15)).tint(.gold).frame(minHeight: 44)
        }
    }

    private static let parser: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// "May 2027"
    private static func month(_ iso: String) -> String {
        parser.date(from: iso)?.formatted(.dateTime.month(.wide).year()) ?? iso
    }
}
