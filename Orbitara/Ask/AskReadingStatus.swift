import SwiftUI

struct AskReadingStatus: View {
    let activity: AskReadingActivity
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var delayed = false

    private var visible: Bool { router.tab == .ask && scenePhase == .active }

    /// One quiet line under the dots; the dots already say someone is writing.
    private var line: String {
        if delayed { return "Still writing. You can keep browsing Orbitara." }
        switch activity.phase {
        case .preparing: return "Looking at your chart…"
        case .awaitingReply: return activity.deep ? "Writing your deep reading…" : "Writing back…"
        }
    }

    var body: some View {
        // A reply about to arrive: the astrologer's name, then the dots where the words will be.
        VStack(alignment: .leading, spacing: 12) {
            AstrologerHeader()
            TypingDots(paused: !visible)
            Text(line).textStyle(.todayCaption).foregroundStyle(.inkMuted)
                .padding(.leading, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your astrologer is writing. \(line)")
        .accessibilityAddTraits(.updatesFrequently)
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
