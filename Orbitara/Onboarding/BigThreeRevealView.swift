import OrbitaraCore
import SwiftUI

/// The Big Three, read as one story in three chapters: Rising, Moon, Sun (Android:
/// data/BigThreeReading.kt). Every sign and degree is the cast chart's; every sentence comes from
/// Orbitara's own libraries (SignReadings and PlacementInterpretations in the shared core, and
/// BigThreeDepth).
struct BigThreeReading {
    struct Section: Hashable {
        let heading: String
        var body = ""
        var bullets: [String] = []
    }

    struct Chapter {
        let point: RevealPoint
        let role: String
        let sign: String?
        let degree: String?
        let mechanism: String
        let lead: String
        let summary: String
        let details: [Section]
        let notes: [String]
    }

    /// Degrees from a sign edge inside which a 10-minute birth-time change can move the Rising sign.
    static let risingEdgeDeg = 2.0
    /// Largest distance the Moon covers in half a day.
    private static let moonHalfDayDeg = 7.7

    let chapters: [Chapter]

    init(facts: ChartRevealFacts) {
        chapters = RevealPoint.allCases.map { Self.chapter(facts, $0) }
    }

    private static func role(_ point: RevealPoint) -> String {
        switch point {
        case .rising: "How you come across in a room"
        case .moon: "What feels private, inward"
        case .sun: "Your core drive"
        }
    }

    private static func mechanism(_ f: ChartRevealFacts, _ point: RevealPoint) -> String {
        let place = f.placeShort.isEmpty ? "your birthplace" : f.placeShort
        switch point {
        case .rising: return f.timeLabel.map { "The sign rising in the east at \($0) over \(place)." } ?? "The sign rising in the east at the minute you were born."
        case .moon: return f.timeLabel.map { "Where the Moon stood on the Sun’s path at \($0)." } ?? "Where the Moon stood on the Sun’s path at noon on \(f.dateLabel)."
        case .sun: return "The Sun’s place on its yearly path on \(f.dateLabel)."
        }
    }

    /// Secondary detail, never the headline: the sidereal sign and why it can differ.
    private static func siderealNote(_ f: ChartRevealFacts, _ point: RevealPoint, _ p: RevealPlacement) -> String? {
        guard let western = p.westernSign, let vedic = p.vedicSign else { return nil }
        let gap = f.ayanamsa.map { "\(ChartMath.fixed($0, 1))°" } ?? "about 24°"
        let why = "Vedic astrology measures the zodiac from the stars rather than the seasons; for your birth date the two sit \(gap) apart."
        return western != vedic ? "Western \(point.label): \(western) · Vedic \(point.label): \(vedic). \(why)" : "\(why) Your \(point.label) is \(western) in both."
    }

