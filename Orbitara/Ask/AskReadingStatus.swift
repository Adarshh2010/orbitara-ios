import SwiftUI

struct AskReadingStatus: View {
    let activity: AskReadingActivity
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var delayed = false
    @State private var step = Self.steps[0]

    private static let steps = ["Opening your chart", "Reading your birth chart", "Reading your Moon sign", "Checking this season’s transits",
        "Reading your Sun sign", "Checking your rising sign", "Looking at today’s sky", "Reading your current dasha period"]

    private var visible: Bool { router.tab == .ask && scenePhase == .active }

    /// The first line opens the chart; then the chart steps turn over until the answer arrives.
    private var line: String { step + "…" }

    var body: some View {
        // The astrologer's name, then one line: the body turning, and beside it the work being done.
        VStack(alignment: .leading, spacing: 12) {
            AstrologerHeader()
            HStack(spacing: 14) {
                TypingBody(step: step, paused: !visible)
                Text(line).textStyle(.ritual.size(18, lineHeight: 24)).foregroundStyle(.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(step).transition(.opacity)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.42), value: step)
            if delayed {
                Text(activity.deep ? "A Deep Reading takes a little longer. Still writing." : "Taking a little longer than usual. Still writing.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(delayed ? "Your astrologer is still writing" : "Your astrologer is writing")
        .accessibilityAddTraits(.updatesFrequently)
        .task(id: visible) {
            guard visible else { return }
            var deck: [String] = []
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1.4)) } catch { return }
                if deck.isEmpty {
                    deck = Self.steps.dropFirst().shuffled()
                    if deck.first == step { deck.append(deck.removeFirst()) }
                }
                step = deck.removeFirst()
            }
        }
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
