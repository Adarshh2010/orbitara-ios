import SwiftUI

/// Also rendered by host proofs. No ActivityKit calls, network access or private profile data.
struct SkyActivityCard: View {
    let snapshot: SkyLiveSnapshot
    let stale: Bool
    var now = Date.now
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: snapshot.symbol).font(.system(size: 30)).foregroundStyle(Palette.gold)
                    .accessibilityHidden(true).frame(width: 38)
                VStack(alignment: .leading, spacing: 4) {
                    Text(snapshot.title).font(.system(.headline, design: .serif)).lineLimit(2)
                    Text(snapshot.detail).font(.caption).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
                Spacer(minLength: 4)
                if !stale, let moment = snapshot.momentDate, moment > now {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(snapshot.momentLabel ?? "Sky event").font(.caption2).foregroundStyle(Palette.gold)
                        Text(timerInterval: snapshot.capturedDate...moment, countsDown: true)
                            .font(.system(.title3, design: .rounded).monospacedDigit()).frame(minWidth: 64, alignment: .trailing)
                            .accessibilityLabel(Text("\(snapshot.momentLabel ?? "Event") countdown"))
                            .accessibilityValue(Text(moment, style: .time))
                    }
                } else if let date = snapshot.momentDate ?? snapshot.secondaryDate {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(snapshot.momentLabel ?? snapshot.secondaryLabel ?? "Sky event").font(.caption2).foregroundStyle(Palette.gold)
                        if snapshot.momentDate != nil { Text(date, style: .time).font(.subheadline).monospacedDigit() }
                        else { Text(date, format: .dateTime.month(.abbreviated).day()).font(.subheadline).monospacedDigit() }
                    }
                }
            }
            HStack(alignment: .firstTextBaseline) {
                Text(stale ? "Open Orbitara to refresh" : snapshot.status)
                    .font(.caption2).foregroundStyle(stale ? Palette.gold : .white.opacity(0.7)).lineLimit(2)
                Spacer(minLength: 8)
                HStack(spacing: 3) {
                    Text("Updated")
                    Text(snapshot.capturedDate, style: .time).monospacedDigit()
                }.font(.caption2).foregroundStyle(.white.opacity(0.65)).fixedSize()
            }
        }
        .padding(14).foregroundStyle(.white)
        .environment(\.timeZone, snapshot.timeZone)
        .accessibilityElement(children: .contain)
    }
}