    private static func chapter(_ f: ChartRevealFacts, _ point: RevealPoint) -> Chapter {
        guard let p = f.placement(point), point != .rising || f.knownTime else {
            return Chapter(point: point, role: role(point), sign: nil, degree: nil, mechanism: mechanism(f, point),
                           lead: point == .rising ? "Your Rising sign needs a birth time." : "This placement isn’t available yet.",
                           summary: point == .rising
                               ? "The rising sign changes about every two hours, so a date alone can’t name it. Add your birth time in Profile and it will be calculated from your horizon."
                               : "You can come back to it from Profile once your chart is cast.",
                           details: [], notes: [])
        }
        let sign = p.sign
        let signPoint: SignReadings.Point = switch point {
        case .rising: .rising
        case .moon: .moon
        case .sun: .sun
        }
        let reading = SignReadings.shared.of(point: signPoint, sign: sign)
        let depth = BigThreeDepth.of(point, sign: sign)
        let library: PlacementInterpretations.Reading? = switch point {
        case .sun: PlacementInterpretations.shared.sun(sign: sign)
        case .moon: PlacementInterpretations.shared.moon(sign: sign)
        case .rising: nil
        }
        var details: [Section] = []
        if let inLife = reading?.inLife, !inLife.isEmpty { details.append(Section(heading: "Where you might notice it", bullets: inLife)) }
        if let depth {
            details += [Section(heading: "Strengths", body: depth.strengths), Section(heading: "Blind spots", body: depth.blindSpot),
                        Section(heading: "In love", body: depth.inLove), Section(heading: "At work", body: depth.atWork)]
        }
        if let library { details.append(Section(heading: "What it needs", body: library.need)) }
        if let practice = library?.whatHelps ?? depth?.practice { details.append(Section(heading: "A practice", body: practice)) }
        if let note = siderealNote(f, point, p) { details.append(Section(heading: "The Vedic zodiac", body: note)) }

        var notes: [String] = []
        if point == .rising, ChartMath.distanceToSignEdge(p.longitude) < risingEdgeDeg {
            notes.append("Close to a sign edge. A 10-minute birth-time difference would change this.")
        }
        if point == .moon, !f.knownTime {
            if ChartMath.distanceToSignEdge(p.longitude) < moonHalfDayDeg {
                let neighbour = ChartMath.signs[(p.signIndex + (ChartMath.degreeInSign(p.longitude) < 15 ? 11 : 1)) % 12]
                notes.append("Cast for noon. The Moon moves about 13° a day, so your birth time could make this \(neighbour).")
            } else {
                notes.append("Cast for noon. The Moon stays in \(sign) for any time on that day.")
            }
        }
        return Chapter(point: point, role: role(point), sign: sign, degree: p.degreeLabel, mechanism: mechanism(f, point),
                       lead: reading?.line ?? library?.essence ?? "", summary: reading?.body ?? library?.inDailyLife ?? "",
                       details: details, notes: notes)
    }
}

/// The Big Three page (Android: ui/onboarding/BigThreeRevealView.kt): the film's resolved ring as
/// an emblem, the birth inputs line, and the three chapters, each opening into its longer read.
struct BigThreeRevealView: View {
    let facts: ChartRevealFacts
    let onComplete: () -> Void
    /// After the three, one placement for what the reader said is on their mind, before anything is sold.
    var focusLine: ReaderFocus.Line? = nil

    private var reading: BigThreeReading { BigThreeReading(facts: facts) }

    var body: some View {
        VStack(spacing: 0) {
            RevealTopBar { EmptyView() }
            Canvas { ctx, size in
                RevealInputs.draw(ctx, facts: facts, band: CGRect(origin: .zero, size: size))
            }
            .frame(height: 40)
            .padding(.horizontal, 24)
            .accessibilityElement()
            .accessibilityLabel([facts.dateLabel, facts.timeLabel ?? "time unknown", facts.coordinatesLabel ?? facts.placeShort].joined(separator: ", "))
            Rectangle().fill(Color.gold).frame(height: 1.1).padding(.horizontal, 24).padding(.vertical, 5.5)

            ScrollView {
                VStack(spacing: 0) {
                    Canvas { ctx, size in
                        RevealPainter.drawResolvedRing(ctx, center: CGPoint(x: size.width / 2, y: size.height / 2),
                                                       radius: min(size.width, size.height) / 2 * revealRingFactor, facts: facts, markerRadius: 2.6)
                    }
                    .frame(width: 104, height: 104)
                    .padding(.top, 14)
                    .accessibilityHidden(true)

                    Text("Your Big Three")
                        .font(OrbitaraFont.serif(36))
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 14)
                    Text("How you arrive, what you keep to yourself, and what drives you. Read them in that order.")
                        .font(OrbitaraFont.sans(15))
                        .foregroundStyle(Color.inkSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(5)
                        .padding(.horizontal, 32)
                        .padding(.top, 8)

                    ForEach(Array(reading.chapters.enumerated()), id: \.offset) { index, chapter in
                        if index > 0 {
                            Rectangle().fill(Color.separator).frame(height: 0.7).padding(.horizontal, 24).padding(.vertical, 28)
                        }
                        BigThreeChapterView(chapter: chapter, index: index)
                    }
                    .padding(.top, 28)

                    if let focusLine {
                        Rectangle().fill(Color.separator).frame(height: 0.7).padding(.horizontal, 24).padding(.vertical, 28)
                        FocusPlacementView(line: focusLine)
                    }

                    Spacer(minLength: 28)
                }
            }
            .scrollIndicators(.hidden)

            ContinueButton(action: onComplete)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
        }
        .background(Color.canvas.ignoresSafeArea())
    }
}

