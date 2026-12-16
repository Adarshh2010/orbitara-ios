import RevenueCat
import SwiftUI

/// The checkout's coupon line (Android: CouponsRow): "Coupons" on the left; on the right the
/// applied code, or the one ending soonest with its real time left, or how many apply. A tap
/// opens every coupon.
struct CouponsRow: View {
    let coupons: [ProCoupon]
    let appliedCode: String?
    let action: () -> Void

    private var timed: ProCoupon? { coupons.first { $0.eligible && $0.endsAt != nil } }

    private func right(_ now: Date) -> String {
        let eligible = coupons.filter(\.eligible).count
        if let appliedCode { return "\(appliedCode) applied" }
        if let timed, let ends = timed.endsAt { return "\(timed.code) ends in \(Coupons.timeLeft(ends, now: now))" }
        return eligible > 0 ? "\(eligible) available" : "See coupons"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: action) {
            TimelineView(.periodic(from: .now, by: appliedCode == nil && timed != nil ? 1 : 3600)) { context in
                HStack(spacing: 4) {
                    Text("Coupons")
                        .textStyle(.todayBody.size(15).weight(.semibold))
                        .foregroundStyle(.ink)
                    Spacer(minLength: 8)
                    Text(right(context.date))
                        .textStyle(.todayCaption.size(13).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.gold)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.gold)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(shape)
                .overlay(shape.strokeBorder(appliedCode != nil ? Color.gold : Color.hairline, lineWidth: 1))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Coupons. \(right(context.date))")
            }
        }
        .buttonStyle(.orbitaraRowPress)
    }
}

/// Every coupon, as a checkout lists them (Android: CouponsSheet): a code field with Apply, then
/// each code with what it takes off in the store's own prices, its real deadline counting down,
/// and Apply. A coupon that does not apply says why, dimmed. A typed code is checked against the
/// same list.
struct CouponsSheet: View {
    let coupons: [ProCoupon]
    let appliedCode: String?
    let onApply: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var typedError: String?
    @FocusState private var fieldFocused: Bool

    private var clockEnds: Date? { coupons.filter(\.eligible).compactMap(\.endsAt).max() }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Coupons")
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 30, lineHeight: 35, tracking: 0))
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                    codeField
                    if let typedError {
                        Text(typedError)
                            .textStyle(.todayCaption.size(13))
                            .foregroundStyle(.red)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                    TimelineView(.periodic(from: .now, by: clockEnds == nil ? 3600 : 1)) { context in
                        VStack(spacing: 12) {
                            ForEach(coupons) { card($0, now: context.date) }
                        }
                    }
                    Text("One coupon at a time. Each takes off the first year or month only, then the plan renews at its full price.")
                        .textStyle(.todayCaption.size(12, lineHeight: 17))
                        .foregroundStyle(.inkMuted)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .tint(.gold)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var codeField: some View {
        HStack(spacing: 10) {
            TextField("Enter a code", text: $typed)
                .textStyle(.todayBody.weight(.semibold))
                .tracking(1)
                .foregroundStyle(.ink)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($fieldFocused)
                .onSubmit(applyTyped)
                .onChange(of: typed) { _, value in
                    let clean = String(value.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(16))
                    if clean != value { typed = clean }
                    typedError = nil
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(fieldFocused ? Color.gold : Color.hairline, lineWidth: 1))
            Button("Apply", action: applyTyped)
                .textStyle(.todayBody.weight(.semibold))
                .foregroundStyle(typed.isEmpty ? Color.inkMuted : Color.gold)
                .frame(minWidth: 44, minHeight: 44)
                .disabled(typed.isEmpty)
        }
    }

    private func applyTyped() {
        let match = coupons.first { $0.code.caseInsensitiveCompare(typed) == .orderedSame }
        if let match {
            if match.eligible { onApply(match.code); dismiss() }
            else { typedError = match.reason ?? "That code doesn't apply to you." }
        } else {
            typedError = Coupons.byCode(typed) != nil ? "That code isn't open on your account yet." : "That code isn't one of ours."
        }
    }

    private func card(_ c: ProCoupon, now: Date) -> some View {
        let on = c.code == appliedCode
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let plan = c.packageType == .monthly ? "monthly" : "yearly"
        let sub = ([c.saving.map { "You save \($0)" }, "On the \(plan) plan" + (c.packageType == .annual ? ", in place of the free trial" : "")]
            .compactMap { $0 }).joined(separator: ". ") + "."
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(c.code)
                    .textStyle(.todayBody.size(14).weight(.semibold))
                    .tracking(1.6)
                    .foregroundStyle(c.eligible ? Color.gold : Color.inkSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder((c.eligible ? Color.gold : Color.hairline).opacity(0.7), lineWidth: 1))
                Spacer()
                if c.eligible {
                    Button(on ? "Remove" : "Apply") { onApply(on ? nil : c.code); dismiss() }
                        .textStyle(.todayBody.weight(.semibold))
                        .foregroundStyle(on ? Color.inkSecondary : Color.gold)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel(on ? "Remove \(c.code)" : "Apply \(c.code)")
                }
            }
            Text(c.coupon.title)
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 21, lineHeight: 26, tracking: 0))
                .foregroundStyle(.ink)
                .padding(.top, 10)
            Text(sub)
                .textStyle(.todayCaption.size(13, lineHeight: 18))
                .monospacedDigit()
                .foregroundStyle(.inkSecondary)
                .padding(.top, 4)
            if c.eligible, let ends = c.endsAt {
                Text(Coupons.endsIn(ends, now: now))
                    .textStyle(.todayCaption.size(13).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.gold)
                    .padding(.top, 6)
            } else if !c.eligible, let reason = c.reason {
                Text(reason)
                    .textStyle(.todayCaption.size(13))
                    .foregroundStyle(.inkMuted)
                    .padding(.top, 6)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(shape.strokeBorder(on ? Color.gold : Color.hairline, lineWidth: on ? 1.5 : 1))
        .opacity(c.eligible ? 1 : 0.55)
        .accessibilityElement(children: .contain)
    }
}

/// The NEW15 or COMEBACK10 line a Pro entry carries, with its live clock (Today, Ask, Profile).
struct EntryCouponLines: View {
    let coupon: EntryCoupon
    var lineStyle: OrbitaraTextStyle = .todayCaption.size(14, lineHeight: 19)
    var lineColor: Color = .ink
    var joined = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: coupon.endsAt == nil ? 3600 : 1)) { context in
            if coupon.live(at: context.date) {
                let clock = coupon.clock(at: context.date)
                if joined {
                    Text(coupon.line + (clock.map { ". \($0)" } ?? ""))
                        .textStyle(lineStyle)
                        .monospacedDigit()
                        .foregroundStyle(lineColor)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(coupon.line)
                            .textStyle(lineStyle)
                            .foregroundStyle(lineColor)
                        if let clock {
                            Text(clock)
                                .textStyle(.todayCaption.size(13, lineHeight: 18).weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.gold)
                        }
                    }
                }
            }
        }
    }
}
