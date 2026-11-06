import OrbitaraCore
import SwiftUI

/// Compatibility with your person (Android: ui/components/CompatibilityMatcher.kt and
/// ui/partner/): the two signs, the score and verdict, the facets, and the story of the two of
/// you, all from the shared compatibility engines, so both phones read the same couple the same
/// way. Checking is free.
struct CompatibilityView: View {
    let profile: UserProfile
    let onAsk: (String) -> Void

    @State private var people = YourPersonStore.shared
    @State private var editing = false
    #if DEBUG
    /// Store captures (`-orbitaraCompatRead story` or a facet such as `Passion`): open that read.
    @State private var debugRead: String?
    #endif

    private var userSign: String? {
        guard (1 ... 12).contains(profile.birthMonth), (1 ... 31).contains(profile.birthDay) else { return nil }
        return SunSign.name(month: profile.birthMonth, day: profile.birthDay)
    }

    var body: some View {
        list
        #if DEBUG
            .navigationDestination(item: $debugRead) { key in
                if let person = people.current, let userSign {
                    let reading = CompatibilityEngine.shared.read(
                        userSign: userSign, partnerSign: person.sign,
                        userDay: Int32(profile.birthDay), userMonth: Int32(profile.birthMonth),
                        partnerDay: Int32(person.day), partnerMonth: Int32(person.month))
                    let story = MatchStory.shared.build(userName: profile.name, partnerName: person.name,
                                                        userSign: userSign, partnerSign: person.sign, reading: reading)
                    if key == "story", let story {
                        MatchStoryReader(story: story, onAsk: onAsk)
                    } else if let facet = reading.facets.first(where: { $0.label.caseInsensitiveCompare(key) == .orderedSame }) {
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
        List {
            if let person = people.current, let userSign {
                let reading = CompatibilityEngine.shared.read(
                    userSign: userSign, partnerSign: person.sign,
                    userDay: Int32(profile.birthDay), userMonth: Int32(profile.birthMonth),
                    partnerDay: Int32(person.day), partnerMonth: Int32(person.month)
                )
                let story = MatchStory.shared.build(userName: profile.name, partnerName: person.name,
                                                    userSign: userSign, partnerSign: person.sign, reading: reading)
                Section {
                    header(person: person, userSign: userSign, reading: reading)
                }
                .listRowBackground(Color.card)

                if let story {
                    Section {
                        NavigationLink { MatchStoryReader(story: story, onAsk: onAsk) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Read more about the two of you")
                                    .textStyle(.ritual.size(21, lineHeight: 27))
                                    .foregroundStyle(.ink)
                                Text("Free reading · \(story.minutes) min")
                                    .textStyle(.todayCaption)
                                    .foregroundStyle(.gold)
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    .listRowBackground(Color.card)
                }

                Section("How you fit") {
                    ForEach(reading.facets, id: \.label) { facet in
                        NavigationLink { CompatibilityFacetReading(facet: facet, story: story, onAsk: onAsk) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(facet.label).textStyle(.todayBody.weight(.medium)).foregroundStyle(.ink)
                                Spacer()
                                Text("\(facet.score)%").textStyle(.todayBody.size(15)).foregroundStyle(.inkSecondary).monospacedDigit()
                            }
                            ProgressView(value: Double(facet.score), total: 100)
                                .tint(.gold)
                            Text(facet.note).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                        }
                        .padding(.vertical, 4)
                        }
                    }
                }
                .listRowBackground(Color.card)

                Section("The two of you") {
                    Text(CompatibilityEngine.shared.generateDeterministicInsight(
                        userSign: userSign, partnerSign: person.sign,
                        userName: profile.name, partnerName: person.name, reading: reading
                    ))
                    .textStyle(.todayReading)
                    .foregroundStyle(.ink)
                    Text(CompatibilityPoetry.shared.aspectNarrative(aspect: reading.aspect))
                        .textStyle(.todayBody)
                        .foregroundStyle(.ink)
                    let hold = CompatibilityPoetry.shared.holdAndWatch(aspect: reading.aspect, overallScore: reading.overall)
                    LabeledContent {
                        Text(hold.holdOnto).multilineTextAlignment(.trailing)
                    } label: {
                        Label("Hold on to", systemImage: "heart")
                    }
                    LabeledContent {
                        Text(hold.watchFor).multilineTextAlignment(.trailing)
                    } label: {
                        Label("Watch for", systemImage: "eye")
                    }
                    Text(CompatibilityPoetry.shared.closingBlessing(overallScore: reading.overall))
                        .textStyle(.ritual.size(19, lineHeight: 26))
                        .foregroundStyle(.ink)
                }
                .listRowBackground(Color.card)

                Section {
                    ShareCardButton(input: ShareCardInput(kind: .synastry, name: profile.name, partner: person.name, sign: userSign, partnerSign: person.sign,
                        userDay: profile.birthDay, userMonth: profile.birthMonth, partnerDay: person.day, partnerMonth: person.month),
                        title: "Send them your chemistry", explanation: "The best part is their reaction. Share your result and ask: does this feel like us?")
                }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)

                Section {
                    Button("Ask about \(person.firstName) and me") {
                        onAsk("What does my chart say about me and \(person.firstName) (born \(person.birthDate?.formatted(.dateTime.day().month(.wide).year()) ?? ""))? Where do we click, where do we clash, and when does it get easier?")
                    }
                    .textStyle(.todayBody.weight(.semibold))
                    Button("Change your person") { editing = true }
                }
                .listRowBackground(Color.card)
            } else if userSign == nil {
                ContentUnavailableView("Add your date of birth in your profile to check compatibility.", systemImage: "person.2")
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        FeatureEngraving(name: "hounds")
                            .frame(height: 120)
                            .frame(maxWidth: .infinity)
                        Text("Someone specific?")
                            .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 32, lineHeight: 38, tracking: -0.3))
                            .foregroundStyle(.ink)
                        Text("Add their name and birthday once. Every love question then reads the two of you together: where you click, where you clash, and when it gets easier.")
                            .textStyle(.todayBody.size(15, lineHeight: 22))
                            .foregroundStyle(.inkSecondary)
                        PrimaryPill("Add someone") { editing = true }
                            .padding(.top, 8)
                    }
                    .padding(.vertical, 8)
                }
                .listRowBackground(Color.card)
            }
            Section {
                NavigationLink("Compatibility report") { CompatibilityReportEntry(profile: profile) }
            }.listRowBackground(Color.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .tint(.gold)
        .navigationTitle("Compatibility")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if people.current != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Change") { editing = true }
                }
            }
        }
        .sheet(isPresented: $editing) { PersonEditor() }
        .task { Telemetry.shared.screen(.compatibility); Telemetry.shared.record(.feature(.compatibility)); await people.refresh() }
        .modifier(RemoteFeatureGate(key: "compatibility", title: "Compatibility"))
    }

    private func header(person: YourPersonStore.Person, userSign: String, reading: CompatibilityReading) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 18) {
                signColumn(name: "You", sign: userSign)
                ZStack {
                    Circle().stroke(Color.hairline, lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: CGFloat(reading.overall) / 100)
                        .stroke(Color.gold, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(reading.overall)%")
                        .font(.system(size: 26, weight: .light, design: .serif))
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText())
                }
                .frame(width: 96, height: 96)
                .accessibilityLabel("\(reading.overall) percent")
                signColumn(name: person.firstName, sign: person.sign)
            }
            Text(CompatibilityPoetry.shared.titleLine(overallScore: reading.overall))
                .textStyle(.ritual.size(22, lineHeight: 28))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
            Text(reading.verdict)
                .textStyle(.todayBody.size(15))
                .foregroundStyle(.inkSecondary)
                .multilineTextAlignment(.center)
            Text("\(reading.aspect) · \(reading.aspectNote)")
                .textStyle(.todayCaption)
                .foregroundStyle(.inkMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }

    private func signColumn(name: String, sign: String) -> some View {
        VStack(spacing: 4) {
            FeatureEngraving(name: sign.lowercased())
                .frame(width: 64, height: 58)
            Text(name).textStyle(.todayCaption.weight(.medium)).foregroundStyle(.inkSecondary).lineLimit(1)
            Text(sign).textStyle(.editorialTitle.size(17, lineHeight: 21)).foregroundStyle(.ink)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Add or change your person: their name and birthday, on Apple's date wheel.
struct PersonEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = YourPersonStore.shared.current?.name ?? ""
    @State private var birthday = YourPersonStore.shared.current?.birthDate
        ?? Calendar.current.date(from: DateComponents(year: 1998, month: 6, day: 15)) ?? .now
    @State private var saving = false
    @State private var showsPurchase = false
    @State private var changeLimited = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Their name", text: $name)
                        .textContentType(.givenName)
                        .textInputAutocapitalization(.words)
                }
                Section {
                    DatePicker("Date of birth", selection: $birthday, in: ...Date.now, displayedComponents: .date)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                } header: {
                    Text("Date of birth")
                }
                if let message {
                    Section { Text(message).foregroundStyle(.red) }
                }
                if changeLimited {
                    Section {
                        Button("Get one extra change") { showsPurchase = true }.disabled(saving)
                    } footer: {
                        Text("One-time purchase.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .tint(.gold)
            .navigationTitle(YourPersonStore.shared.current == nil ? "Add your person" : "Change your person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving" : "Save") { save() }
                        .disabled(saving || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(saving)
        .sheet(isPresented: $showsPurchase) {
            OneTimePurchaseView(product: .partnerChange) {
                changeLimited = false
                message = "Your change is ready. Tap Save to change your person."
            }
        }
    }

    private func save() {
        saving = true
        message = nil
        Task {
            let result = await YourPersonStore.shared.save(name: name, birthday: birthday)
            saving = false
            switch result {
            case .saved:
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
