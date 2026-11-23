import OrbitaraCore
import SwiftUI

/// Tarot (Android: ui/tarot/TarotScreen.kt): a quiet landing under the dragon, two spreads as
/// rows between hairlines. Card of the day is free; three cards, read as past, present and future
/// with a paragraph that reads them together, are Pro. Cards, meanings and the paragraph come from
/// the shared core, so both phones say the same.
struct TarotView: View {
    let onAsk: (String) -> Void

    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = TarotSessionModel.live()
    @State private var hostTab: MainTabView.Destination?
    @State private var showsPaywall = false
    @State private var reading: TarotSpread?

    private var isPremium: Bool { AccountPresentation.shared.isPremium }
    private var active: Bool { router.tab == hostTab && scenePhase == .active && model.isCurrent }

    var body: some View {
        ZStack(alignment: .top) {
            Color.canvas.ignoresSafeArea()
            EngravedSky(plate: .draco, placement: .headerEnd, intensity: 0.6)
                .ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow("Tarot")
                        .padding(.top, 36)
                    Text("Draw from the full deck")
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 34, lineHeight: 40, tracking: -0.2))
                        .foregroundStyle(.ink)
                        .padding(.top, 10)
                    Text("All 78 cards, shuffled fresh for every draw. Each card comes with its traditional meaning.")
                        .textStyle(.todayBody)
                        .foregroundStyle(.inkSecondary)
                        .padding(.top, 10)
                    Hairline().padding(.top, 36)
                    TarotSpreadRow(eyebrow: "Daily · Free", title: "Card of the day",
                                   detail: model.hasDaily ? "Today’s card is drawn and waiting for you." : "One card each day, with its meaning and one thing to do with it.",
                                   cards: 1) { open(.daily) }
                    Hairline()
                    TarotSpreadRow(eyebrow: isPremium ? "Three cards" : "Three cards · Pro", title: "Past, present, future",
                                   detail: "Ask your question, draw three cards, and read them together.",
                                   cards: 3) { open(.three) }
                    Hairline()
                    if let message = model.message {
                        Text(message).textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 16)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 48)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Tarot")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $reading) { spread in
            TarotReadingView(spread: spread, model: model, active: active, onAsk: onAsk)
        }
        .sheet(isPresented: $showsPaywall) { PaywallView(reason: .tarot) }
        .onDisappear { showsPaywall = false }
        .onAppear {
            hostTab = router.tab
            model.refresh()
            Telemetry.shared.screen(.tarot)
            Telemetry.shared.record(.feature(.tarot))
            #if DEBUG
            if let spread = DebugLaunch.tarot.flatMap(TarotSpread.init(rawValue:)) {
                Task { try? await Task.sleep(for: .seconds(1)); reading = spread }
            }
            #endif
        }
        .task(id: AuthService.shared.accountKey) {
            showsPaywall = false; reading = nil; model.refresh()
            let uid = AuthService.shared.accountKey
            await AccountPresentation.shared.refresh()
            guard !Task.isCancelled, uid == AuthService.shared.accountKey else { return }
            model.enforceAccess()
        }
        .onChange(of: isPremium) { model.enforceAccess() }
        .onChange(of: router.tab) { if router.tab != hostTab { showsPaywall = false } }
        .onChange(of: scenePhase) { if scenePhase == .active { model.refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in model.refresh() }
        .modifier(RemoteFeatureGate(key: "tarot", title: "Tarot"))
    }

    private func open(_ spread: TarotSpread) {
        guard model.isCurrent else { model.refresh(); return }
        if spread == .three, !isPremium {
            showsPaywall = true
        } else {
            reading = spread
        }
    }
}

enum TarotSpread: String, Hashable, Identifiable {
    case daily, three
    var id: String { rawValue }
}