/// One placement for the reader's chosen topic, in the chapters' own type.
private struct FocusPlacementView: View {
    let line: ReaderFocus.Line

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("ON YOUR MIND · \(line.topic.label.uppercased())")
                .font(OrbitaraFont.sans(11)).tracking(1.6)
                .foregroundStyle(Color.gold)
                .accessibilityAddTraits(.isHeader)
            Text(line.placement).font(OrbitaraFont.serif(34)).foregroundStyle(Color.ink)
                .padding(.top, 12)
            Text(line.lead).font(OrbitaraFont.serif(23)).foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            Text(line.body).textStyle(.todayReading).foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
    }
}

private struct BigThreeChapterView: View {
    let chapter: BigThreeReading.Chapter
    let index: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(["I", "II", "III"][min(index, 2)])   \(chapter.point.label.uppercased())")
                .font(OrbitaraFont.sans(11)).tracking(1.6)
                .foregroundStyle(Color.gold)
                .accessibilityAddTraits(.isHeader)
            Text(chapter.role)
                .font(OrbitaraFont.sans(15))
                .foregroundStyle(Color.inkSecondary)
                .padding(.top, 4)
            if let sign = chapter.sign {
                HStack(alignment: .lastTextBaseline) {
                    Text(sign).font(OrbitaraFont.serif(44)).foregroundStyle(Color.ink)
                    Spacer()
                    if let degree = chapter.degree {
                        Text(degree).font(OrbitaraFont.sans(15).monospacedDigit()).foregroundStyle(Color.inkSecondary)
                    }
                }
                .padding(.top, 12)
            } else {
                Text("Not yet known").font(OrbitaraFont.serif(34)).foregroundStyle(Color.inkSecondary).padding(.top, 12)
            }
            Text(chapter.mechanism)
                .font(OrbitaraFont.sans(14))
                .foregroundStyle(Color.inkSecondary)
                .padding(.top, 4)
            Text(chapter.lead)
                .font(OrbitaraFont.serif(23))
                .foregroundStyle(Color.ink)
                .padding(.top, 16)
            if !chapter.summary.isEmpty {
                Text(chapter.summary)
                    .textStyle(.todayReading)
                    .foregroundStyle(Color.ink)
                    .padding(.top, 10)
            }
            ForEach(chapter.notes, id: \.self) { note in
                HStack(alignment: .top, spacing: 10) {
                    Rectangle().fill(Color.gold).frame(width: 2, height: 14).padding(.top, 4)
                    Text(note).font(OrbitaraFont.sans(14)).foregroundStyle(Color.inkSecondary)
                }
                .padding(.top, 12)
            }
            if !chapter.details.isEmpty {
                Button(expanded ? "Show less" : "Read more about your \(chapter.point.label)") {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { expanded.toggle() }
                }
                .font(OrbitaraFont.sans(15))
                .foregroundStyle(Color.gold)
                .frame(minHeight: 48)
                .padding(.top, 6)
                if expanded {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(chapter.details, id: \.self) { section in
                            Text(section.heading.uppercased())
                                .font(OrbitaraFont.sans(11)).tracking(1.3)
                                .foregroundStyle(Color.gold)
                                .padding(.top, 16)
                            if !section.body.isEmpty {
                                Text(section.body).textStyle(.todayReading).foregroundStyle(Color.ink).padding(.top, 6)
                            }
                            ForEach(section.bullets, id: \.self) { bullet in
                                HStack(alignment: .top, spacing: 10) {
                                    Text("—").foregroundStyle(Color.gold)
                                    Text(bullet).foregroundStyle(Color.ink)
                                }
                                .textStyle(.todayBody)
                                .padding(.top, 6)
                            }
                        }
                        Button("Show less") {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { expanded = false }
                        }
                        .font(OrbitaraFont.sans(15))
                        .foregroundStyle(Color.gold)
                        .frame(minHeight: 48)
                        .padding(.top, 10)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
    }
}
