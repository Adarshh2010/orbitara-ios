import SwiftUI

enum ExploreTool: String, Identifiable {
    case birthChart, year2027, numerology, compatibility, yourPerson, intimacy, palm, tarot, library, journal, orba, sound

    var id: String { rawValue }

    var featureKey: String? {
        switch self {
        case .year2027: "forecast2027"
        case .compatibility, .yourPerson: "compatibility"
        case .palm: "palmistry"
        case .tarot, .journal, .orba, .sound: rawValue
        case .birthChart, .numerology, .intimacy, .library: nil
        }
    }

    var isPro: Bool { self == .intimacy }

    var card: Card {
        switch self {
        case .birthChart: .init("Birth chart", "Your chart", "cassiopeia")
        case .year2027: .init("Your 2027", "Your year, month by month", "phoenix")
        case .numerology: .init("Numerology", "Your numbers from your name and birthday", "unicorn")
        case .compatibility: .init("Compatibility", "Love and friends", "hounds")
        // The Swan: the bird that keeps one mate (as on Android).
        case .yourPerson: .init("Your person", "The two of you, day by day", "cygnus")
        case .intimacy: .init("Intimacy", "How you love", "dove")
        case .palm: .init("Palm reading", "Your palm, traced", "hercules")
        case .tarot: .init("Tarot", "Draw a card", "draco")
        case .library: .init("Library", "Articles and guides", "argo")
        case .journal: .init("Journal", "Write it down", "pegasus")
        case .orba: .init("Orba", "Set down one thought", "dolphin")
        case .sound: .init("Sound", "A steady tone and a slow breath", "lyra")
        }
    }

    struct Card {
        let title: String
        let hint: String
        let figure: String

        init(_ title: String, _ hint: String, _ figure: String) {
            self.title = title
            self.hint = hint
            self.figure = figure
        }
    }

    var guide: Guide {
        switch self {
        case .birthChart:
            .init(
                summary: "See where the planets were when and where you were born.",
                context: "Your chart maps your rising sign, Moon, houses and planetary placements. The Western wheel and Vedic kundali use different zodiac frames.",
                instructions: "Open your chart and switch between the wheel and the kundali. Explore the placements to learn what they mean.",
                action: "Open your chart"
            )
        case .year2027:
            .init(
                summary: "Explore your 2027 forecast month by month.",
                context: "Your forecast reads planetary movements during the year against your birth chart.",
                instructions: "Open the report to see what it covers and find any saved readings.",
                action: "Open Your 2027"
            )
        case .numerology:
            .init(
                summary: "Explore the numbers associated with your name and birth date.",
                context: "Life Path looks at recurring choices, Soul Urge at what feels meaningful, and Destiny at how you contribute. Personal year and day readings explore shorter cycles.",
                instructions: "Open your numbers to read their traditional meanings or prepare a question in Ask.",
                action: "See my numbers"
            )
        case .compatibility:
            .init(
                summary: "Explore where you and someone else connect and where you approach things differently.",
                context: "Start with a comparison of your Sun signs. The result offers themes to reflect on together.",
                instructions: "Enter a name and birth date for this check. You can read about the match or open a preview of the full report.",
                action: "Open compatibility"
            )
        case .yourPerson:
            .init(
                summary: "Add the one person you keep asking about, once, and read the two of you together.",
                context: "Their birth date places their Sun, Venus and Mars; a birth time and place add their rising sign and exact Moon.",
                instructions: "Add their name and birthday. Love questions in Ask then read you both.",
                action: "Open Your person"
            )
        case .intimacy:
            .init(
                summary: "Use your birth chart to reflect on how you give and receive closeness.",
                context: "Astrologers often look to Venus, Mars, the Moon and the eighth house for themes of trust and connection.",
                instructions: "With Pro, open a starter question in Ask. You can edit it before sending.",
                action: "Review starter question"
            )
        case .palm:
            .init(
                summary: "Take a photo of your palm for a reading of its main lines.",
                context: "Palmistry is its own tradition. It interprets features such as the heart, head and life lines.",
                instructions: "Hold your palm flat in even light and make sure the lines are visible in the photo.",
                action: "Open palm reading"
            )
        case .tarot:
            .init(
                summary: "Draw a card for the day, or explore a three-card spread with Pro.",
                context: "Tarot uses images and symbols as prompts for reflection. Many cards also have traditional links to a planet or sign.",
                instructions: "Bring a question to mind, then open Tarot to choose a draw.",
                action: "Open Tarot"
            )
        case .library:
            .init(
                summary: "Browse articles and guides on astrology and related traditions.",
                context: "Read about a placement, explore a topic or follow a series at your own pace.",
                instructions: "Search for a subject or open an article and follow its related reads.",
                action: "Browse the library"
            )
        case .journal:
            .init(
                summary: "Make a little space to reflect on your day.",
                context: "Prompts give you a place to start when the page is blank.",
                instructions: "Pick a prompt or tap the compose button to start an entry.",
                action: "Open Journal"
            )
        case .orba:
            .init(
                summary: "Take a short breathing pause with quiet piano.",
                context: "Orba gives you a moment to set down one thought and bring your attention back to your breath.",
                instructions: "Write what’s on your mind, tap Begin and breathe along.",
                action: "Open Orba"
            )
        case .sound:
            .init(
                summary: "Listen to a steady tone while you rest or focus.",
                context: "Sound offers tones and drones you can use as a listening practice.",
                instructions: "Choose a tone and start at a comfortable volume.",
                action: "Open Sound"
            )
        }
    }

    struct Guide {
        let summary: String
        let context: String
        let instructions: String
        let action: String
    }
}

struct ExploreFeatureGuide: View {
    let tool: ExploreTool
    let canOpen: Bool
    let hasPro: Bool
    let onOpen: () -> Void
    let onClose: () -> Void

    var body: some View {
        let guide = tool.guide
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    FeatureEngraving(name: tool.card.figure)
                        .frame(height: 112)
                        .frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tool.card.title)
                            .textStyle(.heroHeadline)
                            .accessibilityAddTraits(.isHeader)
                        Text(guide.summary).textStyle(.todayBody)
                    }
                    Hairline()
                    section("What to know", guide.context)
                    section("How to use it", guide.instructions)
                    if canOpen {
                        PrimaryPill(tool.isPro && !hasPro ? "See Pro options" : guide.action, action: onOpen)
                    } else {
                        Text("This feature is taking a short pause.")
                            .textStyle(.todayBody)
                            .foregroundStyle(.inkSecondary)
                    }
                }
                .frame(maxWidth: 520, alignment: .leading)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .foregroundStyle(.ink)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle("Feature guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: onClose) }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func section(_ title: String, _ content: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .textStyle(.editorialTitle.size(22, lineHeight: 27))
                .accessibilityAddTraits(.isHeader)
            Text(content)
                .textStyle(.todayBody)
                .foregroundStyle(.inkSecondary)
        }
    }
}
