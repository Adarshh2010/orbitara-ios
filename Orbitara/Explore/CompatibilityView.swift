import OrbitaraCore
import SwiftUI

/// The saved person’s free reading, with access to their account-owned editor.
struct CompatibilityView: View {
    let profile: UserProfile
    let onAsk: (String) -> Void

    @State private var people = YourPersonStore.shared
    @State private var editing = false
    @State private var checked: ProfileSessionLease?
    @State private var failed: ProfileSessionLease?
    @State private var report: (lease: ProfileSessionLease, prepared: PreparedCompatibilityReport)?
    @State private var showsReport = false
    @State private var reportNotice: String?
    #if DEBUG
    /// Store captures (`-orbitaraCompatRead story` or a facet such as `Passion`): open that read.
    @State private var debugRead: String?
    #endif

    var body: some View {
        list
        #if DEBUG
            .navigationDestination(item: $debugRead) { key in
                if let person = people.current,
                   let match = CompatibilityMatch(profile: profile, subject: CompatibilitySubject(person: person)) {
                    let story = match.story
                    if key == "story", let story {
                        MatchStoryReader(story: story, onAsk: onAsk)
                    } else if let facet = match.reading.facets.first(where: { $0.label.caseInsensitiveCompare(key) == .orderedSame }) {
                        CompatibilityFacetReading(facet: facet, story: story, onAsk: onAsk)
                    }
                }
            }
            .task {
                guard let key = UserDefaults.standard.string(forKey: "orbitaraCompatRead") else { return }
                // Recordings (`-orbitaraLive YES`) hold on the match first, as a person would.
                try? await Task.sleep(for: .seconds(DebugLaunch.live ? 6 : 1))
                debugRead = key
            }
        #endif
    }

