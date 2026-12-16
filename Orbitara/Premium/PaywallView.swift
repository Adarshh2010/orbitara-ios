import RevenueCat
import SwiftUI

/// Orbitara Pro (Android: PremiumScreen and ProPaywallContent), adapted to native iOS scrolling and
/// text sizes. A serif promise over the reader's own constellation, everything Pro opens (each
/// stays closed on free), the free days set out by date, then a pinned footer: the three plans at
/// their live App Store prices with a daily figure, the Coupons row, the full terms just above a
/// button that names only the action, and Terms, Privacy and Restore (Apple asks for Restore).
struct PaywallView: View {
    /// Why the paywall opened, which picks its headline.
    enum Reason {
        case general, onboarding, deepReading, intimacy, tarot, questions, palm, numerology, chart, week, longerQuestions, skyAhead, moonRitual, sound, rising

        var headline: String {
            switch self {
            case .general: "Everything your\nchart can answer."
            case .onboarding: "Get to know\nyour whole chart."
            case .deepReading: "See what changes\nthe reading."
            case .intimacy: "Understand how\nyou connect."
            case .tarot: "One question.\nA wider perspective."
            case .questions: "There’s more\nto your question."
            case .palm: "Your palm,\na closer reading."
            case .numerology: "Go deeper into\nyour numbers."
            case .chart: "Read the rest\nof your birth chart."
            case .week: "Read the rest\nof your week."
            case .longerQuestions: "Room for the\nwhole question."
            case .skyAhead: "See more of\nyour sky ahead."
            case .moonRitual: "Read the rest\nof your Moon ritual."
            case .sound: "Find the right\nsound for today."
            case .rising: "Read the rest\nof your Rising."
            }
        }

        var line: String {
            switch self {
            case .general: "Keep exploring love, work and what comes next with Orbitara Pro."
            case .onboarding: "Ask about the chart you just discovered, with more questions and deeper readings."
            case .deepReading: "Ask about the same situation and see which chart factors carry the most weight. A Deep Reading uses one of your Ask questions."
            case .intimacy: "Explore your relationship questions with deeper, personal readings."
            case .tarot: "Open the three-card spread, with more ways to explore what’s on your mind."
            case .questions: "Keep exploring love, work and what comes next with Orbitara Pro."
            case .palm: "Open the life line and mounts chapters alongside your heart and head reading."
            case .numerology: "Explore each number’s turning point, a practice to try, and how your three numbers fit together."
            case .chart: "Explore the written readings for every planet and house, alongside your chart’s placements."
            case .week: "See seven days of Moon placements, the week’s transits and a journal prompt."
            case .longerQuestions: "Give your question more context. Pro supports longer drafts, and yours will be waiting when you return."
            case .skyAhead: "See the next two years of changes in your chart and ask about any date."
            case .moonRitual: "Open all three steps for the next New or Full Moon in your chart."
            case .sound: "Open every frequency in the sound library."
            case .rising: "Read your whole Rising reading every day, alongside your Sun and Moon."
            }
        }
    }

    var reason: Reason = .general
    var onClose: (() -> Void)? = nil
    var onboardingProfile: UserProfile? = nil
    var fromAsk = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = PurchaseService.shared
    @State private var selected: String?
    @State private var working = false
    @State private var message: String?
    @State private var succeeded = false
    @State private var showsWelcome = false
    @State private var finishedWelcome = false
    @State private var session = ProfileStore.shared.lease
    @State private var coupons = CouponStore.shared
    /// Nothing arrives applied: the reader applies a coupon themself, from the Coupons sheet.
    @State private var appliedCode: String?
    @State private var showsCoupons = false
    /// A plain note (a coupon that ended) rather than an error.
    @State private var messageIsNote = false
    /// The clock coupons are judged by, read again the moment NEW15's 48 hours run out.
    @State private var couponClock = Date.now
    @State private var shownCoupons: Set<String> = []

