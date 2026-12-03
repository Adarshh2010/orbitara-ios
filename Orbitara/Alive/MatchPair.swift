import SwiftUI

/// The two of them: the reader's constellation, and an empty circle that becomes the other
/// person's once their birthday is chosen, with a gold thread drawn between (Android: MatchPair.kt).
/// The heights never change, so the form under it does not move.
struct MatchPair: View {
    let yourSign: String
    let theirSign: String?
    var yourName: String? = nil
    var theirName: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var thread = 0.0

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            person(sign: yourSign, name: yourName)
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.hairline).frame(width: 44, height: 0.8)
                Capsule().fill(Color.gold).frame(width: 44, height: 1.4).scaleEffect(x: thread, anchor: .leading)
            }
            .frame(width: 44, height: 132)
            ZStack {
                if let theirSign {
                    person(sign: theirSign, name: theirName)
                        .id(theirSign)
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.94)))
                } else {
                    VStack(spacing: 8) {
                        Circle().strokeBorder(Color.hairline, lineWidth: 1).frame(width: 92, height: 92).frame(height: 132)
                        Text("Them").textStyle(.ritual.size(18, lineHeight: 24)).foregroundStyle(.inkSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .timingCurve(0.16, 1, 0.3, 1, duration: 0.9), value: theirSign)
        }
        .onAppear { draw(theirSign) }
        .onChange(of: theirSign) { _, sign in draw(sign) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(theirSign.map { "You, \(yourSign), and them, \($0)" } ?? "You, \(yourSign)")
    }

    private func draw(_ sign: String?) {
        withAnimation(reduceMotion ? nil : .timingCurve(0.16, 1, 0.3, 1, duration: 1.6).delay(0.35)) { thread = sign == nil ? 0 : 1 }
    }

    private func person(sign: String, name: String?) -> some View {
        VStack(spacing: 8) {
            FeatureEngraving(name: sign.lowercased()).padding(4).frame(height: 132)
            VStack(spacing: 0) {
                if let name { Text(name).textStyle(.editorialTitle.size(21, lineHeight: 27)).foregroundStyle(.ink).lineLimit(1) }
                Text(sign).textStyle(.ritual.size(18, lineHeight: 24)).foregroundStyle(.inkSecondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
