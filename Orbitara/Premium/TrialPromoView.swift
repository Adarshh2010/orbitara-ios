import RevenueCat
import SwiftUI
import UserNotifications

/// The yearly plan's free trial as the App Store will start it (Android: ui/premium/TrialPromo.kt):
/// its length in days, the live yearly price, "$0 today" in the store's currency, and the day the
/// plan begins. Built only from a free-trial intro offer Apple says this account can still start.
struct TrialTerms: Equatable {
    let days: Int
    /// "$59.99/year".
    let price: String
    /// "$0", in the store's currency.
    let dueToday: String
    /// "Nov 26": the day the yearly plan begins.
    let billingDate: String

    struct Step: Equatable { let day: String; let title: String; let detail: String }

    /// How the trial works, the way Calm and Headspace lay it out: today, the reminder, the first charge.
    var timeline: [Step] {
        [Step(day: "Today", title: "Everything opens", detail: "Full access to all of Pro, for \(dueToday)."),
         Step(day: "Day \(days - 1)", title: "A reminder from us", detail: "A note the day before your trial ends."),
         Step(day: "Day \(days)", title: "Your Pro year begins",
              detail: "\(price.components(separatedBy: "/").first ?? price) for the year, from \(billingDate).")]
    }

    /// Apple's renewal terms, in the paywall's positive voice.
    var disclosure: String {
        "Free for \(days) days, then \(price) from \(billingDate). Renews automatically. Cancel anytime in Settings."
    }

    static func make(days: Int, price: String, formatter: NumberFormatter?, today: Date = .now) -> TrialTerms? {
        guard (2...14).contains(days), !price.isEmpty,
              let zero = (formatter?.copy() as? NumberFormatter).map({ f -> String? in
                  f.minimumFractionDigits = 0; f.maximumFractionDigits = 0
                  return f.string(from: 0)
              }) ?? nil,
              let billing = Calendar.current.date(byAdding: .day, value: days, to: today) else { return nil }
        return TrialTerms(days: days, price: price, dueToday: zero,
                          billingDate: billing.formatted(.dateTime.month(.abbreviated).day()))
    }

    /// The yearly package's trial, only when it is counted in days and Apple says it can start.
    static func make(_ package: Package?, eligible: Bool) -> TrialTerms? {
        guard eligible, let package, package.packageType == .annual,
              let offer = package.storeProduct.introductoryDiscount, offer.paymentMode == .freeTrial,
              offer.subscriptionPeriod.unit == .day else { return nil }
        return make(days: offer.subscriptionPeriod.value, price: "\(package.storeProduct.localizedPriceString)/year",
                    formatter: package.storeProduct.priceFormatter)
    }
}

/// Onboarding's offer step: the trial promo for readers who can still start the yearly plan's free
/// trial; "See all plans", and every account Apple offers no trial to, gets the full Pro paywall.
struct OnboardingOfferView: View {
    let profile: UserProfile
    let onClose: () -> Void

    @State private var store = PurchaseService.shared
    @State private var showsPlans = false
    @State private var checked = false

    private var annual: Package? { store.packages.first { $0.packageType == .annual } }
    private var terms: TrialTerms? {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "orbitaraTrialDemo") {
            return TrialTerms(days: 3, price: "$59.99/year", dueToday: "$0", billingDate: "Nov 26")
        }
        #endif
        return TrialTerms.make(annual, eligible: store.annualTrialEligible)
    }

    var body: some View {
        Group {
            if let terms, !showsPlans {
                TrialPromoView(terms: terms, package: annual, profile: profile, onClose: onClose, onSeePlans: { showsPlans = true })
            } else if showsPlans || checked {
                PaywallView(reason: .onboarding, onClose: onClose, onboardingProfile: profile)
            } else {
                Color.canvas.ignoresSafeArea()
            }
        }
        .task {
            store.configure()
            if store.packages.isEmpty { await store.loadPackages() }
            checked = true
        }
    }
}

/// "Start your 3-day free trial": $0 today and how the three days go, then one button. The Pro
/// paywall's look, its renewal terms with Terms, Privacy and Restore, and "Stay on free".
struct TrialPromoView: View {
    let terms: TrialTerms
    let package: Package?
    var profile: UserProfile? = nil
    let onClose: () -> Void
    let onSeePlans: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var store = PurchaseService.shared
    @State private var working = false
    @State private var message: String?
    @State private var succeeded = false
    @State private var showsWelcome = false
    @State private var finishedWelcome = false
    @State private var session = ProfileStore.shared.lease