    /// Every general Pro paywall (and the onboarding one) leads with what the reader came for,
    /// from their onboarding answer (as on Android). Pages opened from one feature (the question
    /// limit, tarot, a relationship question) keep their own words.
    private var headlineText: String {
        let focus = reason == .onboarding ? onboardingProfile?.coreFocus : ProfileStore.shared.profile?.coreFocus
        if [.general, .onboarding, .palm, .numerology, .chart].contains(reason), let topic = ReaderFocus.primary(focus ?? "") {
            return ReaderFocus.paywallHeadline(topic)
        }
        return reason.headline
    }

    /// Large text keeps prices and terms in the same scroll view instead of covering the page.
    private var scrollsCheckout: Bool { dynamicTypeSize >= .xxLarge }
    private var ownsSession: Bool { ProfileStore.shared.isCurrent(session) }
    private var alreadyPro: Bool { ownsSession && AccountState.shared.serverPremium }
    private var readyToContinue: Bool { succeeded || alreadyPro }
    private var activationPending: Bool { ownsSession && !readyToContinue && store.needsProActivation }
    private var welcomeAction: String {
        switch reason {
        case .general: "Start asking"
        case .onboarding: "Continue"
        case .week, .skyAhead: "Back to my forecast"
        case .moonRitual: "Back to my ritual"
        case .sound: "Back to Sound"
        case .longerQuestions: "Back to my draft"
        case .deepReading: "Back to Ask"
        case .questions: fromAsk ? "Back to Ask" : "Continue"
        case .chart: "Back to my chart"
        case .intimacy, .tarot, .palm, .numerology, .rising: "Back to my reading"
        }
    }

