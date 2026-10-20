import SwiftUI

/// Stand-in for a tab whose Android screen has not been ported yet. See PORTING.md.
struct PortPending: View {
    let title: String
    let source: String

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Eyebrow("Coming to iPhone")
                Text(title)
                    .textStyle(.heroHeadline)
                    .foregroundStyle(.ink)
                Text(source)
                    .textStyle(.technical)
                    .foregroundStyle(.inkMuted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(title)
            .toolbarTitleDisplayMode(.inlineLarge)
        }
    }
}

struct AskView: View {
    let profile: UserProfile
    var body: some View { PortPending(title: "Ask", source: "ui/ask/AskScreen.kt") }
}

struct JournalView: View {
    var body: some View { PortPending(title: "Journal", source: "ui/journal/JournalScreen.kt") }
}

struct ExploreView: View {
    let profile: UserProfile
    var body: some View { PortPending(title: "Explore", source: "ui/explore/ExploreScreen.kt") }
}

struct ProfileView: View {
    let profile: UserProfile
    var body: some View { PortPending(title: "Profile", source: "ui/profile/ProfileScreen.kt") }
}
