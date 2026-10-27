import OrbitaraCore
import SwiftUI

/// The same ephemeris as the Moon card, sampled at 9 PM local for seven calendar evenings.
struct MoonHistoryView: View {
    let profile: UserProfile
    let onAsk: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var nights: [Night] = []

    private struct Night: Identifiable {
        let date: Date
        let label: String
        let sky: LocalMoonSky
        var id: Date { date }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("The Moon this week").textStyle(.eyebrow).foregroundStyle(.gold)
                    Text("Each evening at 9 PM, in your phone’s time zone.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }.listRowBackground(Color.clear)
                Section {
                    ForEach(nights) { night in
                        HStack(alignment: .center, spacing: 16) {
                            MoonPhaseDisc(fraction: night.sky.illuminatedFraction, waxing: night.sky.isWaxing)
                                .frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(night.label).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                                Text(night.sky.phaseName).textStyle(.todayBody.weight(.medium))
                                Text(detail(night.sky)).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            }
                        }
                        .padding(.vertical, 6).accessibilityElement(children: .combine)
                    }
                }.listRowBackground(Color.card)
                if let first = nights.first, let last = nights.last {
                    Section {
                        Button("Ask how this week’s Moon affects me") {
                            let question = "This week the Moon went from \(last.sky.phaseName.lowercased()) to \(first.sky.phaseName.lowercased()). How has that affected me, and what comes next?"
                            dismiss()
                            onAsk(question)
                        }
                        .frame(minHeight: 44)
                    }.listRowBackground(Color.card)
                }
            }
            .scrollContentBackground(.hidden).background(Color.canvas)
            .navigationTitle("The last 7 nights").navigationBarTitleDisplayMode(.large)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task(id: profile) { load() }
            .tint(.gold)
        }
        .presentationDetents([.large])
    }

    private func detail(_ sky: LocalMoonSky) -> String {
        "\(sky.illuminatedPercent)% lit" + (sky.moonSignWestern.isEmpty ? "" : " · in \(sky.moonSignWestern)")
    }

    private func load() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        nights = (0 ..< 7).compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today),
                  let evening = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: day) else { return nil }
            let label = back == 0 ? "Tonight" : back == 1 ? "Last night" : day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
            let sky = Sky.shared.moon(latitude: profile.latitude ?? 0, longitude: profile.longitude ?? 0,
                zoneId: TimeZone.current.identifier, epochMs: Int64(evening.timeIntervalSince1970 * 1000), placeLabel: "")
            return Night(date: day, label: label, sky: sky)
        }
    }
}
