import SwiftUI

enum ChartReaderRoute: Hashable, Identifiable {
    case intro(Int), story, planet(String), house(Int), reading(String, String?), report, studio(ChartStudioMode)
    var id: String { String(describing: self) }
}

/// Android's active natal page: introduction, wheel, placement/house readers and free story.
/// Positions stay visible; written readings follow the shared free/paid access policy.
struct BirthChartPage: View {
    let profile: UserProfile
    let onAsk: (String) -> Void
    private struct LoadKey: Equatable { let profile: UserProfile; let attempt: Int; let uid: String }

    @Environment(AppRouter.self) private var router
    @State private var model = ChartPageModel(account: { AuthService.shared.accountKey }, prepare: {
        await ChartSnapshotBridge.prepare(ChartBirthInput($0))
    })
    @State private var selection: ChartReaderRoute?
    @State private var vedicReading: ChartSnapshot?
    @State private var selectedPlanet: String?
    @State private var hostTab: MainTabView.Destination?
    @State private var pendingAsk: (uid: String, question: String)?
    @State private var introductionOwner: String?
    @State private var profileOwner = AuthService.shared.accountKey
    @State private var attempt = 0
    @State private var finishedIntroductionOwner: String?
    @State private var reviewOpportunity: ReviewOpportunity?
    @State private var system: ChartSystem = DebugLaunch.chartSystem == "vedic" ? .vedic : .western

    private var active: Bool { hostTab == router.tab && model.isCurrent && profileOwner == AuthService.shared.accountKey }

    var body: some View {
        List {
            if profileOwner != AuthService.shared.accountKey {
                ContentUnavailableView("Your account changed", systemImage: "person.crop.circle",
                    description: Text("Close this chart and open it again from your current profile."))
            } else if model.isLoading {
                Section { ProgressView("Working out your chart").frame(maxWidth: .infinity).padding(.vertical, 40) }
                    .listRowBackground(Color.card)
            } else if let snapshot = model.current(for: profile) {
                chartSections(snapshot)
            } else {
                ContentUnavailableView {
                    Label("Add your birth date to see your chart", systemImage: "circle.dashed")
                } description: {
                    Text("Check your birth details in Profile and try again.")
                } actions: {
                    Button("Try again") { attempt += 1 }
                }
            }
        }
        .listStyle(.insetGrouped).orbitaraList()
        .navigationTitle("Birth chart")
        .navigationBarTitleDisplayMode(.large)
        .onAppear { hostTab = router.tab; presentIntroductionIfNeeded() }
        #if DEBUG
        .task {
            // Store recordings (`-orbitaraChart flip`): the Western wheel, then the Vedic kundali.
            guard DebugLaunch.chartSystem == "flip" else { return }
            try? await Task.sleep(for: .seconds(3.5))
            withAnimation(.easeInOut(duration: 0.4)) { system = .vedic }
        }
        #endif
        .task(id: LoadKey(profile: profile, attempt: attempt, uid: AuthService.shared.accountKey)) {
            guard profileOwner == AuthService.shared.accountKey else { model.cancel(); return }
            await model.load(profile)
            if model.current(for: profile) != nil, !Task.isCancelled {
                Telemetry.shared.screen(.chart)
                Telemetry.shared.record(.feature(.chart), owner: model.owner)
            }
            presentIntroductionIfNeeded()
        }
        .onChange(of: router.tab) {
            if hostTab == router.tab { presentIntroductionIfNeeded(); return }
            pendingAsk = nil; introductionOwner = nil; selection = nil
        }
        .onChange(of: router.birthChartPoint) { presentIntroductionIfNeeded() }
        .onChange(of: profile) { pendingAsk = nil; introductionOwner = nil; selection = nil; model.cancel() }
        .onChange(of: AuthService.shared.accountKey) { pendingAsk = nil; introductionOwner = nil; selection = nil; model.cancel() }
        .onDisappear { pendingAsk = nil; introductionOwner = nil; selection = nil; model.cancel() }
        .sheet(item: $selection, onDismiss: readerClosed) { route in
            let reading = system == .vedic ? vedicReading : model.current(for: profile)
            if active, let snapshot = reading {
                ChartReaderSheet(root: route, snapshot: snapshot, profile: profile, onAsk: { question in
                    guard active else { return }
                    pendingAsk = (model.owner, question); selection = nil
                }, onIntroductionFinished: { if active { finishedIntroductionOwner = model.owner } }, vedic: system == .vedic)
                .id(route.id)
            }
        }
        .quietReviewOpportunity($reviewOpportunity) { active && selection == nil }
        .onChange(of: router.tab) { finishedIntroductionOwner = nil; reviewOpportunity = nil }
        .onChange(of: profile) { finishedIntroductionOwner = nil; reviewOpportunity = nil }
    }

