import RevenueCat
import SwiftUI

/// Orbitara Pro: the shared promise and inventory, adapted to native iOS scrolling and text sizes.
/// A serif promise over the reader's own constellation, everything Pro opens,
/// and a pinned footer with the three plans at their live App Store prices, the button, and the
/// renewal line with Terms, Privacy and Restore. No countdowns, reviews or invented figures.
struct PaywallView: View {
    /// Why the paywall opened, which picks its headline.
    enum Reason {
        case general, deepReading, intimacy, tarot, questions, palm

        var headline: String {
            switch self {
            case .general: "Your whole sky,\nfully open."
            case .deepReading: "There’s more\nto your question."
            case .intimacy: "Understand how\nyou connect."
            case .tarot: "One question.\nA wider perspective."
            case .questions: "There’s more\nto your question."
            case .palm: "Your palm,\na closer reading."
            }
        }

        var line: String {
            switch self {
            case .general: "Keep exploring love, work and what comes next with Orbitara Pro."
            case .deepReading: "Longer answers with more personal context."
            case .intimacy: "Explore your relationship questions with deeper, personal readings."
            case .tarot: "Open the three-card spread, with more ways to explore what’s on your mind."
            case .questions: "Keep exploring love, work and what comes next with Orbitara Pro."
            case .palm: "Open the life line and mounts chapters alongside your heart and head reading."
            }
        }
    }

    var reason: Reason = .general
    var onClose: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = PurchaseService.shared
    @State private var selected: String?
    @State private var working = false
    @State private var message: String?
    @State private var succeeded = false
    @State private var showsWelcome = false
    @State private var finishedWelcome = false

    /// Large text keeps prices and terms in the same scroll view instead of covering the page.
    private var scrollsCheckout: Bool { dynamicTypeSize >= .xxLarge }

