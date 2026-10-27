import OrbitaraCore
import SwiftUI

/// Tarot (Android: ui/tarot/TarotScreen.kt and TarotReadingScreen.kt): one card each day, free,
/// with its meaning and one thing to do with it; and a three-card spread (Pro) read as past,
/// present and future, with the paragraph that reads the three together. Cards, meanings and the
/// spread's paragraph come from the shared core, so both phones say the same.
struct TarotView: View {
    let onAsk: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = TarotSessionModel.live()
    @State private var hostTab: MainTabView.Destination?
    @State private var showsPaywall = false
    @State private var flipped = false

    private var isPremium: Bool { AccountState.shared.isPremium }
    private var active: Bool { router.tab == hostTab && scenePhase == .active && model.isCurrent }
    private var daily: TarotCard? { model.hasDaily ? TarotDataKt.FULL_TAROT_DECK.first { $0.id == model.dailyID } : nil }
    private var spread: [TarotCard] { model.canReadSpread ? model.spreadIDs.compactMap { id in TarotDataKt.FULL_TAROT_DECK.first { $0.id == id } } : [] }

    var body: some View {
        List {
            if !model.isCurrent {
                ProgressView("Opening Tarot…")
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Daily · Free").textStyle(.todayCaption.size(11).weight(.medium).tracking(1.2)).foregroundStyle(.gold)
                        Text("Card of the day").textStyle(.ritual.size(26, lineHeight: 32)).foregroundStyle(.ink)
                        Text(daily == nil ? "One card each day, with its meaning and one thing to do with it." : "Today’s card is drawn and waiting for you.")
                            .textStyle(.todayBody.size(15)).foregroundStyle(.inkSecondary)
                    }
                    .padding(.vertical, 6)
                    if let card = daily {
                        cardDetail(card)
                    } else {
                        Button {
                            guard active else { return }
                            flipped = false
                            _ = model.drawDaily()
                        } label: {
                            Label("Draw from the full deck", systemImage: "rectangle.portrait.on.rectangle.portrait")
                        }
                        .textStyle(.todayBody.weight(.semibold))
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(isPremium ? "Three cards" : "Three cards · Pro").textStyle(.todayCaption.size(11).weight(.medium).tracking(1.2)).foregroundStyle(.gold)
                        Text("Past, present, future").textStyle(.ritual.size(26, lineHeight: 32)).foregroundStyle(.ink)
                        Text("Ask your question, draw three cards, and read them together.").textStyle(.todayBody.size(15)).foregroundStyle(.inkSecondary)
                    }
                    .padding(.vertical, 6)
                    TextField("What's on your mind?", text: $model.draft, prompt: Text("Love, work, or a choice you're facing"), axis: .vertical)
                        .lineLimit(1 ... 3)
                        .textStyle(.todayBody)
                    Button("Shuffle and draw") { drawSpread() }
                        .textStyle(.todayBody.weight(.semibold))
                        .disabled(model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Draw without a question") {
                        drawSpread(withoutQuestion: true)
                    }
                } footer: {
                    if spread.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Or begin with")
                            ForEach(TarotSynthesis.shared.SUGGESTIONS, id: \.self) { suggestion in
                                Button(suggestion) { model.draft = suggestion }
                                    .foregroundStyle(.gold)
                            }
                        }
                    }
                }

                if spread.count == 3 {
                    Section("Your spread") {
                        ForEach(Array(zip(["Past", "Present", "Future"], spread)), id: \.1.id) { position, card in
                            HStack(alignment: .top, spacing: 14) {
                                TarotCardFace(card: card)
                                    .frame(width: 66, height: 110)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(position.uppercased()).textStyle(.todayCaption.size(10).weight(.semibold).tracking(1.4)).foregroundStyle(.inkMuted)
                                    Text(card.name).textStyle(.ritual.size(20, lineHeight: 25)).foregroundStyle(.ink)
                                    Text(TarotReadingsDatabase.shared.getSpreadReading(cardId: card.id, position: position.lowercased()))
                                        .textStyle(.todayBody.size(15, lineHeight: 22))
                                        .foregroundStyle(.ink)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    Section("The three together") {
                        if let question = model.spreadQuestion { Text(question).textStyle(.ritual.size(19, lineHeight: 25)).foregroundStyle(.inkSecondary) }
                        Text(TarotSynthesis.shared.synthesize(question: model.spreadQuestion, cards: spread, moonSign: nil))
                            .textStyle(.todayReading)
                            .foregroundStyle(.ink)
                        Button("Read it against my chart") {
                            guard active, model.canReadSpread else { return }
                            onAsk(TarotSynthesis.shared.askPrompt(question: model.spreadQuestion, cards: spread))
                        }
                        .textStyle(.todayBody.weight(.semibold))
                    }
                }

                Section {
                } footer: {
                    Text("Cards are drawn at random from a full 78-card deck. Each reading is based on the card’s traditional meaning.")
                }
                if let message = model.message { Text(message).textStyle(.todayCaption).foregroundStyle(.inkSecondary).accessibilityAddTraits(.updatesFrequently) }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .listRowBackground(Color.card)
        .tint(.gold)
        .navigationTitle("Tarot")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showsPaywall) { PaywallView(reason: .tarot) }
        .sensoryFeedback(.impact(weight: .medium), trigger: spread.map(\.id))
        .onDisappear { showsPaywall = false }
        .onAppear { hostTab = router.tab; model.refresh(); flipped = model.hasDaily; Telemetry.shared.screen(.tarot); Telemetry.shared.record(.feature(.tarot)) }
        .task(id: AuthService.shared.accountKey) {
            showsPaywall = false; model.refresh(); flipped = model.hasDaily
            let uid = AuthService.shared.accountKey
            await AccountState.shared.refresh()
            guard !Task.isCancelled, uid == AuthService.shared.accountKey else { return }
            model.enforceAccess()
        }
        .onChange(of: isPremium) { model.enforceAccess() }
        .onChange(of: model.draft) { if model.draft.count > 1000 { model.draft = String(model.draft.prefix(1000)) } }
        .onChange(of: router.tab) { if router.tab != hostTab { showsPaywall = false } }
        .onChange(of: scenePhase) { if scenePhase == .active { model.refresh(); flipped = model.hasDaily } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in model.refresh(); flipped = model.hasDaily }
        .disabled(!active)
        .modifier(RemoteFeatureGate(key: "tarot", title: "Tarot"))
    }

    private func cardDetail(_ card: TarotCard) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                TarotCardFace(card: card)
                    .frame(width: 96, height: 160)
                    .rotation3DEffect(.degrees(flipped ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                    .onAppear { withAnimation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.8).delay(0.1)) { flipped = true } }
                VStack(alignment: .leading, spacing: 6) {
                    Text(card.name).textStyle(.ritual.size(24, lineHeight: 29)).foregroundStyle(.ink)
                    Text(card.shortMeaning).textStyle(.todayBody.size(15)).foregroundStyle(.inkSecondary)
                }
            }
            Text(TarotReadingsDatabase.shared.getReading(cardId: card.id))
                .textStyle(.todayBody)
                .foregroundStyle(.ink)
            if !card.howToUseToday.isEmpty {
                Text("TODAY").textStyle(.todayCaption.size(10).weight(.semibold).tracking(1.4)).foregroundStyle(.inkMuted)
                Text(card.howToUseToday).textStyle(.todayBody).foregroundStyle(.ink)
            }
            if !card.questionToSitWith.isEmpty {
                Text(card.questionToSitWith).textStyle(.ritual.size(19, lineHeight: 25)).foregroundStyle(.ink)
            }
            HStack {
                Button("Ask about it") {
                    guard active, model.hasDaily, model.dailyID == card.id else { return }
                    onAsk("I drew \(card.name) as my card for today. \(card.shortMeaning). What does it bring up for me right now, based on my chart?")
                }
                Spacer()
                ShareCardButton(input: ShareCardInput(kind: .tarot, name: ProfileStore.shared.profile?.name ?? "", cardId: card.id), title: "Share")
            }
            .textStyle(.todayBody.weight(.semibold))
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 6)
    }

    private func drawSpread(withoutQuestion: Bool = false) {
        guard active else { return }
        let outcome = model.drawSpread(withoutQuestion: withoutQuestion)
        if outcome == .requiresPro {
            showsPaywall = true
        }
    }
}

