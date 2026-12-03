import OrbitaraCore
import SwiftUI

/// Tonight's Moon, degrees past new.
enum TonightMoon {
    static var angle: Double {
        Sky.shared.moon(latitude: 0, longitude: 0, zoneId: TimeZone.current.identifier,
            epochMs: Int64(Date().timeIntervalSince1970 * 1000), placeLabel: "").elongationDeg
    }
}

/// Whether there is a real globe or Moon to show for a name.
func hasSkyBody(_ id: String?) -> Bool {
    guard let id else { return false }
    return id == "moon" || PlanetMap.globes.contains(id)
}

/// The Moon or a planet, large and centred, at the head of a page about it (Android: SkyBody.kt).
/// [moonAngle] is the Moon's degrees past new; tonight's when it is not given.
struct SkyBodyPicture: View {
    let id: String
    var moonAngle: Double? = nil
    /// Extra turn, in revolutions, while a page is being swiped.
    var nudge = 0.0

    var body: some View {
        Group {
            if id == "moon" { PlayfulMoon(rest: moonAngle ?? TonightMoon.angle) }
            else { PlanetGlobe(id: id, size: id == "saturn" ? 380 : 220, playful: true, nudge: nudge) }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 248)
    }
}

/// A tap runs the Moon through one whole month and leaves it where it was.
private struct PlayfulMoon: View {
    let rest: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var month = 0.0
    @State private var running = false
    @State private var taps = 0

    var body: some View {
        MoonFilm(elongation: rest + month * 360, size: 220)
            .contentShape(Circle())
            .onTapGesture {
                guard !reduceMotion, !running else { return }
                running = true
                taps += 1
                withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 6.5)) { month = 1 } completion: {
                    var still = Transaction()
                    still.disablesAnimations = true
                    withTransaction(still) { month = 0 }
                    running = false
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: taps)
    }
}

/// The star the Moon stood in when the reader was born (Android: BirthStarReading).
struct BirthStarReading: View {
    let star: BirthStars.Star
    var rule = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if rule { Hairline().padding(.bottom, 20) }
            Eyebrow("Your birth star")
            Text(star.name).textStyle(.heroHeadline.size(24, lineHeight: 30)).foregroundStyle(.ink).padding(.top, 6)
            Text("Its symbol is \(star.symbol). Its deity: \(star.deity).")
                .textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 4)
            Text(star.you).textStyle(.todayReading).foregroundStyle(.ink).padding(.top, 12)
            Text("Watch for").textStyle(.todayCaption).foregroundStyle(.inkMuted).padding(.top, 16)
            Text(star.watch).textStyle(.todayReading.size(16, lineHeight: 24)).foregroundStyle(.ink).padding(.top, 3)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The same body, small, beside a line about it. Check [hasSkyBody] first.
struct SkyThumb: View {
    let id: String
    let size: CGFloat
    var moonAngle: Double? = nil
    var still = false

    var body: some View {
        Group {
            if id == "moon" { MoonFilm(elongation: moonAngle ?? TonightMoon.angle, size: size) }
            else { PlanetGlobe(id: id, size: id == "saturn" ? size * 1.45 : size, turnSeconds: still ? nil : 40) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The Moon as it looked when someone was born (Android: BirthMoon.kt).
struct BirthMoon: Equatable, Hashable {
    let angle: Double
    let phase: String
    let percent: Int

    /// From the Sun and Moon of a chart.
    init?(sun: Double?, moon: Double?) {
        guard let sun, let moon, sun.isFinite, moon.isFinite, sun != 0, moon != 0 else { return nil }
        let turned = (moon - sun).truncatingRemainder(dividingBy: 360)
        self.init(angle: turned < 0 ? turned + 360 : turned)
    }

    /// From the date alone, at noon: right to within a few hours of the Moon's slow change.
    init?(year: Int, month: Int, day: Int) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else { return nil }
        let sky = Sky.shared.moon(latitude: 0, longitude: 0, zoneId: "UTC", epochMs: Int64(noon.timeIntervalSince1970 * 1000), placeLabel: "")
        self.init(angle: sky.elongationDeg)
    }

    private init(angle: Double) {
        self.angle = angle
        let name = LocalMoon.shared.phaseNameFor(elongationDeg: angle).lowercased()
        phase = name.prefix(1).uppercased() + name.dropFirst()
        percent = Int(((1 - cos(angle * .pi / 180)) / 2 * 100).rounded())
    }

    init?(chart: CastChart?) {
        guard let chart else { return nil }
        self.init(sun: chart.bodies.first { $0.name == "Sun" }?.longitude, moon: chart.bodies.first { $0.name == "Moon" }?.longitude)
    }
}

/// The Moon of the reader's first night, on the Moon page of their Big Three.
struct BirthMoonRow: View {
    let moon: BirthMoon

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 20) {
                ArrivingMoon(angle: moon.angle, size: 76, seconds: 3.2)
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow("The Moon when you were born", color: .inkMuted)
                    Text(moon.phase).textStyle(.editorialTitle.size(24, lineHeight: 30)).foregroundStyle(.ink).padding(.top, 6)
                    Text("\(moon.percent)% lit").textStyle(.todayCaption.size(15)).foregroundStyle(.inkSecondary)
                    ShareCardButton(input: ShareCardInput(kind: .birthMoon, title: moon.phase, current: moon.percent, moonAngles: [moon.angle]),
                                    title: "Share your Moon", asWord: true, wordColor: .gold)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 18)
            Hairline()
        }
        .padding(.top, 26)
    }
}

/// The Moons two people were born under, side by side (Android: TwoMoons.kt).
struct TwoMoons: View {
    let yourName: String
    let theirName: String
    let yours: BirthMoon
    let theirs: BirthMoon

    var body: some View {
        VStack(spacing: 0) {
            Eyebrow("The Moons you were born under").multilineTextAlignment(.center)
            HStack(alignment: .top, spacing: 16) {
                column(yourName, yours)
                column(theirName, theirs)
            }
            .padding(.top, 20)
            ShareCardButton(input: ShareCardInput(kind: .twoMoons, name: yourName, partner: theirName, title: yours.phase, body: theirs.phase,
                                                  moonAngles: [yours.angle, theirs.angle]),
                            title: "Share your Moons", asWord: true, wordColor: .gold)
                .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }

    private func column(_ name: String, _ moon: BirthMoon) -> some View {
        VStack(spacing: 0) {
            ArrivingMoon(angle: moon.angle, size: 116, seconds: 3.4)
            Text(name).textStyle(.editorialTitle.size(21, lineHeight: 26)).foregroundStyle(.ink).padding(.top, 14)
            Text(moon.phase).textStyle(.ritual.size(18, lineHeight: 24)).foregroundStyle(.inkSecondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