    private func close() {
        // A paywall closed without buying is not the moment to ask for a rating.
        if !readyToContinue { EngagementStore.shared.noteSetback() }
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
                    Text("What Pro opens")
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 26, lineHeight: 31, tracking: 0))
                        .foregroundStyle(.ink)
                        .padding(.top, 30)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Self.inventory, id: \.self) { item in
                            HStack(spacing: 14) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.gold)
                                    .frame(width: 18)
                                Text(item)
                                    .textStyle(.todayBody.size(17, lineHeight: 22).weight(.semibold))
                                    .foregroundStyle(.ink)
                            }
                            .padding(.vertical, 10)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, 8)
                    Text("And so much more")
                        .textStyle(.ritual.size(19, lineHeight: 24))
                        .foregroundStyle(.gold)
                        .padding(.leading, 32)
                        .padding(.top, 8)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Less than your weekly takeout.").foregroundStyle(.ink)
                        Text("Better for you, too.").italic().foregroundStyle(.gold)
                    }
                    .textStyle(Self.valueStyle)
                    .padding(.top, 34)
                    Text("Downloadable birth chart, compatibility and 2027 reports are separate.")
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
            if store.packages.isEmpty { await store.loadPackages() }
            if selected == nil { selected = (store.packages.first { $0.packageType == .annual } ?? store.packages.first)?.identifier }
        }
        .interactiveDismissDisabled(working)
        .fullScreenCover(isPresented: $showsWelcome, onDismiss: {
            if finishedWelcome { close() }
        }) {
            ProConfirmationView { finishedWelcome = true; showsWelcome = false }
        }
        .onChange(of: AuthService.shared.accountKey) {
            showsWelcome = false; finishedWelcome = false; succeeded = false; message = nil
        }
        .modifier(PaywallTelemetryModifier(surface: .subscription, trigger: reason.telemetryTrigger, entitled: AccountPresentation.shared.isPremium, converted: succeeded))
        .sensoryFeedback(.success, trigger: succeeded)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private static let headlineStyle = OrbitaraTextStyle(face: .serif, weight: .regular, size: 42, lineHeight: 45, tracking: -0.7)
    private static let valueStyle = OrbitaraTextStyle(face: .serif, weight: .regular, size: 30, lineHeight: 35, tracking: -0.4)

    /// Everything Pro opens, as Android lists it. Each line is enforced by a gate in the app.
    private static let inventory = [
        "10 questions every day", "Deep Readings", "Intimacy questions", "Today’s full reading",
        "Your full birth chart", "Three-card tarot", "Full palm reading", "Numerology",
    ]

    private var firstName: String? {
        let first = ProfileStore.shared.profile?.name.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty || first.count > 20 ? nil : first
    }

    private var signPlate: SkyPlate {
        guard let p = ProfileStore.shared.profile, (1 ... 12).contains(p.birthMonth), (1 ... 31).contains(p.birthDay) else { return .orion }
        return SkyPlate.forSign(SunSign.name(month: p.birthMonth, day: p.birthDay)) ?? .orion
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
            Button("Not now") { close() }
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
        let lines: [String] = reason.headline.components(separatedBy: "\n")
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

    // MARK: - The pinned footer

    private var footer: some View {
        VStack(spacing: 0) {
            Hairline()
            VStack(spacing: 0) {
                if !succeeded {
                    planRow
                        .padding(.top, 6)
                        .padding(.bottom, 12)
                }
                if let message {
                    Text(message)
                        .textStyle(.todayCaption.size(12))
                        .foregroundStyle(succeeded ? Color.inkSecondary : Color.red)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 8)
                }
                Button {
                    if succeeded { close() } else { buy() }
                } label: {
                    HStack(spacing: 10) {
                        if working { ProgressView().tint(.inkSecondary) }
                        Text(buttonTitle)
                    }
                    .textStyle(.todayBody.size(16).weight(.semibold))
                    .foregroundStyle(canBuy || succeeded ? Color.primaryInk : Color.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(canBuy || succeeded ? Color.primaryFill : Color.primaryFill.opacity(0.2), in: Capsule())
                }
                .buttonStyle(.orbitaraPress)
                .disabled(working || !(canBuy || succeeded))
                disclosure
                    .padding(.top, 8)
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .background(Color.canvas.ignoresSafeArea(edges: .bottom))
    }

    private var canBuy: Bool { !working && selectedPackage != nil }

    private var buttonTitle: String {
        if working { return "Opening checkout…" }
        if succeeded { return "Back to Orbitara" }
        guard let package = selectedPackage else {
            return store.loadingPackages ? "Loading…" : "Prices unavailable"
        }
        return "Continue with \(package.planName.lowercased())"
    }

    /// The three plans side by side, yearly first, each with its live price and a daily figure.
    @ViewBuilder private var planRow: some View {
        let order: [PackageType] = [.annual, .monthly, .weekly]
        let packages = order.compactMap { type in store.packages.first { $0.packageType == type } }
        if packages.isEmpty {
            Button {
                Task { await store.loadPackages() }
            } label: {
                Text(store.loadingPackages ? "Loading prices…" : "Couldn’t load prices · Try again")
                    .textStyle(.todayCaption.size(12))
                    .foregroundStyle(.gold)
                    .frame(minHeight: 44)
            }
            .disabled(store.loadingPackages || !store.isConfigured)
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
                Text(saving(for: package).map { "SAVE \($0)%" } ?? " ")
                    .font(OrbitaraFont.sans(9.5, .bold)).tracking(0.8)
                    .foregroundStyle(.gold)
                    .lineLimit(scrollsCheckout ? nil : 1)
                Text(package.planName)
                    .textStyle(.todayCaption.size(13).weight(.semibold))
                    .foregroundStyle(.ink)
                    .lineLimit(scrollsCheckout ? nil : 1)
                    .padding(.top, 1)
                Text(package.storeProduct.localizedPriceString)
                    .font(OrbitaraFont.sans(16, .semibold).monospacedDigit())
                    .foregroundStyle(.ink)
                    .lineLimit(scrollsCheckout ? nil : 1)
                    .minimumScaleFactor(scrollsCheckout ? 1 : 0.7)
                    .padding(.top, 4)
                Text("per \(Self.period(package))")
                    .textStyle(.todayCaption.size(10.5))
                    .foregroundStyle(.inkSecondary)
                if let perDay = Self.perDay(package) {
                    Text("\(perDay) a day")
                        .font(OrbitaraFont.sans(10.5, .semibold))
                        .foregroundStyle(isSelected ? Color.gold : Color.inkSecondary)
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
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: isSelected)
        }
        .buttonStyle(.plain)
        .disabled(working)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The renewal terms Apple asks for, with Terms, Privacy and Restore beside them.
    private var disclosure: some View {
        VStack(spacing: 4) {
            Text(renewalLine)
                .textStyle(.todayCaption.size(11))
                .foregroundStyle(.inkMuted)
                .multilineTextAlignment(.center)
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

    private var renewalLine: String {
        if succeeded { return "Orbitara Pro is active on your account." }
        guard let package = selectedPackage else { return "Prices load from your App Store account." }
        let price = "\(package.storeProduct.localizedPriceString)/\(Self.period(package))"
        return "\(price). Renews automatically. Cancel anytime in Settings."
    }

    private static func period(_ package: Package) -> String {
        switch package.packageType {
        case .weekly: "week"
        case .monthly: "month"
        default: "year"
        }
    }

    private static func perDay(_ package: Package) -> String? {
        let days: Decimal = switch package.packageType {
        case .weekly: 7
        case .monthly: 30
        case .annual: 365
        default: 0
        }
        guard days > 0, let formatter = package.storeProduct.priceFormatter?.copy() as? NumberFormatter else { return nil }
        formatter.maximumFractionDigits = 2
        return formatter.string(from: (package.storeProduct.price / days) as NSDecimalNumber)
    }

    /// The yearly plan's saving against twelve months of the monthly plan, as Android shows it.
    private func saving(for package: Package) -> Int? {
        guard package.packageType == .annual,
              let monthly = store.packages.first(where: { $0.packageType == .monthly })?.storeProduct.price else { return nil }
        let yearOfMonths = monthly * 12
        guard yearOfMonths > 0 else { return nil }
        let percent = NSDecimalNumber(decimal: (1 - package.storeProduct.price / yearOfMonths) * 100).intValue
        return percent > 0 ? percent : nil
    }

    private var selectedPackage: Package? { store.packages.first { $0.identifier == selected } }

    private func buy() {
        guard let package = selectedPackage, !working else { return }
        working = true
        message = nil
        let owner = AuthService.shared.accountKey
        Task {
            let outcome = await store.purchase(package)
            working = false
            guard owner == AuthService.shared.accountKey, AuthService.shared.isSignedIn else { return }
            switch outcome {
            case .success:
                succeeded = true
                showsWelcome = true
                message = "Orbitara Pro is active on your account."
            case .cancelled:
                break
            case .failure(let text):
                message = text
            }
        }
    }

    private func restore() {
        guard !working else { return }
        working = true
        message = nil
        let owner = AuthService.shared.accountKey
        Task {
            let outcome = await store.restore()
            working = false
            guard owner == AuthService.shared.accountKey, AuthService.shared.isSignedIn else { return }
            switch outcome {
            case .success:
                succeeded = true
                showsWelcome = true
                message = "Orbitara Pro is active on your account."
            case .cancelled:
                break
            case .failure(let text):
                message = text
            }
        }
    }
}

extension PaywallView.Reason: Identifiable {
    var id: Self { self }
}

extension PaywallView.Reason {
    var telemetryTrigger: TelemetryTrigger {
        switch self { case .general: .general; case .deepReading: .deepReading; case .intimacy: .intimacy; case .tarot: .tarot; case .questions: .askLimit; case .palm: .palm }
    }
}