    private var ownsChart: Bool { AccountPresentation.shared.natalChartUnlocked }

    private func presentIntroductionIfNeeded() {
        guard active, selection == nil, !PurchaseService.shared.checkoutInProgress,
              let snapshot = model.current(for: profile) else { return }
        if let point = router.birthChartPoint {
            router.birthChartPoint = nil
            if let index = snapshot.introduction.firstIndex(where: { $0.point.caseInsensitiveCompare(point) == .orderedSame }) {
                system = .western
                selection = .intro(index)
            }
            return
        }
        guard system == .western, !ChartIntroductionStore.shared.hasSeen, !snapshot.introduction.isEmpty else { return }
        introductionOwner = model.owner; selection = .intro(0)
    }

    private func readerClosed() {
        vedicReading = nil
        if finishedIntroductionOwner == AuthService.shared.accountKey, active {
            reviewOpportunity = ReviewOpportunity(owner: model.owner, trigger: "big_three_finished")
        }
        finishedIntroductionOwner = nil
        if introductionOwner == AuthService.shared.accountKey, active { ChartIntroductionStore.shared.markSeen() }
        introductionOwner = nil
        let question = pendingAsk; pendingAsk = nil
        if let question, question.uid == AuthService.shared.accountKey, active { onAsk(question.question) }
        else if router.birthChartPoint != nil { presentIntroductionIfNeeded() }
    }