/// One spread on the landing page: a quiet row between hairlines, not a boxed card.
private struct TarotSpreadRow: View {
    let eyebrow: String
    let title: String
    let detail: String
    let cards: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                ZStack(alignment: .leading) {
                    if cards <= 1 {
                        MiniTarotCard().frame(width: 38, height: 57)
                    } else {
                        HStack(spacing: -14) {
                            ForEach(0 ..< cards, id: \.self) { _ in MiniTarotCard().frame(width: 28, height: 42) }
                        }
                    }
                }
                .frame(width: 64, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow(eyebrow)
                    Text(title)
                        .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 24, lineHeight: 29, tracking: 0))
                        .foregroundStyle(.ink)
                        .padding(.top, 6)
                    Text(detail)
                        .textStyle(.todayCaption)
                        .foregroundStyle(.inkSecondary)
                        .multilineTextAlignment(.leading)
                        .padding(.top, 4)
                }
                Spacer(minLength: 12)
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.inkMuted)
            }
            .padding(.vertical, 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.orbitaraPress)
    }
}

/// A static card back in theme colours (Android: MiniTarotCardGraphic).
private struct MiniTarotCard: View {
    var body: some View {
        Canvas { ctx, size in
            let inset: CGFloat = 3
            ctx.stroke(Path(roundedRect: CGRect(x: inset, y: inset, width: size.width - inset * 2, height: size.height - inset * 2), cornerRadius: 2),
                       with: .color(Color.gold.opacity(0.30)), lineWidth: 0.6)
            let r = min(size.width, size.height) * 0.22
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Color.gold.opacity(0.60)), lineWidth: 0.8)
            let r2 = r * 0.45
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r2, y: c.y - r2, width: r2 * 2, height: r2 * 2)), with: .color(Color.gold.opacity(0.35)), lineWidth: 0.6)
        }
        .background(Color.cardElevated, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.gold.opacity(0.55), lineWidth: 0.8))
        .accessibilityHidden(true)
    }
}

/// A reading (Android: ui/tarot/TarotReadingScreen.kt). The daily card is drawn face down and
/// turned with a tap; three cards begin with the reader's question, then turn one by one, and the
/// reading follows in labelled sections with the paragraph that reads them together.
struct TarotReadingView: View {
    let spread: TarotSpread
    let model: TarotSessionModel
    let active: Bool
    let onAsk: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    @State private var asked: Bool
    @State private var flipped: [Bool] = []
    @State private var revealHaptic = 0

    init(spread: TarotSpread, model: TarotSessionModel, active: Bool, onAsk: @escaping (String) -> Void) {
        self.spread = spread
        self.model = model
        self.active = active
        self.onAsk = onAsk
        _asked = State(initialValue: spread == .daily)
    }

    private var cards: [TarotCard] {
        let ids = spread == .daily ? (model.hasDaily ? model.dailyID.map { [$0] } ?? [] : []) : (model.canReadSpread ? model.spreadIDs : [])
        return ids.compactMap { id in TarotDataKt.FULL_TAROT_DECK.first { $0.id == id } }
    }
    private var allFlipped: Bool { !flipped.isEmpty && flipped.allSatisfy { $0 } && flipped.count == cards.count }

