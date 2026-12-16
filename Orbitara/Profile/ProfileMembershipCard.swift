import SwiftUI

/// Android's quiet membership entry. Paid checkout stays on the existing paywall.
struct ProfileMembershipCard: View {
    let isPro: Bool
    var coupon: EntryCoupon? = nil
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
                Text(isPro ? "Your membership, all in one place." : ProBenefits.membershipSummary)
                    .textStyle(.todayBody.size(14, lineHeight: 22)).foregroundStyle(.inkSecondary)
                // A free plan also carries the reader's coupon (NEW15 and its clock, or COMEBACK10).
                if !isPro, let coupon {
                    EntryCouponLines(coupon: coupon, lineStyle: .todayBody.size(14, lineHeight: 19), lineColor: .gold, joined: true)
                }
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