    private static let headlineStyle = OrbitaraTextStyle(face: .serif, weight: .regular, size: 42, lineHeight: 45, tracking: -0.7)
    private var scrollsFooter: Bool { dynamicTypeSize >= .xxLarge }
    private var ownsSession: Bool { ProfileStore.shared.isCurrent(session) }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let firstName { Eyebrow("For \(firstName)").padding(.bottom, 10) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Start your \(terms.days)-day").foregroundStyle(.ink)
                        Text("free trial.").italic().foregroundStyle(.gold)
                    }
                    .textStyle(Self.headlineStyle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text(terms.dueToday)
                            .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 36, lineHeight: 40, tracking: 0))
                            .foregroundStyle(.ink)
                        Text("today").textStyle(.todayBody.size(17, lineHeight: 22)).foregroundStyle(.inkSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .padding(.top, 14)
                    // What the trial opens, first: the Pro paywall's own inventory, one line per
                    // real gate, so the promo sells the product and not only the price.
                    Text("What you get")
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 26, lineHeight: 31, tracking: 0))
                        .foregroundStyle(.ink)
                        .padding(.top, 30)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(ProBenefits.inventory, id: \.self) { item in
                            HStack(spacing: 14) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.gold)
                                    .frame(width: 18)
                                Text(item)
                                    .textStyle(.todayBody.size(17, lineHeight: 22).weight(.semibold))
                                    .foregroundStyle(.ink)
                            }
                            .padding(.vertical, 8)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, 6)
                    Text("How the trial works")
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 26, lineHeight: 31, tracking: 0))
                        .foregroundStyle(.ink)
                        .padding(.top, 30)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(terms.timeline.enumerated()), id: \.offset) { index, step in
                            stepRow(step, first: index == 0, last: index == terms.timeline.count - 1)
                        }
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 24)
                }
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.top, 26)
                if scrollsFooter { footer }
            }
            .scrollIndicators(.hidden)
            if !scrollsFooter { footer }
        }
        .background {
            ZStack {
                Color.canvas
                EngravedSky(plate: signPlate, placement: .headerEnd, intensity: 0.9)
            }
            .ignoresSafeArea()
        }
        .tint(.gold)
        .interactiveDismissDisabled(working)
        .fullScreenCover(isPresented: $showsWelcome, onDismiss: { if finishedWelcome { onClose() } }) {
            ProConfirmationView { finishedWelcome = true; showsWelcome = false }
        }
        .onChange(of: ProfileStore.shared.lease) { showsWelcome = false; finishedWelcome = false; succeeded = false; message = nil }
        .modifier(PaywallTelemetryModifier(surface: .subscription, trigger: .chart, entitled: AccountPresentation.shared.isPremium, converted: succeeded))
        .sensoryFeedback(.success, trigger: succeeded)
    }

    private var firstName: String? {
        let first = profile?.name.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty || first.count > 20 ? nil : first
    }

    private var signPlate: SkyPlate {
        guard let p = profile, (1 ... 12).contains(p.birthMonth), (1 ... 31).contains(p.birthDay) else { return .orion }
        return SkyPlate.forSign(SunSign.name(profile: p)) ?? .orion
    }

    private var topBar: some View {
        HStack {
            Text("Orbitara")
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 26, lineHeight: 30, tracking: 0))
                .foregroundStyle(.ink)
            Text("PRO")
                .font(OrbitaraFont.sans(10, .bold)).tracking(1.2)
                .foregroundStyle(.gold)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.gold.opacity(0.45), lineWidth: 1))
            Spacer()
            Button(succeeded ? "Continue" : "Stay on free") { stayOnFree() }
                .textStyle(.todayCaption.size(13))
                .foregroundStyle(.inkSecondary)
                .frame(minHeight: 44)
                .padding(.horizontal, 12)
                .disabled(working)
        }
        .padding(.leading, 24)
        .padding(.trailing, 12)
        .padding(.top, 8)
    }

    /// One stop on the timeline: a gold point on a hairline, the day, what happens.
    private func stepRow(_ step: TrialTerms.Step, first: Bool, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Rectangle().fill(first ? Color.clear : Color.hairline).frame(width: 1, height: 6)
                Circle().fill(first ? Color.gold : Color.canvas).frame(width: 11, height: 11)
                    .overlay(Circle().strokeBorder(Color.gold, lineWidth: 1.5))
                if !last { Rectangle().fill(Color.hairline).frame(width: 1).frame(maxHeight: .infinity) }
            }
            .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(step.day.uppercased())
                    .font(OrbitaraFont.sans(12, .bold)).tracking(1)
                    .foregroundStyle(.gold)
                Text(step.title)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 20, lineHeight: 25, tracking: 0))
                    .foregroundStyle(.ink)
                Text(step.detail)
                    .textStyle(.todayBody.size(15, lineHeight: 21))
                    .foregroundStyle(.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, last ? 0 : 18)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Hairline()
            VStack(spacing: 0) {
                if let message {
                    Text(message)
                        .textStyle(.todayCaption.size(12))
                        .foregroundStyle(succeeded ? Color.inkSecondary : Color.red)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 8)
                }
                Button { succeeded ? onClose() : start() } label: {
                    HStack(spacing: 10) {
                        if working { ProgressView().tint(.inkSecondary) }
                        Text(working ? "Opening checkout…" : succeeded ? "Continue" : "Start my free trial")
                    }
                    .textStyle(.todayBody.size(16).weight(.semibold))
                    .foregroundStyle(canStart || succeeded ? Color.primaryInk : Color.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(canStart || succeeded ? Color.primaryFill : Color.primaryFill.opacity(0.2), in: Capsule())
                }
                .buttonStyle(.orbitaraPress)
                .disabled(working || !(canStart || succeeded))
                if !succeeded {
                    Button("See all plans", action: onSeePlans)
                        .textStyle(.todayBody.size(14).weight(.semibold))
                        .foregroundStyle(.gold)
                        .frame(minHeight: 44)
                        .disabled(working)
                }
                VStack(spacing: 4) {
                    Text(succeeded ? "Orbitara Pro is active on your account." : terms.disclosure)
                        .textStyle(.todayCaption.size(11))
                        .foregroundStyle(.inkMuted)
                        .multilineTextAlignment(.center)
                    let layout = scrollsFooter ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 14))
                    layout {
                        Link("Terms", destination: URL(string: "https://myorbitara.app/terms.html")!).frame(minWidth: 44, minHeight: 44)
                        Link("Privacy", destination: URL(string: "https://myorbitara.app/privacy.html")!).frame(minWidth: 44, minHeight: 44)
                        Button("Restore") { restore() }.disabled(working).frame(minWidth: 44, minHeight: 44)
                    }
                    .textStyle(.todayCaption.size(11))
                    .foregroundStyle(.inkSecondary)
                }
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .background(Color.canvas.ignoresSafeArea(edges: .bottom))
    }

    private var canStart: Bool {
        ownsSession && AuthService.shared.isSignedIn && package != nil && !working && !store.checkoutInProgress && !succeeded
    }

    private func stayOnFree() {
        guard !working else { return }
        // Closing an offer is not the moment to ask for a rating.
        if !succeeded { EngagementStore.shared.noteSetback() }
        onClose()
    }

    private func start() {
        guard canStart, let package else { return }
        working = true
        message = nil
        let expected = session
        let started = Date()
        Task {
            let outcome = await store.purchase(package, expected: expected)
            working = false
            guard ProfileStore.shared.isCurrent(expected), AuthService.shared.isSignedIn else { return }
            switch outcome {
            case .success:
                succeeded = true
                showsWelcome = true
                message = "Orbitara Pro is active on your account."
                await TrialReminder.schedule(startedAt: started, terms: terms)
            case .cancelled:
                break
            case .failure(let text):
                message = text
            }
        }
    }

    private func restore() {
        guard ownsSession, !working, !store.checkoutInProgress else { return }
        working = true
        message = nil
        let expected = session
        Task {
            let outcome = await store.restore(expected: expected)
            working = false
            guard ProfileStore.shared.isCurrent(expected), AuthService.shared.isSignedIn else { return }
            if case .restored(isPro: true, syncing: false) = outcome {
                succeeded = true
                showsWelcome = true
                message = "Orbitara Pro is active on your account."
            } else {
                message = outcome.message
            }
        }
    }
}

/// The reminder the promo promises: one notification the day before the free trial ends, at the
/// hour the trial started but never before noon (the notification budget). Delivered only if the
/// reader allows notifications, which onboarding asks next.
enum TrialReminder {
    static let identifier = "orbitara.trial.reminder"

    static func fireDate(startedAt: Date, days: Int, calendar: Calendar = .current) -> Date? {
        guard days >= 2, var at = calendar.date(byAdding: .day, value: days - 1, to: startedAt) else { return nil }
        if calendar.component(.hour, from: at) < 12 {
            at = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: at) ?? at
        }
        return at
    }

    static func schedule(startedAt: Date, terms: TrialTerms) async {
        guard let fire = fireDate(startedAt: startedAt, days: terms.days) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Your free trial ends tomorrow"
        content.body = "Your Orbitara Pro year begins on \(terms.billingDate) at \(terms.price.components(separatedBy: "/").first ?? terms.price). You can manage your plan anytime in Settings."
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let request = UNNotificationRequest(identifier: identifier, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        try? await UNUserNotificationCenter.current().add(request)
    }
}