    var body: some View {
        ZStack(alignment: .top) {
            Color.canvas.ignoresSafeArea()
            EngravedSky(plate: .draco, placement: .low, intensity: 0.5)
                .ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    if !asked {
                        questionStep
                    } else {
                        if spread == .three, let question = model.spreadQuestion {
                            Text("“\(question)”")
                                .textStyle(.ritual.size(20, lineHeight: 26))
                                .foregroundStyle(.inkSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                                .padding(.top, 32)
                        }
                        if cards.isEmpty {
                            unavailableReading.padding(.top, 32)
                        } else {
                            cardRow.padding(.top, 32)
                        }
                        if allFlipped { readingBody.padding(.top, 40) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 80)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle(spread == .daily ? "Card of the day" : "Three cards")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: revealHaptic)
        .onAppear {
            #if DEBUG
            // Store captures: turn the cards on their own (`-orbitaraTarot daily` or `three`).
            if DebugLaunch.tarot != nil {
                Task {
                    if spread == .three {
                        model.draft = "Should I stay, or move on?"
                        try? await Task.sleep(for: .seconds(1))
                        if model.drawSpread() == .drawn { flipped = [false, false, false]; asked = true }
                    }
                    for i in 0 ..< (spread == .daily ? 1 : 3) {
                        try? await Task.sleep(for: .seconds(1.2))
                        if i < flipped.count { withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.7)) { flipped[i] = true } }
                    }
                }
            }
            #endif
            guard spread == .daily else { return }
            // Today's card, not a new one: re-entering shows the same card already turned.
            let already = model.hasDaily
            if !already { _ = model.drawDaily() }
            flipped = [already]
            #if DEBUG
            if DebugLaunch.tarot != nil { flipped = [false] }
            #endif
        }
        .onChange(of: allFlipped) { _, done in if done { revealHaptic += 1 } }
    }

