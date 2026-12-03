import OrbitaraCore
import SwiftUI

/// Tonight's Moon (Android: ui/home/today/MoonPhase.kt MoonCard, MoonRealWorld.kt): the real Moon
/// shaded to tonight's phase, where it is in the cycle, what it means in real life and in
/// tradition, and a way to ask what it means for the reader. Rise and set only with a real horizon.
struct MoonCardView: View {
    let sky: LocalMoonSky?
    var onAsk: (String) -> Void = { _ in }
    var onHistory: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let sky {
                content(sky)
            } else {
                HStack(spacing: 20) {
                    Circle().fill(Color.inkMuted.opacity(0.14)).frame(width: 112, height: 112)
                    SkeletonLines(lines: 3)
                }
            }
        }
    }

    /// Tonight's Moon, then two places to go from it (Android MoonCard): the phase, its sign with
    /// the minute it leaves, one line of facts, and two rows under hairlines. No notes beneath.
    @ViewBuilder
    private func content(_ sky: LocalMoonSky) -> some View {
        let stay = MoonStay.current().flatMap { $0.sign == sky.moonSignWestern ? " " + MoonStay.untilPhrase($0.leaves) : nil } ?? ""
        let rises: String? = sky.placeLabel.isEmpty ? nil : sky.moonrise.map { Self.format(hour: Int($0.hour), minute: Int($0.minute)) }
        let facts = (["\(sky.illuminatedPercent)% lit"] + (rises.map { ["rises \($0)"] } ?? [])).joined(separator: "  ·  ")
        HStack(spacing: 22) {
            ArrivingMoon(angle: sky.elongationDeg, size: 112)
            VStack(alignment: .leading, spacing: 0) {
                Text("TONIGHT")
                    .textStyle(.eyebrow)
                    .foregroundStyle(.gold)
                Text(sky.phaseName.lowercased().prefix(1).uppercased() + sky.phaseName.lowercased().dropFirst())
                    .textStyle(.heroHeadline.size(30, lineHeight: 34))
                    .foregroundStyle(.ink)
                    .padding(.top, 6)
                if !sky.moonSignWestern.isEmpty {
                    Text("In \(sky.moonSignWestern)\(stay)")
                        .textStyle(.ritual.size(18, lineHeight: 24))
                        .foregroundStyle(.ink)
                        .padding(.top, 6)
                }
                Text(facts)
                    .textStyle(.todayCaption.size(14, lineHeight: 20))
                    .monospacedDigit()
                    .foregroundStyle(.inkSecondary)
                    .padding(.top, 6)
            }
        }
        .accessibilityElement(children: .combine)
        .padding(.bottom, 24)

        linkRow("What tonight means for you") {
            var q = "Tonight's Moon is \(sky.phaseName.lowercased())"
            if !sky.moonSignWestern.isEmpty { q += " in \(sky.moonSignWestern)" }
            q += ". How does it affect me, and what should I do with it?"
            onAsk(q)
        }
        linkRow("The Moon, night by night", action: onHistory)
        Hairline()
    }

    private func linkRow(_ title: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Hairline()
            Button(action: action) {
                HStack {
                    Text(title).textStyle(.editorialTitle.size(21, lineHeight: 27)).foregroundStyle(.ink)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.gold)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private static func format(hour: Int, minute: Int) -> String {
        var c = DateComponents()
        c.hour = hour
        c.minute = minute
        guard let date = Calendar.current.date(from: c) else { return "—" }
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: date)
    }
}
