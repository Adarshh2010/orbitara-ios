import SwiftUI

struct TodayPersonCard: View {
    let yourSign: String
    let onAsk: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var checked: ProfileSessionLease?
    @State private var failed: ProfileSessionLease?
    @State private var editor: ProfileSessionLease?

    var body: some View {
        let lease = ProfileStore.shared.lease
        let person = YourPersonStore.shared.current
        let canAdd = !AuthService.shared.isSignedIn || checked == lease
        let checking = person == nil && !canAdd && failed != lease
        let retry = person == nil && !canAdd && failed == lease
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))
        let headline = person.map { "You & \($0.name)" } ?? "Someone on your mind?"
        let caption = if let person {
            "\(yourSign) and \(person.sign) · ask about you two"
        } else if checking {
            "Checking your saved person…"
        } else if retry {
            "Couldn't check your saved person. Try again."
        } else {
            "Add their birthday to ask about the two of you"
        }

        Button {
            guard ProfileStore.shared.isCurrent(lease) else { return }
            if let person = YourPersonStore.shared.current {
                onAsk(person.askQuestion)
            } else if canAdd {
                editor = lease
            } else if retry {
                failed = nil
                Task { await refresh(expected: lease) }
            }
        } label: {
            layout {
                ZStack(alignment: .leading) {
                    seal(person?.sign).offset(x: 22)
                    seal(yourSign)
                }
                .frame(width: 58, height: 36, alignment: .leading)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(headline).textStyle(.editorialTitle.size(21, lineHeight: 25)).foregroundStyle(.ink)
                    Text(caption).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize {
                    Image(systemName: person != nil ? "chevron.right" : retry ? "arrow.clockwise" : "plus")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.inkMuted)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(Color.cardElevated, in: shape)
            .overlay(shape.strokeBorder(Color.hairline, lineWidth: 0.8))
            .contentShape(shape)
        }
        .buttonStyle(.orbitaraRowPress)
        .disabled(checking)
        .accessibilityHint(person == nil ? "" : "Opens a draft in Ask")
        .task(id: lease) { await refresh(expected: lease) }
        .onChange(of: lease) { editor = nil }
        .sheet(isPresented: Binding(get: { editor != nil }, set: { if !$0 { editor = nil } })) {
            if editor == ProfileStore.shared.lease { PersonEditor() }
        }
    }

    private func refresh(expected lease: ProfileSessionLease) async {
        guard AuthService.shared.isSignedIn, ProfileStore.shared.isCurrent(lease) else { return }
        let loaded = await YourPersonStore.shared.refresh()
        guard !Task.isCancelled, ProfileStore.shared.isCurrent(lease) else { return }
        checked = loaded ? lease : nil
        failed = loaded ? nil : lease
    }

    private func seal(_ sign: String?) -> some View {
        ZStack {
            Circle().fill(Color.cardInset)
            if let sign, let index = ZodiacNames.western.firstIndex(of: sign) {
                Circle().strokeBorder(Color.gold.opacity(0.65), lineWidth: 0.8)
                Text(NatalGlyphs.signs[index]).font(.system(size: 16)).foregroundStyle(.gold)
            } else {
                Circle().strokeBorder(Color.inkMuted, style: StrokeStyle(lineWidth: 0.8, dash: [2, 3]))
                Image(systemName: "plus").font(.system(size: 12)).foregroundStyle(.inkSecondary)
            }
        }
        .frame(width: 36, height: 36)
    }
}
