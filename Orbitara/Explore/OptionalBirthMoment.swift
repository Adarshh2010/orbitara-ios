import MapKit
import OrbitaraCore
import SwiftUI

/// A place picked from Apple Maps search: the name shown, and what the chart is cast from.
struct BirthPlace: Codable, Equatable, Hashable {
    let name: String
    let latitude: Double
    let longitude: Double
    let timeZoneId: String
}

/// Someone else's birth minute and place (Android: YourPerson.Person.birthTime/birthPlace). Both
/// optional; with both, their chart has a rising sign and an exact Moon.
struct BirthMoment: Equatable {
    let time: String
    let place: String
    let latitude: Double
    let longitude: Double
    let timeZoneId: String

    /// "06:40" and "6:40 AM" both become "06:40"; anything else is no time.
    static func normalizedTime(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return BirthClock.shared.normalize(raw: trimmed)
    }

    /// Their chart cast for this minute and place, or nil when it cannot be cast.
    func chart(name: String, day: Int, month: Int, year: Int) -> ChartSnapshot? {
        ChartSnapshotBridge.calculate(ChartBirthInput(name: name, year: String(year), month: month, day: day,
            time: time, zone: timeZoneId, latitude: latitude, longitude: longitude))
    }
}

extension YourPersonStore.Person {
    var place: BirthPlace? {
        guard let birthPlace, let latitude, let longitude, let timeZoneId else { return nil }
        return BirthPlace(name: birthPlace, latitude: latitude, longitude: longitude, timeZoneId: timeZoneId)
    }
}

/// Their birth time and place, both optional, as one Form section under the date (Android:
/// ui/partner/OptionalBirthMoment.kt), on the native time wheel and Apple Maps search.
struct OptionalBirthMomentSection: View {
    @Binding var time: Date?
    @Binding var place: BirthPlace?
    var forFullReportOnly = false
    @State private var choosingTime = false
    @State private var timeDraft = Date.now
    @State private var choosingPlace = false

    var body: some View {
        Section {
            row("Their birth time", value: time?.formatted(date: .omitted, time: .shortened), placeholder: "Add a time") {
                timeDraft = time ?? Self.date("12:00") ?? .now
                choosingTime = true
            }
            .swipeActions { if time != nil { Button("Remove", role: .destructive) { time = nil } } }
            row("Their birth place", value: place?.name, placeholder: "Add a place") { choosingPlace = true }
                .swipeActions { if place != nil { Button("Remove", role: .destructive) { place = nil } } }
        } footer: {
            Text(forFullReportOnly
                 ? "Optional. A birth time and place add their rising sign and exact Moon to the full report."
                 : "Both optional. With a birth time and place, the reading gets sharper: their rising sign and exact Moon.")
        }
        .sheet(isPresented: $choosingPlace) {
            BirthPlacePicker { place = $0 }
        }
        .sheet(isPresented: $choosingTime) {
            NavigationStack {
                DatePicker("Their birth time", selection: $timeDraft, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .navigationTitle("Their birth time")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { choosingTime = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Use time") {
                                time = timeDraft
                                choosingTime = false
                            }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func row(_ label: String, value: String?, placeholder: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label).foregroundStyle(.ink)
                Spacer(minLength: 12)
                Text(value ?? placeholder).foregroundStyle(value == nil ? Color.gold : Color.inkSecondary)
                    .lineLimit(1)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(value ?? "not added")")
    }

    /// "HH:mm" for a time picked on the wheel.
    static func time24(_ date: Date?) -> String? {
        guard let date else { return nil }
        let parts = Calendar(identifier: .gregorian).dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// The wheel's starting value for a saved "HH:mm".
    static func date(_ time24: String?) -> Date? {
        let parts = time24?.split(separator: ":").compactMap { Int($0) } ?? []
        guard parts.count == 2 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(hour: parts[0], minute: parts[1]))
    }
}

/// Apple Maps place search for someone else's birth place.
private struct BirthPlacePicker: View {
    let onPick: (BirthPlace) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var search = PlaceSearch()
    @State private var resolving = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if failed {
                    Text("That place couldn't be found. Try another spelling or a nearby city.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
                ForEach(search.results, id: \.self) { result in
                    Button { Task { await choose(result) } } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.title).textStyle(.todayBody).foregroundStyle(.ink)
                            if !result.subtitle.isEmpty {
                                Text(result.subtitle).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(resolving)
                }
                .listRowBackground(Color.card)
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .overlay { if resolving { ProgressView() } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search city")
            .onChange(of: query) { _, value in failed = false; search.update(value) }
            .navigationTitle("Their birth place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .tint(.gold)
        }
    }

    private func choose(_ completion: MKLocalSearchCompletion) async {
        resolving = true
        defer { resolving = false }
        guard let item = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start().mapItems.first,
              let zone = item.timeZone?.identifier else { failed = true; return }
        let name = [completion.title, completion.subtitle].filter { !$0.isEmpty }.joined(separator: ", ")
        onPick(BirthPlace(name: name, latitude: item.placemark.coordinate.latitude,
                          longitude: item.placemark.coordinate.longitude, timeZoneId: zone))
        dismiss()
    }
}
