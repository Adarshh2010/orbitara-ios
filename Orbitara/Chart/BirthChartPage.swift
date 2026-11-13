import SwiftUI

enum ChartReaderRoute: Hashable, Identifiable {
    case intro(Int), story, planet(String), house(Int), reading(String, String?), report, studio(ChartStudioMode)
    var id: String { String(describing: self) }
}

/// Android's active natal page: introduction, wheel, placement/house readers and free story.
struct BirthChartPage: View {
    let profile: UserProfile
    let onAsk: (String) -> Void
    private struct LoadKey: Equatable { let profile: UserProfile; let attempt: Int; let uid: String }

    @Environment(AppRouter.self) private var router
    @State private var model = ChartPageModel(account: { AuthService.shared.accountKey }, prepare: {
        await ChartSnapshotBridge.prepare(ChartBirthInput($0))
    })
    @State private var selection: ChartReaderRoute?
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
                if barClosed, let story = snapshot.story {
                    Section {
                        readMoreButton(story)
                        PrimaryPill(ownsChart ? "Open your full chart" : "Unlock your full chart") { selection = .studio(.poster) }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .listRowBackground(Color.card)
                }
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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !barClosed, let story = model.current(for: profile)?.story {
                VStack(spacing: 8) {
                    HStack(alignment: .top, spacing: 4) {
                        readMoreButton(story)
                        // The bar can be put away; the same two actions stay at the end of the page.
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) { barClosed = true }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.inkMuted)
                                .frame(width: 30, height: 30)
                                .background(Color.cardInset, in: Circle())
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close")
                    }
                    PrimaryPill(ownsChart ? "Open your full chart" : "Unlock your full chart") { selection = .studio(.poster) }
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(Color.canvas)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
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
        .onChange(of: profile) { pendingAsk = nil; introductionOwner = nil; selection = nil; model.cancel() }
        .onChange(of: AuthService.shared.accountKey) { pendingAsk = nil; introductionOwner = nil; selection = nil; model.cancel() }
        .onDisappear { pendingAsk = nil; introductionOwner = nil; selection = nil; model.cancel() }
        .sheet(item: $selection, onDismiss: readerClosed) { route in
            if let snapshot = model.current(for: profile) {
                ChartReaderSheet(root: route, snapshot: snapshot, profile: profile, onAsk: { question in
                    guard active else { return }
                    pendingAsk = (model.owner, question); selection = nil
                }, onIntroductionFinished: { if active { finishedIntroductionOwner = model.owner } })
                .id(route.id)
            }
        }
        .quietReviewOpportunity($reviewOpportunity) { active && selection == nil }
        .onChange(of: router.tab) { finishedIntroductionOwner = nil; reviewOpportunity = nil }
        .onChange(of: profile) { finishedIntroductionOwner = nil; reviewOpportunity = nil }
    }

    private var ownsChart: Bool { AccountPresentation.shared.natalChartUnlocked }
    /// The reader put the bottom bar away; it stays away.
    @AppStorage("orbitara.chart.barClosed") private var barClosed = false

    private func readMoreButton(_ story: ChartSnapshot.Story) -> some View {
        Button { selection = .story } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Read more about you").textStyle(.ritual.size(22, lineHeight: 27)).foregroundStyle(.ink)
                    Text("Free reading, \(story.minutes) min").textStyle(.todayCaption).foregroundStyle(.gold)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.gold)
            }.frame(minHeight: 52).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func presentIntroductionIfNeeded() {
        guard active, selection == nil, !PurchaseService.shared.checkoutInProgress, !ChartIntroductionStore.shared.hasSeen,
              let snapshot = model.current(for: profile), !snapshot.introduction.isEmpty else { return }
        introductionOwner = model.owner; selection = .intro(0)
    }

    private func readerClosed() {
        if finishedIntroductionOwner == AuthService.shared.accountKey, active {
            reviewOpportunity = ReviewOpportunity(owner: model.owner, trigger: "big_three_finished")
        }
        finishedIntroductionOwner = nil
        if introductionOwner == AuthService.shared.accountKey, active { ChartIntroductionStore.shared.markSeen() }
        introductionOwner = nil
        let question = pendingAsk; pendingAsk = nil
        if let question, question.uid == AuthService.shared.accountKey, active { onAsk(question.question) }
    }

    @ViewBuilder private func chartSections(_ s: ChartSnapshot) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("Your sky, the moment you arrived").textStyle(.ritual.size(28, lineHeight: 34)).foregroundStyle(.ink)
                if let note = s.note { Text(note).textStyle(.todayCaption).foregroundStyle(.inkMuted) }
            }.padding(.vertical, 6)
            // The same word tabs as Today's Sun, Moon and Rising: one idiom for another view of this.
            WordTabs(items: ChartSystem.allCases.map { WordTabs.Item(id: $0.rawValue, label: $0.rawValue) },
                     selected: system.rawValue) { if let chosen = ChartSystem(rawValue: $0) { system = chosen } }
            if system == .western {
                let chart = CastChart(s)
                NatalWheel(bodies: chart.bodies, ascendant: chart.ascendant, selected: selectedPlanet,
                    onPlanetTap: { body in selectedPlanet = body.name; selection = .planet(body.name) },
                    onHouseTap: { house in if s.hasHouses { selection = .house(house) } })
                    .aspectRatio(1, contentMode: .fit)
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            } else {
                KundaliView(profile: profile)
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            }
        }.listRowBackground(Color.card)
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
                Button { selectedPlanet = planet.name; selection = .planet(planet.name) } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(WesternSky.symbol(planet.name)).frame(width: 26)
                        Text(WesternSky.displayName(planet.name)).textStyle(.todayBody.weight(.medium))
                        if planet.motion != nil { Mark(text: "Rx") }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(planet.sign).textStyle(.todayBody.size(15))
                            if let house = planet.house { Text("House \(house)").textStyle(.todayCaption) }
                        }.foregroundStyle(.inkSecondary)
                        Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(.inkMuted)
                    }.foregroundStyle(.ink).padding(.vertical, 4).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowBackground(selectedPlanet == planet.name ? Color.cardInset : Color.card)
                .accessibilityHint("Read this placement")
            }
        }
        if s.hasHouses {
            Section("Your houses") {
                ForEach(s.houses) { house in
                    Button { selection = .house(house.number) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("House \(house.number) · \(house.overview.title)").textStyle(.todayBody).foregroundStyle(.ink)
                            Text(house.planets.isEmpty ? "No planets in this house" : house.planets.joined(separator: ", "))
                                .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        }.padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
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
                Text("Share your Sun, Moon and Rising. Ask your friends to send theirs back.").textStyle(.todayBody).foregroundStyle(.inkSecondary)
                Button(ownsChart ? "Make my chart card" : "Unlock chart sharing") { selection = .studio(.natalCard) }.frame(minHeight: 44)
            }.padding(.vertical, 8)
        }.listRowBackground(Color.card)
        Section { Text("Western (tropical) zodiac, whole-sign houses.").textStyle(.todayCaption).foregroundStyle(.inkMuted) }
            .listRowBackground(Color.card)
    }
}
