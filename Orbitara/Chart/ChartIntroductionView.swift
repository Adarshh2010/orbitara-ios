import OrbitaraCore
import SwiftUI

struct ChartIntroductionView: View {
    let pages: [ChartSnapshot.IntroPage]
    let note: String?
    let start: Int
    let canReadMore: Bool
    /// Their Moon on the night they were born, shown on the Moon page.
    var birthMoon: BirthMoon? = nil
    var birthStar: BirthStars.Star? = nil
    let onDone: () -> Void
    let onReadMore: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0

    var body: some View {
        TabView(selection: $page) {
            ForEach(Array(pages.enumerated()), id: \.element.id) { index, reading in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        EngravedSky(plate: SkyPlate.forSign(reading.sign), placement: .vignette, intensity: 0.95, grain: false)
                            .frame(height: 210).clipped().accessibilityHidden(true)
                        Eyebrow("\(reading.point) · \(reading.meaning)")
                        Text(reading.sign).textStyle(.ritual.size(40, lineHeight: 44))
                            .foregroundStyle(.ink).padding(.top, 6)
                        if let note { Text(note).textStyle(.todayCaption).foregroundStyle(.inkMuted).padding(.top, 8) }
                        Text(reading.line).textStyle(.ritual.size(22, lineHeight: 29)).foregroundStyle(.ink).padding(.top, 10)
                        if reading.point.caseInsensitiveCompare("Moon") == .orderedSame, let birthMoon { BirthMoonRow(moon: birthMoon) }
                        if reading.point.caseInsensitiveCompare("Moon") == .orderedSame, let birthStar {
                            BirthStarReading(star: birthStar, rule: birthMoon == nil).padding(.top, 20)
                        }
                        Text(reading.body).textStyle(.todayReading.size(16, lineHeight: 25))
                            .foregroundStyle(.inkSecondary).padding(.top, 16)
                        Eyebrow("In real life").padding(.top, 26)
                        Hairline().padding(.top, 10)
                        ForEach(reading.moments, id: \.self) { moment in
                            Text(moment).textStyle(.todayBody.size(15, lineHeight: 22)).foregroundStyle(.ink).padding(.vertical, 13)
                            Hairline()
                        }
                        ChartReadableLink(id: reading.readable).padding(.top, 8)
                    }.padding(.horizontal, 24).padding(.bottom, 20).frame(maxWidth: 640).frame(maxWidth: .infinity)
                }.tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("Your big three").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                let last = page >= pages.count - 1
                PrimaryPill(last ? "See your whole chart" : "Your \(pages[page + 1].point)") {
                    if last { onDone() }
                    else { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { page += 1 } }
                }
                if last, canReadMore {
                    Button("Read more about you", action: onReadMore).textStyle(.todayCaption)
                        .foregroundStyle(.gold).frame(minHeight: 48)
                }
                if last {
                    NavigationLink("Make it my wallpaper", value: ChartReaderRoute.studio(.wallpaper))
                        .textStyle(.todayCaption).foregroundStyle(.gold).frame(minHeight: 44)
                }
            }.padding(.horizontal, 24).padding(.bottom, 8).background(Color.canvas)
        }
        .onAppear { page = min(max(start, 0), max(0, pages.count - 1)) }
    }
}
