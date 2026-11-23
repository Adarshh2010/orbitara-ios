import SwiftUI

struct AskReadingStatus: View {
    let activity: AskReadingActivity
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var delayed = false

    private var visible: Bool { router.tab == .ask && scenePhase == .active }

    private var title: String {
        switch activity.phase {
        case .preparing: "Preparing your question…"
        case .awaitingReply:
            if delayed { "Still waiting for your reply…" }
            else { "Waiting for your reading…" }
        }
    }

    private var detail: String {
        if delayed { return "You can keep browsing Orbitara." }
        let context = activity.hasNatalChart ? "Birth chart included" : "Profile details included"
        return activity.deep ? "Deep reading requested. \(context)." : context
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        VStack(alignment: .leading, spacing: 14) {
            layout {
                AskOrbitLoader()
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).textStyle(.ritual.size(21, lineHeight: 28)).foregroundStyle(.ink)
                    Text(detail).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
            }
            GeometryReader { geometry in
                VStack(alignment: .leading, spacing: 7) {
                    ForEach([1.0, 0.86, 0.58], id: \.self) { width in
                        Capsule().fill(Color.hairline)
                            .frame(width: geometry.size.width * width, height: 4)
                    }
                }
            }
            .frame(height: 26)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .task(id: visible ? activity : nil) {
            delayed = false
            guard visible, case .awaitingReply(let since) = activity.phase else { return }
            let remaining = 12 - Date().timeIntervalSince(since)
            if remaining > 0 {
                do { try await Task.sleep(for: .seconds(min(remaining, 12))) }
                catch { return }
            }
            guard !Task.isCancelled else { return }
            delayed = true
        }
    }
}