    private var questionStep: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 0) {
            Eyebrow("Three cards").padding(.top, 32)
            Text("What's on your mind?")
                .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 34, lineHeight: 40, tracking: -0.2))
                .foregroundStyle(.ink)
                .padding(.top, 10)
                .accessibilityAddTraits(.isHeader)
            TextField("", text: $model.draft, prompt: Text("Love, work, or a choice you're facing").foregroundStyle(Color.inkMuted), axis: .vertical)
                .textStyle(.ritual.size(22, lineHeight: 29))
                .foregroundStyle(.ink)
                .tint(.gold)
                .lineLimit(1 ... 4)
                .accessibilityLabel("Your Tarot question")
                .padding(.top, 22)
                .padding(.bottom, 10)
                .onChange(of: model.draft) { if model.draft.count > 200 { model.draft = String(model.draft.prefix(200)) } }
            Hairline()
            Eyebrow("Or begin with", color: .inkMuted).padding(.top, 28)
            Hairline().padding(.top, 10)
            ForEach(TarotSynthesis.shared.SUGGESTIONS, id: \.self) { idea in
                Button { model.draft = idea } label: {
                    Text(idea)
                        .textStyle(.todayBody)
                        .foregroundStyle(.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.orbitaraPress)
                Hairline()
            }
            PrimaryPill(model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Draw without a question" : "Shuffle and draw") {
                guard active else { return }
                let blank = model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if model.drawSpread(withoutQuestion: blank) == .drawn {
                    flipped = [false, false, false]
                    withAnimation(OrbitaraMotion.animation(.standard, reduced: reduceMotion)) { asked = true }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 32)
        }
        .padding(.horizontal, 8)
    }

    private var cardRow: some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 28)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                TarotFlipCard(card: card,
                              position: spread == .daily ? nil : ["PAST", "PRESENT", "FUTURE"][min(index, 2)],
                              flipped: index < flipped.count && flipped[index], showsCaption: stacked) {
                    guard active, index < flipped.count, !flipped[index] else { return }
                    withAnimation(reduceMotion ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.7)) { flipped[index] = true }
                }
                .frame(maxWidth: stacked ? 460 : spread == .daily ? 220 : .infinity)
                .disabled(!active)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var unavailableReading: some View {
        ContentUnavailableView {
            Label("Your reading isn’t available", systemImage: "rectangle.portrait")
        } description: {
            Text(model.message ?? "Return to Tarot and open this reading again.")
        } actions: {
            if spread == .daily, model.isCurrent {
                Button("Try drawing today’s card again") {
                    guard active else { return }
                    if model.drawDaily() == .drawn { flipped = [false] }
                }
                .frame(minHeight: 44)
                .disabled(!active)
            }
            Button("Back to Tarot") { dismiss() }.frame(minHeight: 44)
        }
    }

    @ViewBuilder private var readingBody: some View {
        if spread == .daily, let card = cards.first {
            VStack(spacing: 0) {
                Text(card.name)
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 34, lineHeight: 40, tracking: -0.2))
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text(card.shortMeaning)
                    .textStyle(.ritual)
                    .foregroundStyle(.inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
                    .padding(.horizontal, 8)
                Hairline().padding(.top, 28).padding(.horizontal, 16)
                TarotSections(sections: [TarotSection(body: TarotReadingsDatabase.shared.getReading(cardId: card.id))]
                    + (card.howToUseToday.isEmpty ? [] : [TarotSection(label: "Today", body: card.howToUseToday)]))
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                if !card.questionToSitWith.isEmpty {
                    Text(card.questionToSitWith)
                        .textStyle(.ritual.size(20, lineHeight: 27))
                        .foregroundStyle(.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.top, 24)
                }
                let actions = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))
                actions {
                    Button("Ask about it") {
                        guard active, model.hasDaily, model.dailyID == card.id else { return }
                        onAsk("I drew \(card.name) as my card for today. \(card.shortMeaning). What does it bring up for me right now, based on my chart?")
                    }
                    .frame(minHeight: 44)
                    ShareCardButton(input: ShareCardInput(kind: .tarot, name: ProfileStore.shared.profile?.name ?? "", cardId: card.id), title: "Share")
                        .frame(minHeight: 44)
                }
                .textStyle(.todayBody.weight(.semibold))
                .foregroundStyle(.gold)
                .padding(.horizontal, 16)
                .padding(.top, 28)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                TarotSections(sections: zip(["Past", "Present", "Future"], cards).map { position, card in
                    TarotSection(label: position, title: card.name, body: TarotReadingsDatabase.shared.getSpreadReading(cardId: card.id, position: position.lowercased()))
                })
                Hairline().padding(.top, 32)
                Eyebrow("The three together").padding(.top, 22)
                Text(TarotSynthesis.shared.synthesize(question: model.spreadQuestion, cards: cards, moonSign: model.spreadMoonSign))
                    .textStyle(.todayReading.size(17, lineHeight: 27))
                    .foregroundStyle(.ink)
                    .padding(.top, 10)
                PrimaryPill("Read it against my chart") {
                    guard active, model.canReadSpread else { return }
                    onAsk(TarotSynthesis.shared.askPrompt(question: model.spreadQuestion, cards: cards))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct TarotSection {
    var label: String?
    var title: String?
    let body: String
}

/// A reading in labelled sections, revealed one after another (Android: TarotReadingSections).
private struct TarotSections: View {
    let sections: [TarotSection]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                VStack(alignment: .leading, spacing: 0) {
                    if let label = section.label {
                        HStack(spacing: 10) {
                            Text(label.uppercased())
                                .font(OrbitaraFont.sans(11, .semibold)).tracking(1.4)
                                .foregroundStyle(.gold)
                                .accessibilityAddTraits(.isHeader)
                            Rectangle().fill(.hairline).frame(height: 0.8)
                        }
                        .padding(.bottom, 10)
                    }
                    if let title = section.title {
                        Text(title)
                            .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 24, lineHeight: 29, tracking: 0))
                            .foregroundStyle(.ink)
                            .padding(.bottom, 8)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Text(section.body)
                        .textStyle(.todayBody)
                        .foregroundStyle(section.label == nil ? Color.ink : Color.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(reduceMotion || revealed ? 1 : 0)
                .offset(y: reduceMotion || revealed ? 0 : OrbitaraMotion.revealRise)
                .accessibilityHidden(!reduceMotion && !revealed)
                .animation(OrbitaraMotion.reveal(index: index, reduced: reduceMotion), value: revealed)
            }
        }
        .task { revealed = true }
    }
}

/// A card that turns over (Android: PremiumTarotCard): an engraved back, and a serif front with
/// its numeral, a gold sigil, its name and its short meaning.
private struct TarotFlipCard: View {
    let card: TarotCard
    let position: String?
    let flipped: Bool
    let showsCaption: Bool
    let onTap: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var cardLabel: String { position.map { $0.capitalized + " card" } ?? "Card of the day" }