/// A card face drawn in the app's own hand: a gold frame, the card's number, an emblem for its
/// suit, and its name.
struct TarotCardFace: View {
    let card: TarotCard

    @Environment(\.colorScheme) private var colorScheme

    private var numeral: String {
        let n = Int(card.number)
        if card.type == .major {
            let numerals = ["0", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX", "XXI"]
            return n < numerals.count ? numerals[n] : "\(n)"
        }
        return n == 1 ? "A" : n > 10 ? ["P", "Kn", "Q", "K"][n - 11] : "\(n)"
    }

    private var emblem: String {
        switch card.suit {
        case .wands: "flame"
        case .cups: "drop"
        case .swords: "bolt"
        case .pentacles: "circle.hexagongrid"
        default: "sparkle"
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let shape = RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
            ZStack {
                shape.fill(colorScheme == .dark ? Color(red: 0.08, green: 0.08, blue: 0.12) : Color(red: 0.98, green: 0.96, blue: 0.91))
                shape.strokeBorder(Color.gold, lineWidth: 1.2)
                shape.inset(by: w * 0.06).strokeBorder(Color.gold.opacity(0.45), lineWidth: 0.6)
                VStack(spacing: w * 0.06) {
                    Text(numeral)
                        .font(.system(size: w * 0.14, weight: .medium, design: .serif))
                        .foregroundStyle(Color.gold)
                    Spacer(minLength: 0)
                    Image(systemName: emblem)
                        .font(.system(size: w * 0.3, weight: .ultraLight))
                        .foregroundStyle(Color.gold)
                    Spacer(minLength: 0)
                    Text(card.name)
                        .font(.system(size: w * 0.105, design: .serif))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(Color.ink)
                }
                .padding(w * 0.12)
            }
        }
        .aspectRatio(0.6, contentMode: .fit)
        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
        .accessibilityElement()
        .accessibilityLabel(card.name)
    }
}

/// Numerology (Android: SoulMetricsScreen's personal year and day, NumerologyEngine): the
/// reader's year and today in numbers, with what each is traditionally good for.
struct NumerologyPage: View {
    let profile: UserProfile
    let onAsk: (String) -> Void