    private func close() {
        // A paywall closed without buying is not the moment to ask for a rating.
        if !readyToContinue && !activationPending { EngagementStore.shared.noteSetback() }
        if let onClose { onClose() } else { dismiss() }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let firstName {
                        Eyebrow("For \(firstName)")
                            .padding(.bottom, 10)
                    }
                    headline
                    Text(reason.line)
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                        .padding(.top, 12)
                    if reason == .deepReading {
                        deepReadingExample.padding(.top, 22)
                    }
                    Text("What Pro opens")
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 26, lineHeight: 31, tracking: 0))
                        .foregroundStyle(.ink)
                        .padding(.top, 30)
                    // What the reader keeps going without: each line below stays closed on free.
                    Text("Each of these stays closed on free.")
                        .textStyle(.todayCaption.size(13, lineHeight: 18))
                        .foregroundStyle(.inkSecondary)
                        .padding(.top, 4)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(ProBenefits.inventory, id: \.self) { item in
                            HStack(spacing: 14) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.gold)
                                    .frame(width: 18)
                                ProBenefitText(item: item)
                                    .textStyle(.todayBody.size(17, lineHeight: 22).weight(.semibold))
                                    .foregroundStyle(.ink)
                            }
                            .padding(.vertical, 10)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, 8)
                    // Real readers' words about Pro, when there are any (the rating sits in the footer).
                    ReaderVoices(topic: .general, limit: 3, showRating: false)
                        .padding(.top, 22)
                    reassurance.padding(.top, 34)
                    Text(ProBenefits.separateReports)
                        .textStyle(.todayCaption.size(12, lineHeight: 17))
                        .foregroundStyle(.inkMuted)
                        .padding(.top, 18)
                        .padding(.bottom, 24)
                }
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.top, 26)
                if scrollsCheckout { footer }
            }
            .scrollIndicators(.hidden)
            if !scrollsCheckout { footer }
        }
        .background {
            ZStack {
                Color.canvas
                EngravedSky(plate: signPlate, placement: .headerEnd, intensity: 0.9)
            }
            .ignoresSafeArea()
        }
        .tint(.gold)
        .task {
            store.configure()
            if !alreadyPro, store.packages.isEmpty { await store.loadPackages() }
        }
        .task {
            guard ownsSession, AuthService.shared.isSignedIn else { return }
            await AccountState.shared.refresh()
        }
        .onChange(of: store.packages.map(\.identifier), initial: true) {
            guard selectedPackage == nil else { return }
            // Yearly is chosen when the page opens: the free trial and the lowest daily price.
            selected = (store.packages.first { $0.packageType == .annual } ?? store.packages.first)?.identifier
        }
        // A page left open does not keep a coupon that has ended: the clock is read again then.
        .task(id: coupons.createdAt) {
            guard let ends = coupons.createdAt?.addingTimeInterval(Coupons.window) else { return }
            let wait = ends.timeIntervalSinceNow
            guard wait > 0 else { return }
            try? await Task.sleep(for: .seconds(wait + 0.5))
            couponClock = .now
        }
        .onChange(of: proCoupons.filter(\.eligible).map(\.code), initial: true) { _, codes in
            for code in codes where !shownCoupons.contains(code) {
                shownCoupons.insert(code)
                if let c = Coupons.byCode(code) { coupons.log(.offerShown, c) }
            }
            // A coupon that ended while applied comes off, and the reader is told so in plain words.
            if let code = appliedCode, !codes.contains(code) {
                appliedCode = nil
                message = Coupons.endedNote(code)
                messageIsNote = true
            }
        }
        .sheet(isPresented: $showsCoupons) {
            CouponsSheet(coupons: proCoupons, appliedCode: applied?.code, onApply: applyCoupon)
        }
        .interactiveDismissDisabled(working)
        .fullScreenCover(isPresented: $showsWelcome, onDismiss: {
            if finishedWelcome && ownsSession {
                close()
                if reason == .general { AppRouter.shared.tab = .ask }
            }
        }) {
            ProConfirmationView(continueTitle: welcomeAction) { finishedWelcome = true; showsWelcome = false }
        }
        .onChange(of: ProfileStore.shared.lease) {
            showsWelcome = false; finishedWelcome = false; succeeded = false; message = nil
        }
        .modifier(PaywallTelemetryModifier(surface: .subscription, trigger: reason.telemetryTrigger, entitled: AccountPresentation.shared.isPremium, converted: succeeded))
        .sensoryFeedback(.success, trigger: succeeded)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private static let headlineStyle = OrbitaraTextStyle(face: .serif, weight: .regular, size: 42, lineHeight: 45, tracking: -0.7)

    private var firstName: String? {
        let first = readerProfile?.name.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty || first.count > 20 ? nil : first
    }

    private var signPlate: SkyPlate {
        guard let p = readerProfile, (1 ... 12).contains(p.birthMonth), (1 ... 31).contains(p.birthDay) else { return .orion }
        return SkyPlate.forSign(SunSign.name(profile: p)) ?? .orion
    }

    private var readerProfile: UserProfile? {
        guard ownsSession else { return nil }
        return reason == .onboarding ? onboardingProfile : ProfileStore.shared.profile
    }

    private var closeTitle: String {
        if readyToContinue { return "Continue" }
        if activationPending { return "Done" }
        return reason == .onboarding ? "Continue without Pro" : "Stay on free"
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
            Button(closeTitle) { close() }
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

    /// The promise, its second line in gold italic.
    private var headline: some View {
        let lines: [String] = headlineText.components(separatedBy: "\n")
        return VStack(alignment: .leading, spacing: 0) {
            Text(lines[0]).foregroundStyle(.ink)
            if lines.count > 1 {
                Text(lines[1]).italic().foregroundStyle(.gold)
            }
        }
        .textStyle(Self.headlineStyle)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var deepReadingExample: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow("Example question")
                Text("Should I wait for a promotion or start applying?")
                    .textStyle(.todayBody.weight(.semibold))
                    .foregroundStyle(.ink)
            }
            exampleExcerpt("Standard reading",
                "Start applying while you ask your manager for a clearer path. Mars sits in the part of your chart about work, so moving first suits you.")
            Hairline()
            exampleExcerpt("Deep Reading",
                "Mars sits in the part of your chart about your career, so you do best when you move first. Saturn sits in the part about your daily work, which rewards steady effort over a quick jump. If your manager can name what a promotion needs and give you a date, give it that window. If the answer stays vague, look for a role with more ownership.")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.hairline, lineWidth: 1))
    }

    private func exampleExcerpt(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).textStyle(.todayCaption.weight(.semibold)).foregroundStyle(.gold)
            Text(text).textStyle(.todayBody.size(15, lineHeight: 22)).foregroundStyle(.ink)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - The pinned footer

    private var footer: some View {
        Group {
            if activationPending {
                ProActivationFooter(working: working, message: message, onCheck: checkActivation)
            } else {
                checkoutFooter
            }
        }
        .background(Color.canvas.ignoresSafeArea(edges: .bottom))
    }

    private var checkoutFooter: some View {
        VStack(spacing: 0) {
            Hairline()
            VStack(spacing: 0) {
                if !readyToContinue {
                    planRow
                        .padding(.top, 12)
                        .padding(.bottom, 10)
                    if !proCoupons.isEmpty {
                        CouponsRow(coupons: proCoupons, appliedCode: applied?.code) { showsCoupons = true }
                            .disabled(working)
                            .padding(.bottom, 10)
                    }
                    // The price, how it renews, the trial and how to cancel, in full beside the
                    // button. The button itself names only the action.
                    if selectedPackage != nil {
                        Text(renewalLine)
                            .textStyle(.todayCaption.size(13, lineHeight: 18))
                            .monospacedDigit()
                            .foregroundStyle(.inkSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 10)
                    }
                }
                if let message {
                    Text(message)
                        .textStyle(.todayCaption.size(12))
                        .foregroundStyle(readyToContinue || messageIsNote ? Color.inkSecondary : Color.red)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 8)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                Button {
                    if readyToContinue { close() } else { buy() }
                } label: {
                    HStack(spacing: 10) {
                        if working { ProgressView().tint(.inkSecondary) }
                        Text(buttonTitle)
                    }
                    .textStyle(.todayBody.size(16).weight(.semibold))
                    .foregroundStyle(canBuy || readyToContinue ? Color.primaryInk : Color.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(canBuy || readyToContinue ? Color.primaryFill : Color.primaryFill.opacity(0.2), in: Capsule())
                }
                .buttonStyle(.orbitaraPress)
                .buyGlow(active: canBuy && !working && !readyToContinue)
                .disabled(working || !(canBuy || readyToContinue))
                disclosure
                    .padding(.top, 8)
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
    }

    private var canBuy: Bool {
        ownsSession && (reason != .onboarding || AuthService.shared.isSignedIn) &&
            !working && !store.checkoutInProgress && !store.loadingPackages && !readyToContinue &&
            !activationPending && selectedPackage != nil
    }

    private var buttonTitle: String {
        if working { return "Opening checkout…" }
        if readyToContinue { return "Continue" }
        guard let package = selectedPackage else {
            return store.loadingPackages ? "Loading…" : "Prices unavailable"
        }
        // Only the action: the price and terms sit in full just above.
        guard let trial = trial(for: package) else { return "Get Pro" }
        if let days = trial.split(separator: " ").first.flatMap({ Int($0) }), trial.hasSuffix("days free") { return "Start my \(days) free days" }
        return "Start my free trial"
    }

    /// The three plans side by side, yearly first, each with its live price and a daily figure
    /// worked out from that price, in the store's currency.
    @ViewBuilder private var planRow: some View {
        let order: [PackageType] = [.annual, .monthly, .weekly]
        let packages = order.compactMap { type in store.packages.first { $0.packageType == type } }
        if packages.isEmpty {
            if store.excludedFreeTrialPlans {
                Text("Subscription plans aren’t available right now.")
                    .textStyle(.todayCaption.size(12))
                    .foregroundStyle(.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                Button {
                    Task { await store.loadPackages() }
                } label: {
                    Text(store.loadingPackages ? "Loading prices…" : "Couldn’t load prices, try again")
                        .textStyle(.todayCaption.size(12))
                        .foregroundStyle(.gold)
                        .frame(minHeight: 44)
                }
                .disabled(store.loadingPackages || !store.isConfigured)
            }
        } else {
            let layout = scrollsCheckout
                ? AnyLayout(VStackLayout(spacing: 10))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                ForEach(packages, id: \.identifier) { package in
                    planColumn(package)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func planColumn(_ package: Package) -> some View {
        let isSelected = package.identifier == selected
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button {
            selected = package.identifier
            message = nil
        } label: {
            VStack(spacing: 0) {
                // The yearly plan is the one to choose: it alone wears a label, its real saving against
                // twelve monthly payments, or "Best value" while that cannot be worked out (Android alike).
                let offer = offerDiscount(for: package)
                Text(offerBadge(for: package) ?? saving(for: package).map { "SAVE \($0)%" } ?? (package.packageType == .annual ? "BEST VALUE" : " "))
                    .font(OrbitaraFont.sans(9.5, .bold)).tracking(0.8)
                    .foregroundStyle(.gold)
                    .lineLimit(scrollsCheckout ? nil : 1)
                Text(package.planName)
                    .textStyle(.todayCaption.size(13).weight(.semibold))
                    .foregroundStyle(.ink)
                    .lineLimit(scrollsCheckout ? nil : 1)
                    .padding(.top, 1)
                Text(offer?.localizedPriceString ?? package.storeProduct.localizedPriceString)
                    .font(OrbitaraFont.sans(16, .semibold)).tracking(-0.3)
                    .foregroundStyle(.ink)
                    .lineLimit(scrollsCheckout ? nil : 1)
                    .minimumScaleFactor(scrollsCheckout ? 1 : 0.7)
                    .padding(.top, 4)
                if offer != nil {
                    // The coupon: the store's full price struck through, the first period at the offer.
                    (Text(package.storeProduct.localizedPriceString).strikethrough() + Text(" first \(Self.period(package))"))
                        .textStyle(.todayCaption.size(10.5))
                        .foregroundStyle(.inkSecondary)
                        .lineLimit(scrollsCheckout ? nil : 1)
                        .minimumScaleFactor(scrollsCheckout ? 1 : 0.8)
                } else {
                    Text("per \(Self.period(package))")
                        .textStyle(.todayCaption.size(10.5))
                        .foregroundStyle(.inkSecondary)
                }
                // Every plan at its daily scale, smaller than the price so the full amount leads.
                if let perDay = offer.flatMap({ Self.perDay($0.price, package) }) ?? Self.perDay(package) {
                    Text("\(perDay) a day")
                        .font(OrbitaraFont.sans(10.5, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.gold)
                        .lineLimit(scrollsCheckout ? nil : 1)
                        .minimumScaleFactor(scrollsCheckout ? 1 : 0.8)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: scrollsCheckout ? nil : .infinity)
            .background(isSelected ? Color.gold.opacity(0.1) : .clear, in: shape)
            .overlay(shape.strokeBorder(isSelected ? Color.gold : Color.hairline, lineWidth: isSelected ? 1.5 : 1))
            .scaleEffect(isSelected || reduceMotion ? 1 : 0.97)
            .animation(OrbitaraMotion.animation(.quick, reduced: reduceMotion), value: isSelected)
        }
        .buttonStyle(.orbitaraRowPress)
        .disabled(working)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Under the button: Terms, Privacy and Restore (Apple asks for Restore on iPhone; the full
    /// renewal terms sit above the button).
    private var disclosure: some View {
        VStack(spacing: 4) {
            if readyToContinue {
                Text("Orbitara Pro is active on your account.")
                    .textStyle(.todayCaption.size(11))
                    .foregroundStyle(.inkMuted)
                    .multilineTextAlignment(.center)
            }
            let layout = scrollsCheckout
                ? AnyLayout(VStackLayout(spacing: 2))
                : AnyLayout(HStackLayout(spacing: 14))
            layout {
                Link("Terms", destination: URL(string: "https://myorbitara.app/terms.html")!).frame(minWidth: 44, minHeight: 44)
                Link("Privacy", destination: URL(string: "https://myorbitara.app/privacy.html")!).frame(minWidth: 44, minHeight: 44)
                Button("Restore") { restore() }.disabled(working).frame(minWidth: 44, minHeight: 44)
            }
            .textStyle(.todayCaption.size(11))
            .foregroundStyle(.inkSecondary)
        }
    }

    /// "3 days free, then $89.99 a year from Dec 19. Renews automatically. Cancel anytime in Settings."
    private var renewalLine: String {
        guard let package = selectedPackage else { return "Prices load from your App Store account." }
        let amount = package.storeProduct.localizedPriceString
        let period = Self.period(package)
        let cancel = "Renews automatically. Cancel anytime in Settings."
        if let offer = offerDiscount(for: package) {
            return "\(offer.localizedPriceString) for your first \(period), then \(amount) a \(period). \(cancel)"
        }
        guard let trial = trial(for: package) else { return "\(amount) a \(period). \(cancel)" }
        let from = Self.trialEnd(package).map { " from \($0)" } ?? ""
        return "\(trial), then \(amount) a \(period)\(from). \(cancel)"
    }

    /// The yearly trial, unless a coupon is applied to it: a coupon takes the place of the trial.
    private func trial(for package: Package) -> String? {
        if offerDiscount(for: package) != nil { return nil }
        return Self.trialLabel(package, eligible: store.annualTrialEligible)
    }

    // MARK: - Coupons

    /// Every coupon whose offer the store returned for this account, eligible or with its reason.
    private var proCoupons: [ProCoupon] {
        let entitled = alreadyPro || AccountPresentation.shared.isPremium
        return Coupons.catalogue.compactMap { c -> ProCoupon? in
            guard let discount = coupons.offers[c.code],
                  let package = store.packages.first(where: { $0.storeProduct.productIdentifier == c.productId }) else { return nil }
            let e = Coupons.eligibility(c, createdAt: coupons.createdAt, hadPro: coupons.hadPro, now: couponClock)
            let full = package.storeProduct.price
            let saving = full > discount.price ? Self.money(full - discount.price, package) : nil
            return ProCoupon(coupon: c, packageType: package.packageType, saving: saving, eligible: e.ok && !entitled,
                             reason: entitled ? "Pro is already active" : e.reason, endsAt: e.endsAt)
        }
        .sorted { ($0.eligible ? 1 : 0, $0.coupon.percent) > ($1.eligible ? 1 : 0, $1.coupon.percent) }
    }

    private var applied: ProCoupon? { proCoupons.first { $0.code == appliedCode && $0.eligible } }

    /// The applied coupon's offer, on the plan it belongs to.
    private func offerDiscount(for package: Package) -> StoreProductDiscount? {
        guard let applied, applied.coupon.productId == package.storeProduct.productIdentifier else { return nil }
        return coupons.offers[applied.code]
    }

    private func offerBadge(for package: Package) -> String? {
        guard offerDiscount(for: package) != nil, let applied else { return nil }
        return "\(applied.coupon.percent)% OFF"
    }

    private func applyCoupon(_ code: String?) {
        let c = proCoupons.first { $0.code == code && $0.eligible }
        appliedCode = c?.code
        message = nil
        messageIsNote = false
        guard let c else { return }
        // A coupon belongs to one plan, so applying it chooses that plan, in view.
        if let package = store.packages.first(where: { $0.storeProduct.productIdentifier == c.coupon.productId }) {
            selected = package.identifier
        }
        coupons.log(.offerApplied, c.coupon)
    }

    /// The free days, by date: today everything opens, the day before the trial ends a reminder
    /// arrives (TrialReminder posts it), and the day it ends the year begins at the store's price.
    /// Without a trial, the one worry left before paying, answered plainly. Then yearly against a
    /// year of weekly, in the store's own prices.
    @ViewBuilder private var reassurance: some View {
        let style = OrbitaraTextStyle(face: .serif, weight: .regular, size: 30, lineHeight: 35, tracking: -0.4)
        if let package = selectedPackage, trial(for: package) != nil, let ends = Self.trialEnd(package) {
            VStack(alignment: .leading, spacing: 14) {
                Text("How your free days work").textStyle(style).foregroundStyle(.ink)
                VStack(alignment: .leading, spacing: 14) {
                    timelineStep("Today", "Everything in Pro opens for you.")
                    if let reminder = Self.trialReminderDay(package) {
                        timelineStep(reminder, "We send you a reminder that your trial ends tomorrow.")
                    }
                    timelineStep(ends, "Your year begins at \(package.storeProduct.localizedPriceString). Cancel in Settings before then and you pay nothing.")
                }
                .padding(.leading, 18)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Color.gold.opacity(0.8)).frame(width: 1.5).padding(.vertical, 4)
                }
            }
        } else {
            Text("Cancel anytime.").textStyle(style).foregroundStyle(.ink)
        }
        if let anchor = yearlyAnchor {
            Text(anchor)
                .textStyle(.todayBody.size(15, lineHeight: 21))
                .monospacedDigit()
                .foregroundStyle(.inkSecondary)
                .padding(.top, 14)
        }
    }

    private func timelineStep(_ when: String, _ what: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(when.uppercased())
                .font(OrbitaraFont.sans(12, .semibold)).tracking(1)
                .foregroundStyle(.gold)
            Text(what)
                .textStyle(.todayBody.size(15, lineHeight: 21))
                .monospacedDigit()
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// "Yearly works out to $0.25 a day, $170 less than paying weekly for a year." Same currency only.
    private var yearlyAnchor: String? {
        guard let annual = store.packages.first(where: { $0.packageType == .annual }),
              let weekly = store.packages.first(where: { $0.packageType == .weekly }),
              annual.storeProduct.currencyCode != nil, annual.storeProduct.currencyCode == weekly.storeProduct.currencyCode,
              annual.storeProduct.price > 0, weekly.storeProduct.price > 0 else { return nil }
        let saved = weekly.storeProduct.price * 52 - annual.storeProduct.price
        guard saved > 0, let money = Self.money(saved, annual), let day = Self.perDay(annual) else { return nil }
        return "Yearly works out to \(day) a day, \(money) less than paying weekly for a year."
    }

    /// An amount in the plan's own store currency.
    private static func money(_ amount: Decimal, _ package: Package) -> String? {
        guard amount > 0, let formatter = package.storeProduct.priceFormatter?.copy() as? NumberFormatter else { return nil }
        return formatter.string(from: amount as NSDecimalNumber)
    }

    /// The day TrialReminder posts: one day before the trial ends; nothing for a one-day trial.
    private static func trialReminderDay(_ package: Package) -> String? {
        guard let period = package.storeProduct.introductoryDiscount?.subscriptionPeriod else { return nil }
        let days = switch period.unit {
        case .day: period.value
        case .week: period.value * 7
        default: 0
        }
        guard days >= 2, let day = Calendar.current.date(byAdding: .day, value: days - 1, to: .now) else { return nil }
        return day.formatted(.dateTime.month(.abbreviated).day())
    }

    /// "3 days free": the yearly plan's free trial, named only when Apple says this account can start it.
    static func trialLabel(_ package: Package, eligible: Bool) -> String? {
        guard eligible, package.packageType == .annual,
              let offer = package.storeProduct.introductoryDiscount, offer.paymentMode == .freeTrial else { return nil }
        let value = offer.subscriptionPeriod.value
        let word = switch offer.subscriptionPeriod.unit {
        case .day: "day"
        case .week: "week"
        case .month: "month"
        case .year: "year"
        @unknown default: "day"
        }
        return "\(value) \(word)\(value == 1 ? "" : "s") free"
    }

    /// The first day the trial can charge, as "Nov 20".
    private static func trialEnd(_ package: Package) -> String? {
        guard let period = package.storeProduct.introductoryDiscount?.subscriptionPeriod else { return nil }
        let component: Calendar.Component = switch period.unit {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        @unknown default: .day
        }
        guard let end = Calendar.current.date(byAdding: component, value: period.value, to: .now) else { return nil }
        return end.formatted(.dateTime.month(.abbreviated).day())
    }

    private static func period(_ package: Package) -> String {
        switch package.packageType {
        case .weekly: "week"
        case .monthly: "month"
        default: "year"
        }
    }

    private static func perDay(_ package: Package) -> String? { perDay(package.storeProduct.price, package) }

    /// [price] spread over the plan's days, in its store currency.
    private static func perDay(_ price: Decimal, _ package: Package) -> String? {
        let days: Decimal = switch package.packageType {
        case .weekly: 7
        case .monthly: 30
        case .annual: 365
        default: 0
        }
        let product = package.storeProduct
        guard days > 0, !price.isNaN, price > 0,
              let currency = product.currencyCode,
              let formatter = product.priceFormatter?.copy() as? NumberFormatter,
              formatter.currencyCode == currency,
              let label = formatter.string(from: (price / days) as NSDecimalNumber),
              let displayed = formatter.number(from: label), displayed.decimalValue > 0 else { return nil }
        return label
    }

    /// The yearly plan's saving against twelve months of the monthly plan, rounded down as Android does.
    private func saving(for package: Package) -> Int? {
        let annual = package.storeProduct
        guard package.packageType == .annual, let currency = annual.currencyCode,
              let monthly = store.packages.first(where: { $0.packageType == .monthly })?.storeProduct,
              monthly.currencyCode == currency, annual.price > 0, monthly.price > 0,
              !annual.price.isNaN, !monthly.price.isNaN else { return nil }
        let percent = NSDecimalNumber(decimal: (1 - annual.price / (monthly.price * 12)) * 100).intValue
        return (1...99).contains(percent) ? percent : nil
    }

    private var selectedPackage: Package? { store.packages.first { $0.identifier == selected } }

    private func buy() {
        guard canBuy, let package = selectedPackage else { return }
        let coupon = offerDiscount(for: package) != nil ? applied?.coupon : nil
        // Judged again at the tap: a coupon that ended a moment ago stops the purchase and says so,
        // rather than charging a price the page did not show.
        if let coupon, !Coupons.eligibility(coupon, createdAt: coupons.createdAt, hadPro: coupons.hadPro).ok {
            appliedCode = nil
            couponClock = .now
            message = Coupons.endedNote(coupon.code)
            messageIsNote = true
            return
        }
        let trialTerms = coupon == nil ? TrialTerms.make(package, eligible: store.annualTrialEligible) : nil
        working = true
        message = nil
        messageIsNote = false
        let expected = session
        Task {
            let outcome = await store.purchase(package, expected: expected, fromAsk: fromAsk || reason == .deepReading, coupon: coupon)
            working = false
            guard ProfileStore.shared.isCurrent(expected), AuthService.shared.isSignedIn else { return }
            switch outcome {
            case .success:
                succeeded = true
                showsWelcome = true
                message = "Orbitara Pro is active on your account."
                await CouponNotice.cancelPending()
                // The reminder the free days promised: the day before the yearly charge.
                if let trialTerms { await TrialReminder.schedule(startedAt: .now, terms: trialTerms) }
            case .pending:
                break
            case .cancelled:
                break
            case .failure(let text):
                message = text
            }
        }
    }

    private func checkActivation() {
        guard activationPending, !working, !store.checkoutInProgress else { return }
        working = true
        message = nil
        let expected = session
        Task {
            let enabled = await store.checkProActivation(expected: expected)
            working = false
            guard ProfileStore.shared.isCurrent(expected) else { return }
            if enabled {
                succeeded = true
                showsWelcome = true
            } else {
                message = "Pro is still syncing. You can check again in a moment."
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

struct ProActivationFooter: View {
    let working: Bool
    let message: String?
    let onCheck: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Hairline()
            Text(message ?? PurchaseService.proActivationMessage)
                .textStyle(.todayBody)
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.updatesFrequently)
            ContinueButton(title: working ? "Checking Pro access…" : "Check Pro access", enabled: !working, action: onCheck)
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
    }
}

extension PaywallView.Reason: Identifiable {
    var id: Self { self }
}

extension PaywallView.Reason {
    var telemetryTrigger: TelemetryTrigger {
        switch self {
        case .general, .week, .skyAhead, .moonRitual, .sound, .rising: .general
        case .onboarding: .chart
        case .deepReading: .deepReading
        case .intimacy: .intimacy
        case .tarot: .tarot
        case .questions, .longerQuestions: .askLimit
        case .palm: .palm
        case .numerology: .other
        case .chart: .chart
        }
    }
}
