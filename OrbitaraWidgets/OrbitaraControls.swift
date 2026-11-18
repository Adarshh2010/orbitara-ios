import AppIntents
import SwiftUI
import WidgetKit

// Control Center, the Lock Screen corners and the Action button (iOS 18): one tap into Ask,
// tonight's Moon or today's reading. Each opens one of the app's own orbitara:// links.

@available(iOS 18.0, *)
struct AskControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.orbitara.astrology.control.ask") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "orbitara://ask")!)) {
                Label("Ask Orbitara", systemImage: "bubble.left.and.text.bubble.right")
            }
        }
        .displayName("Ask Orbitara")
        .description("Ask a question about your chart.")
    }
}

@available(iOS 18.0, *)
struct MoonControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.orbitara.astrology.control.moon") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "orbitara://moon")!)) {
                Label("Moon Tonight", systemImage: "moon.stars")
            }
        }
        .displayName("Moon Tonight")
        .description("Tonight's Moon, its phase and its sign.")
    }
}

@available(iOS 18.0, *)
struct TodayControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.orbitara.astrology.control.today") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "orbitara://today")!)) {
                Label("Today", systemImage: "sun.max")
            }
        }
        .displayName("Today's Reading")
        .description("Your reading for today.")
    }
}