    private var list: some View {
        let lease = ProfileStore.shared.lease
        return List {
            if let person = people.current {
                savedContent(person, lease: lease)
            } else {
                emptyContent(lease)
                Section {
                    NavigationLink("Compatibility report") { CompatibilityEntry(profile: profile) }
                }.listRowBackground(Color.card)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .tint(.gold)
        .navigationTitle("Your person")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if people.current != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Change") { editing = true }
                }
            }
        }
        .sheet(isPresented: $editing) { PersonEditor() }
        .navigationDestination(isPresented: $showsReport) {
            if let report, ProfileStore.shared.isCurrent(report.lease) {
                ReportReaderView(prepared: report.prepared)
            }
        }
        .onChange(of: lease) {
            editing = false
            showsReport = false
            report = nil
            reportNotice = nil
        }
        .task(id: lease) {
            Telemetry.shared.screen(.compatibility)
            Telemetry.shared.record(.feature(.compatibility))
            await checkSavedPerson(lease)
        }
        .modifier(RemoteFeatureGate(key: "compatibility", title: "Compatibility"))
    }

    @ViewBuilder
    private func savedContent(_ person: YourPersonStore.Person, lease: ProfileSessionLease) -> some View {
        let ask: (String) -> Void = { question in
            guard ProfileStore.shared.isCurrent(lease), people.current == person else { return }
            onAsk(question)
        }
        SavedPersonDetails(person: person)
        Section {
            Button("Ask about \(person.firstName) and me") { ask(person.askQuestion) }
                .textStyle(.todayBody.weight(.semibold))
            Button("Change your person") { editing = true }
        } footer: {
            if checked == lease {
                Text(changeWindow).textStyle(.todayCaption)
            }
        }
        .listRowBackground(Color.card)

        if let match = CompatibilityMatch(profile: profile, subject: CompatibilitySubject(person: person)) {
            CompatibilityResultSections(match: match, onAsk: ask)
        } else {
            Text("Add your date of birth in Profile to read your match.")
                .textStyle(.todayBody).foregroundStyle(.inkSecondary)
        }
        Section {
            Button("Read the free report preview") { prepareReport(person, lease: lease) }
                .textStyle(.todayBody.weight(.semibold))
            if let reportNotice { Text(reportNotice).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
        }
        .listRowBackground(Color.card)
    }

    private func emptyContent(_ lease: ProfileSessionLease) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                FeatureEngraving(name: "hounds")
                    .frame(height: 120)
                    .frame(maxWidth: .infinity)
                Text("Someone specific?")
                    .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 32, lineHeight: 38, tracking: -0.3))
                    .foregroundStyle(.ink)
                Text("Save their name and birthday to see their chart details and ask about the two of you.")
                    .textStyle(.todayBody.size(15, lineHeight: 22))
                    .foregroundStyle(.inkSecondary)
                if !AuthService.shared.isSignedIn || checked == lease {
                    PrimaryPill("Add someone") { editing = true }
                        .padding(.top, 8)
                } else if failed == lease {
                    Text("Couldn't check for saved details.").foregroundStyle(.inkSecondary)
                    Button("Try again") {
                        failed = nil
                        Task { await checkSavedPerson(lease) }
                    }
                } else {
                    ProgressView("Checking for saved details…")
                }
            }
            .padding(.vertical, 8)
        }
        .listRowBackground(Color.card)
    }

    private func checkSavedPerson(_ lease: ProfileSessionLease) async {
        guard AuthService.shared.isSignedIn, ProfileStore.shared.isCurrent(lease) else { return }
        let loaded = await people.refresh()
        guard !Task.isCancelled, ProfileStore.shared.isCurrent(lease) else { return }
        checked = loaded ? lease : nil
        failed = loaded ? nil : lease
    }

    private func prepareReport(_ person: YourPersonStore.Person, lease: ProfileSessionLease) {
        guard ProfileStore.shared.isCurrent(lease), people.current == person,
              RemoteConfigStore.shared.isEnabled("compatibility") else { return }
        guard let prepared = PreparedCompatibilityReport(profile: profile, subject: CompatibilitySubject(person: person)) else {
            reportNotice = "Add your complete birth date in Profile to open the preview."
            return
        }
        report = (lease, prepared)
        reportNotice = nil
        showsReport = true
    }

    private var changeWindow: String {
        let availability: String
        if people.changesLeft >= 2 {
            availability = "Two free changes available in a rolling 15-day window."
        } else if people.changesLeft == 1 {
            availability = "One free change left in this 15-day window."
        } else if let next = people.nextFreeChangeAt {
            availability = "Your next free change opens on \(next.formatted(date: .long, time: .omitted))."
        } else {
            availability = "No free changes left in this 15-day window."
        }
        if people.changeCredits == 1 { return availability + " One extra change available." }
        if people.changeCredits > 1 { return availability + " \(people.changeCredits) extra changes available." }
        return availability
    }
}

private struct SavedPersonDetails: View {
    let person: YourPersonStore.Person
    @State private var cast: (YourPersonStore.Person, WesternChart?)?

    var body: some View {
        let chart = cast?.0 == person ? cast?.1 : nil
        Section {
            if let date = person.birthDate {
                LabeledContent("Date of birth", value: date.formatted(date: .long, time: .omitted))
            }
            if let time = OptionalBirthMomentSection.date(person.birthTime) {
                LabeledContent("Birth time", value: time.formatted(date: .omitted, time: .shortened))
            }
            if let place = person.birthPlace { LabeledContent("Birth place", value: place) }
        } header: {
            Text(person.name)
        }
        .listRowBackground(Color.card)
        Section {
            LabeledContent("Sun", value: chart?.sun.sign ?? person.sign)
            if let chart, chart.moonCertain, let moon = chart.moon { LabeledContent("Moon", value: moon.sign) }
            if let rising = chart?.rising { LabeledContent("Rising", value: rising.sign) }
        } header: {
            Text("Birth chart")
        } footer: {
            if chart?.rising == nil { Text("A confirmed birth time and place help calculate their Rising sign and exact Moon.") }
        }
        .listRowBackground(Color.card)
        .task(id: person) { cast = (person, CompatibilitySubject(person: person).westernChart()) }
    }
}