    @ViewBuilder private func chartSections(_ s: ChartSnapshot) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("Your sky, the moment you arrived").textStyle(.ritual.size(28, lineHeight: 34)).foregroundStyle(.ink)
                if system == .western, let note = s.note { Text(note).textStyle(.todayCaption).foregroundStyle(.inkMuted) }
            }.padding(.vertical, 6)
            // The same word tabs as Today's Sun, Moon and Rising: one idiom for another view of this.
            WordTabs(items: ChartSystem.allCases.map { WordTabs.Item(id: $0.rawValue, label: $0.rawValue) },
                     selected: system.rawValue) { if let chosen = ChartSystem(rawValue: $0) { system = chosen } }
            if system == .western {
                let chart = CastChart(s)
                NatalWheel(bodies: chart.bodies, aspects: chart.aspects, ascendant: chart.ascendant, selected: selectedPlanet,
                    locked: Set(s.planets.filter { !ChartReadingAccessBridge.planetOpen($0.name) }.map(\.name)),
                    lockedHouses: Set(s.houses.filter { !ChartReadingAccessBridge.houseOpen($0.number) }.map(\.number)),
                    onPlanetTap: { body in
                        guard active else { return }
                        selectedPlanet = body.name; selection = .planet(body.name)
                    },
                    onHouseTap: { house in if active && s.hasHouses { selection = .house(house) } })
                    .aspectRatio(1, contentMode: .fit)
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                ObservatorySignature(surface: .birthChart, calculation: s.calculation, chartNote: s.note)
            } else {
                KundaliView(profile: profile) { route, snapshot in
                    guard active, system == .vedic else { return }
                    vedicReading = snapshot
                    selection = route
                }
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            }
        }.listRowBackground(Color.card)
        if system == .western { westernSections(s) }
    }

    @ViewBuilder private func westernSections(_ s: ChartSnapshot) -> some View {
        if let story = s.story {
            Section {
                ChartReadingActions(minutes: story.minutes, ownsChart: ownsChart,
                    onRead: { selection = .story }, onFullChart: { selection = .studio(.poster) })
            }.listRowBackground(Color.card)
        }
        Section("Your big three") {
            ForEach(Array(s.introduction.enumerated()), id: \.element.id) { index, page in
                Button { introductionOwner = model.owner; selection = .intro(index) } label: {
                    LabeledContent(page.point, value: page.sign).foregroundStyle(.ink)
                }.accessibilityHint("Read about your \(page.point.lowercased()) sign")
            }
            if s.rising == nil { Text("Add your birth details in Profile to see your rising sign.").textStyle(.todayCaption).foregroundStyle(.inkMuted) }
        }.listRowBackground(Color.card)
        Section("Placements") {
            ForEach(s.planets) { planet in
                Button {
                    guard active else { return }
                    selectedPlanet = planet.name; selection = .planet(planet.name)
                } label: {
                    ChartPlacementRow(planet: planet, locked: !ChartReadingAccessBridge.planetOpen(planet.name))
                }
                .buttonStyle(.plain)
                .listRowBackground(selectedPlanet == planet.name ? Color.cardInset : Color.card)
                .accessibilityValue(ChartReadingAccessBridge.planetOpen(planet.name) ? "" : "Full reading requires Pro or a birth chart purchase")
                .accessibilityAddTraits(selectedPlanet == planet.name ? .isSelected : [])
                .accessibilityHint("Read this placement")
            }
        }
        if s.hasHouses {
            Section("Your houses") {
                ForEach(s.houses) { house in
                    Button { selection = .house(house.number) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("House \(house.number) · \(house.overview.title)").textStyle(.todayBody).foregroundStyle(.ink)
                                Text(house.planets.isEmpty ? "No planets in this house" : house.planets.joined(separator: ", "))
                                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            }
                            Spacer(minLength: 0)
                            if !ChartReadingAccessBridge.houseOpen(house.number) {
                                Image(systemName: "lock.fill").font(.system(size: 12)).foregroundStyle(.gold)
                                    .accessibilityHidden(true)
                            }
                        }.padding(.vertical, 4).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityValue(ChartReadingAccessBridge.houseOpen(house.number) ? "" : "Full reading requires Pro or a birth chart purchase")
                }
            }.listRowBackground(Color.card)
        }
        if !s.angles.isEmpty {
            Section {
                ForEach(Array(s.angles.enumerated()), id: \.offset) { _, angle in
                    Button {
                        if let id = angle.readable { selection = .reading(id, angle.lead) }
                        else { selectedPlanet = angle.first; selection = .planet(angle.first) }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(angle.first) and \(angle.second)").textStyle(.todayBody.weight(.medium)).foregroundStyle(.ink)
                            Text("\(angle.label), \(angle.angle)° · \(angle.orbLabel)").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                        }.padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            } header: { Text("Close angles") } footer: {
                Text("Pairs of planets sitting at a classic angle to each other, tightest first. Measured from your own positions.")
            }.listRowBackground(Color.card)
        }
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("More than just your Sun sign").textStyle(.ritual.size(24, lineHeight: 29)).foregroundStyle(.ink)
                Text(s.moon != nil && s.rising != nil
                     ? "Share your Sun, Moon and Rising. Ask your friends to send theirs back."
                     : "Share the placements confirmed by your birth details.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                Button(ownsChart ? "Make my chart card" : "Unlock chart sharing") { selection = .studio(.natalCard) }.frame(minHeight: 44)
            }.padding(.vertical, 8)
        }.listRowBackground(Color.card)
        Section {
            Text(s.hasHouses ? "Western (tropical) zodiac, whole-sign houses." : "Western (tropical) zodiac.")
                .textStyle(.todayCaption).foregroundStyle(.inkMuted)
        }
            .listRowBackground(Color.card)
    }
}