    var body: some View {
        let today = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        let engine = NumerologyEngine.shared
        let year = engine.personalYear(day: Int32(profile.birthDay), month: Int32(profile.birthMonth), calendarYear: Int32(today.year ?? 2026))
        let day = engine.personalDay(birthDay: Int32(profile.birthDay), birthMonth: Int32(profile.birthMonth),
                                     year: Int32(today.year ?? 2026), month: Int32(today.month ?? 1), day: Int32(today.day ?? 1))
        List {
            if let year {
                Section("Your personal year") {
                    number(Int(year.int32Value), engine.personalYearMeaning(number: year.int32Value) ?? "")
                }
            }
            if let day {
                Section("Today") {
                    number(Int(day.int32Value), engine.personalDayMeaning(number: day.int32Value) ?? "")
                }
            }
            if let year {
                Section {
                    Button("Ask about my year") {
                        onAsk("I'm in a personal year \(year.int32Value) in numerology. What does that mean for my year, read with my birth chart?")
                    }
                    .textStyle(.todayBody.weight(.semibold))
                } footer: {
                    Text("Traditional numerology from your birthday and today's date. No astronomy is involved.")
                }
            }
            if year == nil {
                ContentUnavailableView("Add your birthday to see your numbers", systemImage: "number")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .tint(.gold)
        .navigationTitle("Numerology")
        .navigationBarTitleDisplayMode(.large)
    }

    private func number(_ n: Int, _ meaning: String) -> some View {
        HStack(alignment: .top, spacing: 18) {
            Text("\(n)")
                .font(.system(size: 54, weight: .light, design: .serif))
                .foregroundStyle(.gold)
                .frame(width: 56)
            Text(meaning)
                .textStyle(.todayBody)
                .foregroundStyle(.ink)
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.card)
    }
}
