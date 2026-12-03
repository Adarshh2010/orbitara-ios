import OrbitaraCore
import SwiftUI

struct NumerologyPage: View {
    let profile: UserProfile

    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = ProfileStore.shared.lease
    @State private var showPro = false
    @State private var currentDate = Date.now

    private var ownsSession: Bool { ProfileStore.shared.isCurrent(session) }

    var body: some View {
        List {
            if ownsSession {
                let today = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: currentDate)
                if let year = today.year, let month = today.month, let day = today.day {
                    let hasPro = AccountPresentation.shared.isPremium
                    let reading = SoulNumbers.shared.read(
                        decomposedName: profile.name.decomposedStringWithCanonicalMapping,
                        day: Int32(clamping: profile.birthDay),
                        month: Int32(clamping: profile.birthMonth),
                        birthYear: profile.birthYear,
                        currentYear: Int32(year)
                    )
                    profileSections(reading, hasPro: hasPro)
                    if reading.results.contains(where: { $0.kind == .lifePath }) {
                        if let gift = BirthdayNumbers.shared.meaning(day: Int32(clamping: profile.birthDay)) {
                            Section("Your birthday") {
                                VStack(alignment: .leading, spacing: 8) {
                                    numberHeading(Int32(clamping: profile.birthDay), title: "The day you were born")
                                    Text(gift).textStyle(.todayReading).foregroundStyle(.ink)
                                }
                                .padding(.vertical, 8)
                            }
                            .listRowBackground(Color.card)
                        }
                        calendarSections(year: Int32(year), month: Int32(month), day: Int32(day),
                            dateKey: DailyHoroscopeService.dateKey(currentDate))
                    }
                }
            } else {
                ContentUnavailableView("Your account changed", systemImage: "person.crop.circle",
                    description: Text("Open Numerology again from your current profile."))
            }
        }
        .listStyle(.insetGrouped)
        .orbitaraList()
        .tint(.gold)
        .navigationTitle("Numerology")
        .navigationBarTitleDisplayMode(.large)
        .sheet(isPresented: $showPro) {
            if ownsSession { PaywallView(reason: .numerology) }
        }
        .onChange(of: ProfileStore.shared.lease) { showPro = false }
        .onChange(of: scenePhase) { _, phase in if phase == .active { currentDate = .now } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            currentDate = .now
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            currentDate = .now
        }
    }

    @ViewBuilder
    private func profileSections(_ reading: SoulNumbers.Reading, hasPro: Bool) -> some View {
        SkyPhoto(name: "whirlpool", bleed: 0)
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
        Section {
            Text("Your birth date and name make three numbers. Here is how each one shows up in real life.")
                .textStyle(.todayBody)
        } header: {
            Text("Your numbers")
        }
        .listRowBackground(Color.card)

        ForEach(reading.results, id: \.label) { result in
            if let chapter = NumberStories.shared.chapter(number: result.number, kind: result.kind) {
                Section(result.label) {
                    chapterRow(result, chapter: chapter, hasPro: hasPro)
                    Button("Ask about my \(result.label) number") {
                        ask(result.question())
                    }
                    .textStyle(.todayBody.weight(.semibold))
                }
                .listRowBackground(Color.card)
            }
        }

        if hasPro, let together = reading.together(name: profile.name) {
            Section("How the three fit together") {
                Text(together).textStyle(.todayReading)
            }
            .listRowBackground(Color.card)
        } else if !hasPro, !reading.results.isEmpty {
            Section("Go deeper with Pro") {
                Text("The hard part of each number and how to handle it, one small thing to try for each, and how your three numbers fit together.")
                    .textStyle(.todayBody)
                Button("See Pro options") {
                    guard ownsSession else { return }
                    showPro = true
                }
                .textStyle(.todayBody.weight(.semibold))
            }
            .listRowBackground(Color.card)
        }

        missingDetails(reading.results)

        if !reading.results.isEmpty {
            Section {
                Button("Ask about my numbers") { ask(reading.question()) }
                    .textStyle(.todayBody.weight(.semibold))
            }
            .listRowBackground(Color.card)
        }
    }

    private func chapterRow(_ result: SoulNumbers.Result, chapter: NumberStories.Chapter, hasPro: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let steps = steps(for: result) { NumberForming(steps: steps) { numberHeading(result.number, title: chapter.title) } }
            else { numberHeading(result.number, title: chapter.title) }
            Text(chapter.opening).textStyle(.todayReading)
            if let lore = NumberStories.shared.lore(number: result.number) {
                DisclosureGroup("Worth knowing") {
                    Text(lore)
                        .textStyle(.todayBody)
                        .foregroundStyle(.inkSecondary)
                        .padding(.top, 6)
                }
                .textStyle(.todayBody.weight(.medium))
            }
            if hasPro {
                Hairline()
                detail("The part that takes practice", chapter.turningPoint)
                detail("Take this into your day", chapter.practice)
            }
        }
        .foregroundStyle(.ink)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func missingDetails(_ results: [SoulNumbers.Result]) -> some View {
        let hasPath = results.contains { $0.kind == .lifePath }
        let hasSoul = results.contains { $0.kind == .soulUrge }
        let hasDestiny = results.contains { $0.kind == .destiny }
        if !hasPath || !hasSoul {
            Section("Details for your reading") {
                if !hasPath {
                    Text("Add your birth date in Profile to see Life Path, Personal Year, and Personal Day.")
                }
                if !hasDestiny {
                    Text(profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                         ? "Add your full name in Profile to see your Soul Urge and Destiny numbers."
                         : "Soul Urge and Destiny are available for names with Latin letters A to Z.")
                } else if !hasSoul {
                    Text("Soul Urge uses the vowels A, E, I, O and U in your name.")
                }
            }
            .textStyle(.todayBody)
            .listRowBackground(Color.card)
        }
    }

    @ViewBuilder
    private func calendarSections(year: Int32, month: Int32, day: Int32, dateKey: String) -> some View {
        let engine = NumerologyEngine.shared
        let birthDay = Int32(clamping: profile.birthDay)
        let birthMonth = Int32(clamping: profile.birthMonth)
        if let personalYear = engine.personalYear(day: birthDay, month: birthMonth, calendarYear: year) {
            Section("Your personal year") {
                numberHeading(personalYear.int32Value, title: engine.personalYearMeaning(number: personalYear.int32Value) ?? "")
                Button("Ask about my year") {
                    guard DailyHoroscopeService.dateKey().prefix(4) == dateKey.prefix(4) else { currentDate = .now; return }
                    ask("My personal year number for \(year) is \(personalYear.int32Value). What does that traditionally mean, and how might it relate to my birth chart?")
                }
                .textStyle(.todayBody.weight(.semibold))
            }
            .listRowBackground(Color.card)
        }
        if let personalDay = engine.personalDay(birthDay: birthDay, birthMonth: birthMonth, year: year, month: month, day: day) {
            Section("Your personal day") {
                numberHeading(personalDay.int32Value, title: engine.personalDayMeaning(number: personalDay.int32Value) ?? "")
                Button("Ask about my day") {
                    guard DailyHoroscopeService.dateKey() == dateKey else { currentDate = .now; return }
                    ask("My personal day number for \(dateKey) is \(personalDay.int32Value). What theme could I reflect on today, and how might it relate to my birth chart?")
                }
                .textStyle(.todayBody.weight(.semibold))
            }
            .listRowBackground(Color.card)
        }
    }

    private func numberHeading(_ number: Int32, title: String) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14))
        return layout {
            Text(number, format: .number)
                .textStyle(.editorialTitle.size(48, lineHeight: 54))
                .foregroundStyle(.gold)
            Text(title)
                .textStyle(.todayBody)
                .foregroundStyle(.ink)
        }
        .accessibilityElement(children: .combine)
    }

    /// Only shown when it lands on the very number being read.
    private func steps(for result: SoulNumbers.Result) -> NumberSteps.Steps? {
        let name = profile.name.decomposedStringWithCanonicalMapping
        let steps: NumberSteps.Steps? = switch result.kind {
        case .lifePath: Int32(profile.birthYear.trimmingCharacters(in: .whitespaces)).map {
            NumberSteps.shared.lifePath(day: Int32(clamping: profile.birthDay), month: Int32(clamping: profile.birthMonth), year: $0) }
        case .soulUrge: NumberSteps.shared.soulUrge(name: name)
        default: NumberSteps.shared.destiny(name: name)
        }
        guard let steps, steps.final == result.number else { return nil }
        return steps
    }

    private func detail(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .textStyle(.editorialTitle.size(22, lineHeight: 27))
                .accessibilityAddTraits(.isHeader)
                Text(text).textStyle(.todayReading)
        }
    }

    private func ask(_ question: String) {
        guard ownsSession, router.tab == .explore else { return }
        router.askDraft(question)
    }
}

