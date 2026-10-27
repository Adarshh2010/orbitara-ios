import ActivityKit
import SwiftUI
import WidgetKit

struct SkyLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SkyActivityAttributes.self) { context in
            SkyActivityCard(snapshot: context.state, stale: context.isStale)
                .activityBackgroundTint(Palette.night)
                .activitySystemActionForegroundColor(Palette.paper)
                .widgetURL(context.state.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.symbol).font(.title2).foregroundStyle(Palette.gold).accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.isStale { Image(systemName: "arrow.clockwise").accessibilityLabel("Open Orbitara to refresh") }
                    else if let moment = context.state.momentDate, moment > .now {
                        Text(timerInterval: context.state.capturedDate...moment, countsDown: true)
                            .font(.headline.monospacedDigit()).frame(maxWidth: 100)
                    } else if let percent = context.state.percent {
                        Text("\(percent)% lit").font(.headline.monospacedDigit())
                    } else { Text("Orbitara").font(.caption) }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(context.state.title).font(.system(.headline, design: .serif)).lineLimit(2)
                        Text(context.isStale ? "Open Orbitara to refresh" : context.state.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        HStack(spacing: 4) {
                            Text("Updated")
                            Text(context.state.capturedDate, style: .time)
                        }.font(.caption2).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.timeZone, context.state.timeZone)
                }
            } compactLeading: {
                Image(systemName: context.state.symbol).foregroundStyle(Palette.gold)
            } compactTrailing: {
                if context.isStale {
                    Image(systemName: "arrow.clockwise").accessibilityLabel("Open Orbitara to refresh")
                } else if let moment = context.state.momentDate, moment > .now {
                    Text(timerInterval: context.state.capturedDate...moment, countsDown: true)
                        .monospacedDigit().frame(width: 58)
                } else if let percent = context.state.percent {
                    Text("\(percent)%").monospacedDigit()
                } else { Image(systemName: "sparkles") }
            } minimal: {
                Image(systemName: context.isStale ? "arrow.clockwise" : context.state.symbol).foregroundStyle(Palette.gold)
            }
            .widgetURL(context.state.url)
            .keylineTint(Palette.gold)
        }
    }
}
