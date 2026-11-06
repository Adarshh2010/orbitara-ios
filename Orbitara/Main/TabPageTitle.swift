import SwiftUI

/// A tab's own title (Android: each tab's header), set in the serif right under the status bar,
/// with the page's actions on the same line. Used in place of the system large title, whose empty
/// bar row above it left a gap at the top of the page.
struct TabPageTitle<Actions: View>: View {
    let title: String
    @ViewBuilder var actions: Actions

    init(_ title: String, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.title = title
        self.actions = actions()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            Text(title)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 38, lineHeight: 44, tracking: -0.3))
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            actions
                .foregroundStyle(.gold)
        }
        .frame(minHeight: 48)
    }
}
