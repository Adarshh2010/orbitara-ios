import SwiftUI

/// Android's quiet membership entry. Paid checkout stays on the existing paywall.
struct ProfileMembershipCard: View {
    let isPro: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Orbitara Pro")
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .medium, size: 27, lineHeight: 33, tracking: 0))
                        .foregroundStyle(.ink)
                    Spacer(minLength: 12)
                    if isPro {
                        Text("Active").textStyle(.todayCaption).foregroundStyle(.gold)
                    } else {
                        Image(systemName: "chevron.right").foregroundStyle(.inkSecondary)
                    }
                }
                Text(isPro ? "Your membership, all in one place." : "15 questions each day. Deep Readings. Your complete birth chart.")
                    .textStyle(.todayBody.size(14, lineHeight: 22)).foregroundStyle(.inkSecondary)
                Text(isPro ? "Manage plan" : "Explore Pro")
                    .textStyle(.todayCaption).foregroundStyle(.gold)
                    .frame(minHeight: 44, alignment: .center)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