    var body: some View {
        VStack(spacing: 8) {
            if let position {
                Text(position).textStyle(.eyebrow).foregroundStyle(.gold).accessibilityHidden(true)
            }
            Button(action: onTap) {
                ZStack {
                    TarotCardBack().opacity(flipped ? 0 : 1)
                    TarotCardFront(card: card, compact: position != nil && !showsCaption)
                        .dynamicTypeSize(showsCaption ? .large : typeSize)
                        .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                        .opacity(flipped ? 1 : 0)
                }
                .aspectRatio(0.58, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.gold.opacity(flipped ? 0.7 : 0.45), lineWidth: 1))
                .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
            }
            .frame(maxWidth: showsCaption ? 280 : .infinity)
            .buttonStyle(.orbitaraPress)
            .disabled(flipped)
            .accessibilityRepresentation {
                if flipped {
                    Text(cardLabel + ". " + card.name + ". " + card.shortMeaning)
                } else {
                    Button("Turn over " + cardLabel.lowercased(), action: onTap)
                }
            }
            if flipped && showsCaption {
                VStack(spacing: 6) {
                    Text(card.name).textStyle(.ritual.size(24, lineHeight: 30)).foregroundStyle(.ink)
                    Text(card.shortMeaning).textStyle(.todayBody).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct TarotCardBack: View {
    var body: some View {
        Canvas { ctx, size in
            let frame = CGRect(origin: .zero, size: size).insetBy(dx: 10, dy: 10)
            ctx.stroke(Path(roundedRect: frame, cornerRadius: 6), with: .color(Color.gold.opacity(0.40)), lineWidth: 0.8)
            ctx.stroke(Path(roundedRect: frame.insetBy(dx: 5, dy: 5), cornerRadius: 4), with: .color(Color.gold.opacity(0.20)), lineWidth: 0.5)
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let m = min(size.width, size.height) - 12
            for (r, a) in [(m * 0.32, 0.30), (m * 0.20, 0.45)] {
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Color.gold.opacity(a)), lineWidth: 0.7)
            }
            let d = m * 0.06
            var diamond = Path()
            diamond.move(to: CGPoint(x: c.x, y: c.y - d))
            diamond.addLine(to: CGPoint(x: c.x + d, y: c.y))
            diamond.addLine(to: CGPoint(x: c.x, y: c.y + d))
            diamond.addLine(to: CGPoint(x: c.x - d, y: c.y))
            diamond.closeSubpath()
            ctx.stroke(diamond, with: .color(Color.gold.opacity(0.55)), lineWidth: 0.8)
        }
        .background(Color.cardElevated)
    }
}

private struct TarotCardFront: View {
    let card: TarotCard
    let compact: Bool

    private var numeral: String {
        let n = Int(card.number)
        guard card.type == .major else { return "\(n)" }
        let numerals = ["0", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX", "XXI"]
        return n < numerals.count ? numerals[n] : "\(n)"
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(numeral)
                .font(OrbitaraFont.sans(compact ? 8.5 : 12, .light)).tracking(compact ? 1 : 2)
                .foregroundStyle(.gold)
            Rectangle().fill(Color.gold.opacity(0.5)).frame(width: compact ? 16 : 24, height: 0.5).padding(.top, compact ? 2 : 4)
            Spacer(minLength: 0)
            TarotSigil(card: card).frame(width: compact ? 36 : 64, height: compact ? 36 : 64)
            Spacer(minLength: 0)
            Text(card.name.uppercased())
                .font(compact ? OrbitaraFont.custom(.serif, .bold, size: 9) : OrbitaraFont.serif(18))
                .tracking(compact ? 0.4 : 0.8)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(card.shortMeaning)
                .font(OrbitaraFont.custom(.sans, size: compact ? 7.5 : 12))
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(compact ? 1 : 2)
                .padding(.top, compact ? 2 : 4)
        }
        .padding(compact ? 6 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.cardElevated)
    }
}

/// Line artwork for a card face (Android: TarotCardArtwork.kt): a gold mark for the best-known
/// Major Arcana, one per Minor suit, and a ring crossed by a tilted orbit for the rest.
struct TarotSigil: View {
    let card: TarotCard

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let maxR = min(size.width, size.height) / 2 - 2
            let gold = Color.gold, ivory = Color(red: 0.96, green: 0.94, blue: 0.9)
            let w: CGFloat = 1.1
            func ring(_ r: CGFloat, _ color: Color, at p: CGPoint? = nil, stroke: CGFloat? = w) {
                let o = p ?? c
                let path = Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: r * 2, height: r * 2))
                if let stroke { ctx.stroke(path, with: .color(color), lineWidth: stroke) } else { ctx.fill(path, with: .color(color)) }
            }
            func seg(_ a: CGPoint, _ b: CGPoint, _ width: CGFloat = w, _ color: Color = gold) {
                var p = Path(); p.move(to: a); p.addLine(to: b)
                ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            func pt(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint { CGPoint(x: c.x + dx, y: c.y + dy) }
            ring(maxR, gold.opacity(0.40), stroke: 0.85)
            if card.type == .major {
                switch card.name.lowercased() {
                case "the sun":
                    ring(maxR * 0.42, gold)
                    ring(maxR * 0.25, gold.opacity(0.35), stroke: nil)
                    for i in 0 ..< 16 {
                        let a = Double(i) * 22.5 * .pi / 180
                        let r2 = i % 2 == 0 ? maxR * 0.88 : maxR * 0.68
                        seg(pt(maxR * 0.48 * cos(a), maxR * 0.48 * sin(a)), pt(r2 * cos(a), r2 * sin(a)))
                    }
                case "the moon":
                    let r = maxR * 0.60
                    ring(r, ivory.opacity(0.20), stroke: nil)
                    var p = Path()
                    p.move(to: pt(0, -r))
                    p.addCurve(to: pt(0, r), control1: pt(r * 0.9, -r * 0.5), control2: pt(r * 0.9, r * 0.5))
                    p.addCurve(to: pt(0, -r), control1: pt(r * 0.3, r * 0.5), control2: pt(r * 0.3, -r * 0.5))
                    ctx.fill(p, with: .color(gold))
                case "the star":
                    var p = Path()
                    for i in 0 ..< 16 {
                        let r = i % 2 == 0 ? maxR * 0.80 : maxR * 0.28
                        let a = (Double(i) * 22.5 - 90) * .pi / 180
                        if i == 0 { p.move(to: pt(r * cos(a), r * sin(a))) } else { p.addLine(to: pt(r * cos(a), r * sin(a))) }
                    }
                    p.closeSubpath()
                    ctx.stroke(p, with: .color(gold), lineWidth: w)
                case "the magician":
                    let span = maxR * 0.65, h = maxR * 0.35
                    var p = Path()
                    p.move(to: c)
                    p.addCurve(to: pt(-span, 0), control1: pt(-span * 0.5, -h), control2: pt(-span, -h))
                    p.addCurve(to: c, control1: pt(-span, h), control2: pt(-span * 0.5, h))
                    p.addCurve(to: pt(span, 0), control1: pt(span * 0.5, -h), control2: pt(span, -h))
                    p.addCurve(to: c, control1: pt(span, h), control2: pt(span * 0.5, h))
                    ctx.stroke(p, with: .color(gold), lineWidth: 1.3)
                    seg(pt(0, -maxR * 0.75), pt(0, maxR * 0.75))
                    ring(2, ivory, at: pt(0, -maxR * 0.75), stroke: nil)
                case "wheel of fortune":
                    ring(maxR * 0.65, gold)
                    ring(maxR * 0.25, gold)
                    for i in 0 ..< 8 {
                        let a = Double(i) * 45 * .pi / 180
                        seg(pt(maxR * 0.25 * cos(a), maxR * 0.25 * sin(a)), pt(maxR * 0.65 * cos(a), maxR * 0.65 * sin(a)))
                    }
                case "the lovers":
                    let r = maxR * 0.42
                    ring(r, gold, at: pt(-r * 0.4, 0))
                    ring(r, gold, at: pt(r * 0.4, 0))
                    ring(2.5, ivory, stroke: nil)
                case "death":
                    ring(maxR * 0.35, ivory)
                    ring(maxR * 0.18, ivory.opacity(0.3), stroke: nil)
                    var p = Path()
                    p.move(to: pt(-maxR * 0.5, maxR * 0.6))
                    p.addCurve(to: pt(maxR * 0.7, -maxR * 0.7), control1: pt(0, -maxR * 0.6), control2: pt(maxR * 0.7, -maxR * 0.4))
                    ctx.stroke(p, with: .color(gold), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                case "the world":
                    ring(maxR * 0.70, gold, stroke: 1.2)
                    ring(maxR * 0.45, gold.opacity(0.55))
                default:
                    ring(maxR * 0.38, gold)
                    var g = ctx
                    g.translateBy(x: c.x, y: c.y)
                    g.rotate(by: .degrees(-24))
                    g.stroke(Path(ellipseIn: CGRect(x: -maxR * 0.75, y: -maxR * 0.25, width: maxR * 1.5, height: maxR * 0.5)), with: .color(gold.opacity(0.7)), lineWidth: w)
                }
            } else {
                switch card.suit {
                case .cups:
                    let cw = maxR * 0.55, ch = maxR * 0.50
                    var p = Path()
                    p.move(to: pt(-cw, -ch))
                    p.addCurve(to: pt(cw, -ch), control1: pt(-cw, ch * 0.5), control2: pt(cw, ch * 0.5))
                    p.closeSubpath()
                    ctx.fill(p, with: .color(gold.opacity(0.30)))
                    ctx.stroke(p, with: .color(gold), lineWidth: w)
                    seg(pt(0, maxR * 0.25), pt(0, maxR * 0.65))
                    seg(pt(-maxR * 0.35, maxR * 0.65), pt(maxR * 0.35, maxR * 0.65))
                case .swords:
                    seg(pt(0, -maxR * 0.80), pt(0, maxR * 0.70), 1.5)
                    seg(pt(-maxR * 0.40, maxR * 0.30), pt(maxR * 0.40, maxR * 0.30), 1.5)
                    ring(2.2, ivory, at: pt(0, maxR * 0.70), stroke: nil)
                case .pentacles:
                    ring(maxR * 0.65, gold)
                    var p = Path()
                    for i in 0 ..< 5 {
                        let a = (Double((i * 2) % 5) * 72 - 90) * .pi / 180
                        let q = pt(maxR * 0.65 * cos(a), maxR * 0.65 * sin(a))
                        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                    }
                    p.closeSubpath()
                    ctx.stroke(p, with: .color(gold), lineWidth: w)
                default:
                    seg(pt(0, -maxR * 0.75), pt(0, maxR * 0.75), 1.4)
                    var l1 = Path()
                    l1.move(to: pt(0, -maxR * 0.2))
                    l1.addCurve(to: pt(0, -maxR * 0.05), control1: pt(-maxR * 0.35, -maxR * 0.35), control2: pt(-maxR * 0.35, -maxR * 0.1))
                    var l2 = Path()
                    l2.move(to: pt(0, maxR * 0.1))
                    l2.addCurve(to: pt(0, maxR * 0.25), control1: pt(maxR * 0.35, -maxR * 0.05), control2: pt(maxR * 0.35, maxR * 0.2))
                    ctx.stroke(l1, with: .color(gold), lineWidth: w)
                    ctx.stroke(l2, with: .color(gold), lineWidth: w)
                    ring(2, ivory, at: pt(0, -maxR * 0.75), stroke: nil)
                }
            }
        }
        .accessibilityHidden(true)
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
