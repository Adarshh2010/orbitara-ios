import SwiftUI

struct ReadingTimelineView: View {
    let sign: String
    let today: String
    @Environment(AppRouter.self) private var router
    @State private var model = ReadingTimelineModel.live()
    @State private var presentation: ReadingTimelinePresentation?

    private var loadKey: String {
        "\(AuthService.shared.accountKey):\(today):\(sign):\(ReadingRecordStore.shared.revision):\(router.tab == .home)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow("Timeline")
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(Array(model.window.dropFirst().reversed()), id: \.self) { key in
                        let has = model.isForCurrentAccount && model.days[key] != nil
                        Button {
                            guard model.isForCurrentAccount, has else { return }
                            presentation = ReadingTimelinePresentation(owner: AuthService.shared.accountKey,
                                start: key, days: model.available)
                        } label: {
                            VStack(spacing: 4) {
                                Text(ReadingDates.date(key)?.formatted(.dateTime.weekday(.abbreviated)).uppercased() ?? key)
                                    .textStyle(.todayCaption.size(9).tracking(1.2))
                                    .foregroundStyle(key == model.window.dropFirst().first ? .gold : .inkMuted)
                                Text(ReadingDates.date(key)?.formatted(.dateTime.day()) ?? "–")
                                    .textStyle(.heroHeadline.size(24, lineHeight: 28))
                                    .foregroundStyle(has ? Color.ink : Color.inkMuted.opacity(0.45))
                                Circle().fill(has ? Color.gold : Color.clear).frame(width: 4, height: 4).padding(.top, 2)
                            }
                            .frame(minWidth: 44, minHeight: 64).padding(.horizontal, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(!has)
                        .accessibilityLabel(ReadingDates.long(key) + (has ? ", open reading" : ", nothing kept"))
                    }
                }
            }.scrollIndicators(.hidden)
            if model.isLoading {
                ProgressView("Looking back…").textStyle(.todayCaption).tint(.gold)
            }
            if ReadingRecordStore.shared.loadFailed || ReadingRecordStore.shared.saveFailed {
                Text("Your saved readings couldn’t be opened or updated. Try again after unlocking your phone.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                Button("Try again") { ReadingRecordStore.shared.reload() }.tint(.gold).frame(minHeight: 44)
            }
        }
        .task(id: loadKey) {
            guard router.tab == .home else { model.cancel(); return }
            await model.load(sign: sign, today: today)
        }
        .sheet(item: $presentation) { item in
            if item.owner == AuthService.shared.accountKey { ReadingTimelineSheet(presentation: item) }
        }
        .onChange(of: router.tab) { _, tab in if tab != .home { presentation = nil } }
        .onChange(of: AuthService.shared.accountKey) { presentation = nil; model.cancel() }
        .onChange(of: today) { presentation = nil }
        .onDisappear { model.cancel(); presentation = nil }
    }
}

private struct ReadingTimelinePresentation: Identifiable {
    let id = UUID()
    let owner: String
    let start: String
    let days: [TimelineReading]
}

private struct ReadingTimelineSheet: View {
    let presentation: ReadingTimelinePresentation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: String

    init(presentation: ReadingTimelinePresentation) {
        self.presentation = presentation
        _selection = State(initialValue: presentation.start)
    }

    private var index: Int { presentation.days.firstIndex { $0.dateKey == selection } ?? 0 }

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(presentation.days) { day in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Eyebrow(day.seenHere ? "On record" : "Published that day")
                            Text(ReadingDates.long(day.dateKey)).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                            if !day.headline.isEmpty {
                                Text(day.headline).textStyle(.heroHeadline.size(32, lineHeight: 38)).accessibilityAddTraits(.isHeader)
                            }
                            Text(day.text).textStyle(.todayBody.size(17, lineHeight: 27)).foregroundStyle(.inkSecondary)
                                .textSelection(.enabled)
                            Hairline().padding(.top, 12)
                            Text(day.seenHere ? "Exactly as it was shown to you. Kept on this device, unchanged."
                                 : "Your sign's reading as published that day, unchanged.")
                                .textStyle(.todayCaption).foregroundStyle(.inkMuted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(24)
                    }.tag(day.dateKey)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                        .disabled(index == 0).accessibilityLabel("Newer reading")
                    Spacer()
                    Text("\(index + 1) of \(presentation.days.count)").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    Spacer()
                    Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                        .disabled(index >= presentation.days.count - 1).accessibilityLabel("Earlier reading")
                }.padding(.horizontal, 24).background(Color.canvas)
            }
            .navigationTitle("Timeline").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .background(Color.canvas).foregroundStyle(.ink).tint(.gold)
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .onChange(of: AuthService.shared.accountKey) { dismiss() }
    }

    private func move(_ delta: Int) {
        let next = index + delta
        guard presentation.days.indices.contains(next) else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { selection = presentation.days[next].dateKey }
    }
}
