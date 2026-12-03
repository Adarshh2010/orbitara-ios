import SwiftUI

// Ports of the Android Today primitives (ui/home/today/TodayDesign.kt). Every screen builds from
// these. Colours are asset tokens (light and dark), never literals.

/// The one surface Home is built from: 28pt continuous corners, a hairline edge, one flat fill,
/// and depth only on light paper. No gradient fill and no glow.
struct TodayCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(padding: CGFloat = 22, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.todayCard, in: shape)
        .overlay(shape.strokeBorder(Color.hairline, lineWidth: 0.8))
        .shadow(color: .cardShadow, radius: 10, x: 0, y: 6)
    }
}

/// Gold tracked caps above a section (Android: TodayEyebrow).
struct Eyebrow: View {
    private let text: String
    private let color: Color

    init(_ text: String, color: Color = .gold) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .textStyle(.eyebrow)
            .foregroundStyle(color)
    }
}

/// The thin rule between rows (Android: TodayHairline).
struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(.hairline)
            .frame(height: 0.8)
            .frame(maxWidth: .infinity)
    }
}

/// The filled action (Android: TodayPrimaryPill): ivory on night, ink on parchment.
struct PrimaryPill: View {
    private let title: String
    private let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .textStyle(.todayBody.size(15).weight(.semibold))
                .foregroundStyle(.primaryInk)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(.primaryFill, in: Capsule())
        }
        .buttonStyle(.orbitaraPress)
    }
}

/// A choice set as words on the page with one gold rule that slides under the chosen one
/// (Android: TodayWordTabs). Used where the reader switches between views of the same thing.
struct WordTabs: View {
    struct Item: Identifiable {
        let id: String
        let label: String
        var enabled = true
        var spoken: String?
    }

    let items: [Item]
    let selected: String
    let onSelect: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let index = CGFloat(items.firstIndex { $0.id == selected } ?? 0)
        HStack(spacing: 0) {
            ForEach(items) { item in
                let chosen = item.id == selected
                Button { if !chosen { onSelect(item.id) } } label: {
                    Text(item.label)
                        .textStyle(.editorialTitle)
                        .lineLimit(1)
                        .foregroundStyle(chosen ? Color.ink : Color.inkSecondary)
                        .opacity(item.enabled ? 1 : 0.45)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!item.enabled)
                .accessibilityLabel(item.spoken ?? item.label)
                .accessibilityAddTraits(chosen ? [.isSelected] : [])
            }
        }
        .overlay(alignment: .bottom) { Hairline() }
        .overlay(alignment: .bottomLeading) {
            GeometryReader { geo in
                let width = geo.size.width / CGFloat(max(items.count, 1))
                Rectangle().fill(Color.gold)
                    .frame(width: width, height: 1.6)
                    .offset(x: width * index, y: geo.size.height - 1.6)
                    .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 1), value: index)
            }
            .allowsHitTesting(false)
        }
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// How a tab ends: the Orbitara mark and at most two quiet lines (Android: TodayColophon and
/// PageEndMark), so no page runs out into empty canvas.
struct PageEnd: View {
    var title: String?
    var line: String?

    var body: some View {
        VStack(spacing: 0) {
            Image("OrbitaraLogo").renderingMode(.template).resizable().scaledToFit()
                .frame(width: 24, height: 24).foregroundStyle(Color.inkMuted.opacity(0.7))
                .accessibilityHidden(true)
            if let title {
                Text(title).textStyle(.ritual).foregroundStyle(.ink).multilineTextAlignment(.center)
                    .padding(.top, 16).accessibilityAddTraits(.isHeader)
            }
            if let line {
                Text(line).textStyle(.todayCaption).foregroundStyle(.inkMuted).multilineTextAlignment(.center)
                    .padding(.top, title == nil ? 10 : 6)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
