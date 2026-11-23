import OrbitaraCore
import SwiftUI

struct MoonHistory: Identifiable {
    struct Night: Identifiable {
        let date: Date
        let label: String
        let sky: LocalMoonSky
        var id: Date { date }
    }

    let id = UUID()
    let nights: [Night]

    init(plan: TodayMoonPlan, tonight: LocalMoonSky?) {
        nights = (0..<7).compactMap { back in
            guard let evening = plan.evening(nightsAgo: back) else { return nil }
            let label = switch back {
            case 0: "Tonight"
            case 1: "Last night"
            default: evening.formatted(Date.FormatStyle(timeZone: plan.zone)
                .weekday(.wide).day().month(.abbreviated))
            }
            return Night(date: evening, label: label, sky: (back == 0 ? tonight : nil) ?? plan.sky(at: evening))
        }
    }
}

extension TodayMoonPlan {
    @MainActor func sky(at instant: Date) -> LocalMoonSky {
        Sky.shared.moon(latitude: horizon?.latitude ?? 0, longitude: horizon?.longitude ?? 0, zoneId: zone.identifier,
            epochMs: Int64(instant.timeIntervalSince1970 * 1000), placeLabel: horizon?.label ?? "")
    }
}

/// A snapshot of seven calendar evenings, ready when the sheet opens.
struct MoonHistoryView: View {
    let history: MoonHistory
    let onAsk: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("The Moon this week").textStyle(.eyebrow).foregroundStyle(.gold)
                    Text("Each evening at 9 PM, in your phone’s time zone.")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }.listRowBackground(Color.clear)
                Section {
                    ForEach(history.nights) { night in
                        HStack(alignment: .center, spacing: 16) {
                            MoonPhaseDisc(fraction: night.sky.illuminatedFraction, waxing: night.sky.isWaxing, animated: false)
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
                if let first = history.nights.first, let last = history.nights.last {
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
            .tint(.gold)
        }
        .presentationDetents([.large])
    }

    private func detail(_ sky: LocalMoonSky) -> String {
        "\(sky.illuminatedPercent)% lit" + (sky.moonSignWestern.isEmpty ? "" : " · in \(sky.moonSignWestern)")
    }
}
