import SwiftUI

/// Shared entry point for the source note beneath a reading or chart.
struct ObservatorySignature: View {
    enum Surface { case today, birthChart }

    let surface: Surface
    let calculation: ChartSnapshot.Calculation?
    var chartNote: String? = nil

    @State private var showsMethod = false

    var body: some View {
        Button {
            showsMethod = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(surface == .today ? "The mathematics behind the reading" : "How your chart was calculated")
                        .textStyle(.ritual.size(17, lineHeight: 22))
                        .foregroundStyle(.ink)
                    Text("NASA/JPL orbits · Yale Bright Star Catalogue")
                        .textStyle(.todayCaption)
                        .foregroundStyle(.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.inkMuted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.orbitaraRowPress)
        .accessibilityHint("Opens the calculation method")
        .sheet(isPresented: $showsMethod) {
            CalculationMethodSheet(surface: surface, calculation: calculation, chartNote: chartNote)
        }
        .onChange(of: ProfileStore.shared.lease) { showsMethod = false }
    }
}

private struct CalculationMethodSheet: View {
    let surface: ObservatorySignature.Surface
    let calculation: ChartSnapshot.Calculation?
    let chartNote: String?
    @Environment(\.dismiss) private var dismiss

    private static let credits = [
        "The Moon: NASA’s Scientific Visualization Studio. Public domain.",
        "Planet surface maps: Solar System Scope (solarsystemscope.com/textures), based on NASA imagery, resized. Licensed under CC BY 4.0.",
        "Space photographs. Cosmic Cliffs: NASA, ESA, CSA, STScI. Whirlpool Galaxy and Horsehead Nebula: NASA, ESA and the Hubble Heritage Team (STScI/AURA). Earthset: NASA. 2017 solar eclipse: NASA/Carla Thomas. Cropped and toned. NASA does not endorse Orbitara.",
        "Palm engraving: F. H. van Houe, 1600s, from a book of palmistry, via DPLA and Wikimedia Commons. Ink lifted from the page. Public domain.",
        "Tarot cards: Pamela Colman Smith, 1909, via Wikimedia Commons, toned to ink and paper. Six cards lightly retouched. Public domain.",
    ]
    private static let orbitalSource = URL(string: "https://ssd.jpl.nasa.gov/planets/approx_pos.html")!

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Eyebrow("The method")
                        Text("The mathematics of your sky")
                            .textStyle(.heroHeadline.size(36, lineHeight: 42))
                            .foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                    }
                    if let calculation { provenance(calculation) }
                    chapter("01", "The orbital data",
                        "Orbitara uses published JPL orbital elements and astronomical formulas to estimate positions. The Sun and Moon use their own formulas.")
                    chapter("02", "The calculation",
                        "The engine works out how the planets look from Earth. Western charts use the tropical zodiac. Vedic charts use the sidereal zodiac with the Lahiri adjustment.")
                    chapter("03", "The stars",
                        "Every star you see in Orbitara is a real one, from the Yale Bright Star Catalogue: the roughly nine thousand stars bright enough to see with the naked eye, each at its catalogued position and drawn by its true brightness. The constellation figures are Johannes Hevelius's, engraved in 1690.")
                    chapter("04", surface == .today ? "Today's reading" : "Your birth chart",
                        surface == .today
                            ? "Your Sun, Moon or Rising selection determines which sign you read for. Everyone who chooses that sign gets the same daily reading. The birth chart is a separate calculation from your birth details."
                            : "Your birth details place the chart at the time and place you were born. The calculation gives the positions. The reading interprets those positions through astrology.")
                    VStack(alignment: .leading, spacing: 10) {
                        Hairline()
                        Eyebrow("Common questions")
                        Text("What did Orbitarians say before launch?")
                            .textStyle(.todayBody.weight(.semibold)).foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text("In our private beta in November 2026, every tester said Orbitara Pro is worth it, and they told us they came away clearer about their lives and less confused about what to do next.")
                            .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Hairline()
                        Eyebrow("Image credits")
                        ForEach(Self.credits, id: \.self) { Text($0).textStyle(.todayCaption).foregroundStyle(.inkSecondary) }
                        Link("Planet maps licence (CC BY 4.0)", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                            .textStyle(.todayCaption.weight(.semibold)).frame(minHeight: 44)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Eyebrow("Available offline")
                        Text("Sky positions, birth chart calculations and saved readings are available offline. Looking up a new birth place and asking a new question can require a connection.")
                            .textStyle(.todayCaption)
                            .foregroundStyle(.inkSecondary)
                        Link(destination: Self.orbitalSource) {
                            Label("JPL’s approximate planetary positions", systemImage: "arrow.up.right")
                                .textStyle(.todayCaption.weight(.semibold))
                                .frame(minHeight: 44)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 580, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle("Calculation method")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .tint(.gold)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func provenance(_ calculation: ChartSnapshot.Calculation) -> some View {
        let source = switch calculation.origin {
        case "local": "Calculated on this iPhone"
        case "ephemeris": "Ephemeris calculation"
        default: "Saved chart"
        }
        let frame = switch calculation.referenceFrame {
        case "tropical": "Western · tropical"
        case "sidereal_lahiri": "Vedic · sidereal · Lahiri"
        default: "Chart reference frame unavailable"
        }
        return VStack(alignment: .leading, spacing: 6) {
            Eyebrow("Your birth chart")
            Text(source).textStyle(.todayBody.weight(.semibold)).foregroundStyle(.ink)
            Text(frame).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            if let date = calculation.calculatedAt {
                Text(date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute()))
                    .textStyle(.todayCaption)
                    .foregroundStyle(.inkSecondary)
            }
            if let chartNote {
                Text(chartNote).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func chapter(_ number: String, _ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Hairline()
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Eyebrow(number).accessibilityHidden(true)
                Text(title).textStyle(.editorialTitle.size(25, lineHeight: 30))
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(body).textStyle(.todayBody).foregroundStyle(.inkSecondary)
        }
    }
}