/// A number shown being worked out: what it starts from, what is added, and what is left. The
/// finished line stays above the number as its working (Android: NumberForming).
private struct NumberForming<Heading: View>: View {
    let steps: NumberSteps.Steps
    @ViewBuilder let heading: Heading
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var step = 0
    @State private var shown = false

    var body: some View {
        let lines = steps.lines.map { $0.precomposedStringWithCanonicalMapping }
        let at = reduceMotion ? lines.count - 1 : min(step, lines.count - 1)
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                // Holds the height of the longest line from the start, so a long name moves nothing.
                Text(lines.max { $0.count < $1.count } ?? "").opacity(0).accessibilityHidden(true)
                Text(lines[at]).foregroundStyle(.inkSecondary).id(at).transition(.opacity)
            }
            .textStyle(.ritual.size(18, lineHeight: 25))
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
            heading
                .opacity(shown || reduceMotion ? 1 : 0)
                .offset(y: shown || reduceMotion ? 0 : 10)
        }
        .onScreen($visible)
        .task(id: visible) {
            guard visible, !reduceMotion, !shown else { return }
            while step < lines.count - 1 {
                do { try await Task.sleep(for: .seconds(1.3)) } catch { return }
                withAnimation(.easeInOut(duration: 0.6)) { step += 1 }
            }
            do { try await Task.sleep(for: .seconds(0.5)) } catch { return }
            withAnimation(.timingCurve(0.22, 0.61, 0.2, 1, duration: 1.4)) { shown = true }
        }
    }
}