/// Add or change your person: their name and birthday, on Apple's date wheel.
struct PersonEditor: View {
    var questionToResume: String? = nil
    var onSaved: (ProfileSessionLease) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @State private var session = ProfileStore.shared.lease
    @State private var savedPersonAtOpen = YourPersonStore.shared.current
    @State private var name = YourPersonStore.shared.current?.name ?? ""
    @State private var birthday = YourPersonStore.shared.current?.birthDate
        ?? Calendar(identifier: .gregorian).date(from: DateComponents(year: 1998, month: 6, day: 15)) ?? .now
    @State private var confirmedBirthday = YourPersonStore.shared.current?.birthDate
    @State private var time = OptionalBirthMomentSection.date(YourPersonStore.shared.current?.birthTime)
    @State private var place = YourPersonStore.shared.current?.place
    @State private var saving = false
    @State private var showsPurchase = false
    @State private var changeLimited = false
    @State private var message: String?

    private var birthDateSelection: Binding<Date> {
        Binding(get: { birthday }, set: { birthday = $0; confirmedBirthday = nil; message = nil })
    }

    var body: some View {
        NavigationStack {
            Form {
                if let questionToResume {
                    Section { Text(questionToResume) } header: { Text("Your question") } footer: {
                        Text("Save their details to continue this question.")
                    }
                }
                Section {
                    TextField("Their name", text: $name)
                        .textContentType(.givenName)
                        .textInputAutocapitalization(.words)
                }
                Section {
                    DatePicker("Date of birth", selection: birthDateSelection, in: ...Date.now, displayedComponents: .date)
                        .environment(\.calendar, Calendar(identifier: .gregorian))
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                    if confirmedBirthday == nil {
                        Button("Use \(birthday.formatted(date: .long, time: .omitted))") { confirmedBirthday = birthday }
                    }
                } header: {
                    Text("Date of birth")
                }
                OptionalBirthMomentSection(time: $time, place: $place)
                if let message {
                    Section { Text(message).foregroundStyle(.red) }
                }
                if YourPersonStore.shared.loadFailed {
                    Section {
                        Text("Your saved details couldn't be opened. The local copy has been kept.")
                        Button("Try loading saved details") {
                            saving = true
                            Task {
                                let loaded = await YourPersonStore.shared.refresh()
                                guard session == ProfileStore.shared.lease else { return }
                                if loaded {
                                    savedPersonAtOpen = YourPersonStore.shared.current
                                    if let person = YourPersonStore.shared.current {
                                        name = person.name; birthday = person.birthDate ?? birthday
                                        confirmedBirthday = person.birthDate
                                        time = OptionalBirthMomentSection.date(person.birthTime); place = person.place
                                    }
                                    message = nil
                                } else { message = "Couldn't load your saved details. Check your connection and try again." }
                                saving = false
                            }
                        }.disabled(saving)
                    }
                }
                if changeLimited {
                    Section {
                        Button("Get one extra change") { showsPurchase = true }.disabled(saving)
                    } footer: {
                        Text("One-time purchase. 📩 The PDF comes to your email too.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .tint(.gold)
            .navigationTitle(YourPersonStore.shared.current == nil ? "Add your person" : "Change your person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving" : questionToResume == nil ? "Save" : "Save and ask") { save() }
                        .disabled(saving || confirmedBirthday == nil || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(saving)
        .onChange(of: ProfileStore.shared.lease) { dismiss() }
        .sheet(isPresented: $showsPurchase) {
            OneTimePurchaseView(product: .partnerChange) {
                changeLimited = false
                message = "Your change is ready. Tap Save to change your person."
            }
        }
    }

    private func save() {
        guard let confirmedBirthday else { return }
        saving = true
        message = nil
        Task {
            guard YourPersonStore.shared.current == savedPersonAtOpen else {
                saving = false
                message = "Your saved person changed. Reopen this page to review their details."
                return
            }
            let result = await YourPersonStore.shared.save(name: name, birthday: confirmedBirthday,
                time: OptionalBirthMomentSection.time24(time), place: place, expectedSession: session)
            guard ProfileStore.shared.isCurrent(session) else { return }
            saving = false
            switch result {
            case .saved:
                onSaved(session)
                dismiss()
            case .limitReached(let next):
                changeLimited = true
                message = next.map { "A free change opens again on \($0.formatted(.dateTime.day().month(.wide)))." }
                    ?? "A free change opens again once 15 days have passed."
            case .failed(let text):
                message = text
            }
        }
    }
}
