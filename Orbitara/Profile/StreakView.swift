import SwiftUI

/// Days in tune (Android: ui/profile/StreakRoadmapScreen.kt): the run, this month's days,
/// freezes, a hold for going away, and the milestones with their rewards, claimed from the
/// server.
struct StreakView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @State private var streak = StreakStore.shared
    @State private var holdDays = 7
    @State private var claiming: Int?
    @State private var confirmsRestore = false
    @State private var restoring = false
    @State private var reviewOpportunity: ReviewOpportunity?
    @State private var owner = AuthService.shared.accountKey
    @State private var visit = UUID()

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("DAILY RITUAL").textStyle(.todayCaption.size(11).weight(.medium).tracking(1.4)).foregroundStyle(.gold)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(StreakPresentation.current)")
                            .font(.system(size: 64, weight: .light, design: .serif))
                            .foregroundStyle(.ink)
                            .contentTransition(.numericText())
                        Text(StreakPresentation.current == 1 ? "day" : "days")
                            .textStyle(.editorialTitle.size(22, lineHeight: 26))
                            .foregroundStyle(.inkSecondary)
                    }
                    Text("Days in a row you opened your reading")
                        .textStyle(.todayCaption)
                        .foregroundStyle(.inkSecondary)
                    if streak.freezesJustUsed > 0 {
                        Label("A freeze covered the day you missed. Your streak is intact.", systemImage: "snowflake")
                            .textStyle(.todayCaption)
                            .foregroundStyle(.ink)
                            .padding(.top, 6)
                    }
                }
                .padding(.vertical, 8)
                LabeledContent("Longest streak", value: StreakPresentation.longest == 1 ? "1 day" : "\(StreakPresentation.longest) days")
                MonthGrid(days: streak.monthDays)
                    .padding(.vertical, 6)
            }
            .listRowBackground(Color.card)

            if StreakPresentation.current > 0 {
                Section {
                    ShareCardButton(input: ShareCardInput(kind: .streak, name: ProfileStore.shared.profile?.name ?? "", current: StreakPresentation.current, longest: max(StreakPresentation.current, StreakPresentation.longest)),
                        title: "A little proud? You should be.", explanation: "Celebrate your ritual. Invite a friend to start one with you.")
                }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }


            if streak.recoverable > 0 {
                Section {
                    Button(restoring ? "Restoring…" : "Restore your \(streak.recoverable)-day streak") { confirmsRestore = true }
                        .disabled(restoring || AdminPreviewStore.shared.isActive)
                } footer: {
                    Text(AccountPresentation.shared.isPremium ? "Included with Pro. Available today." : "Uses four questions. Available today.")
                }
                .listRowBackground(Color.card)
            }
            Section {
                LabeledContent {
                    Text("\(streak.freezes) of \(StreakStore.maxFreezes)")
                } label: {
                    Label("Freezes", systemImage: "snowflake")
                }
            } footer: {
                Text("A freeze covers a missed day automatically. You earn one for every seven days kept, up to three.")
            }
            .listRowBackground(Color.card)

            Section {
                if let until = streak.vacationUntil, streak.isOnVacation {
                    LabeledContent("On hold until", value: until.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                    Button("End hold", role: .destructive) { streak.endVacation() }
                } else {
                    Stepper(value: $holdDays, in: 1 ... StreakStore.maxVacationDays) {
                        LabeledContent("Hold for", value: holdDays == 1 ? "1 day" : "\(holdDays) days")
                    }
                    Button("Hold my streak") { streak.startVacation(days: holdDays) }
                        .textStyle(.todayBody.weight(.semibold))
                }
            } header: {
                Text("Going away?")
            } footer: {
                Text("Missed days will not break your run.")
            }
            .listRowBackground(Color.card)

            Section {
                ForEach(StreakStore.milestones(for: StreakPresentation.current)) { milestone in
                    milestoneRow(milestone)
                }
            } header: {
                Text("Milestones")
            } footer: {
                if let notice = streak.claimNotice { Text(notice) }
            }
            .listRowBackground(Color.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.canvas.ignoresSafeArea())
        .tint(.gold)
        .navigationTitle("Days in tune")
        .navigationBarTitleDisplayMode(.large)
        .sensoryFeedback(.success, trigger: streak.unlocked.count)
        .confirmationDialog("Restore your streak?", isPresented: $confirmsRestore, titleVisibility: .visible) {
            Button(AccountPresentation.shared.isPremium ? "Restore streak" : "Restore for 4 questions") {
                restoring = true
                Task { await streak.recover(); restoring = false }
            }
        }
        .task { streak.checkIn() }
        .onChange(of: AuthService.shared.accountKey) { visit = UUID(); reviewOpportunity = nil; dismiss() }
        .onChange(of: router.tab) { visit = UUID(); reviewOpportunity = nil }
        .onChange(of: scenePhase) { if scenePhase != .active { visit = UUID(); reviewOpportunity = nil } }
        .onDisappear { visit = UUID(); reviewOpportunity = nil }
        .quietReviewOpportunity($reviewOpportunity) { router.tab == .profile && !confirmsRestore && claiming == nil && !restoring }
    }

    private func milestoneRow(_ milestone: StreakMilestone) -> some View {
        let reached = StreakPresentation.current >= milestone.day
        let opened = streak.unlocked.contains(milestone.day)
        return HStack(spacing: 14) {
            Text("\(milestone.day)")
                .font(.system(size: 22, weight: .light, design: .serif))
                .foregroundStyle(reached ? Color.gold : Color.inkMuted)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(milestone.title).textStyle(.todayBody.weight(.medium)).foregroundStyle(.ink)
                Text(milestone.rewardLabel).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
            Spacer()
            if opened {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(.gold)
                    .accessibilityLabel("Opened")
            } else if reached {
                Button(claiming == milestone.day ? "Opening…" : "Open it") {
                    guard owner == AuthService.shared.accountKey else { return }
                    claiming = milestone.day
                    let original = owner
                    let epoch = visit
                    Task {
                        let opened = await streak.claim(milestone)
                        claiming = nil
                        if opened, epoch == visit, original == AuthService.shared.accountKey, router.tab == .profile, scenePhase == .active {
                            reviewOpportunity = ReviewOpportunity(owner: original, trigger: "streak_milestone_\(milestone.day)")
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.gold)
                .disabled(claiming != nil || AdminPreviewStore.shared.isActive)
            } else {
                Image(systemName: "lock").foregroundStyle(.inkMuted)
                    .accessibilityLabel("Opens on day \(milestone.day)")
            }
        }
        .padding(.vertical, 4)
    }
}

/// This month as a small calendar: a gold dot on each day the reading was opened.
private struct MonthGrid: View {
    let days: Set<Int>

    var body: some View {
        let calendar = Calendar.current
        let now = Date()
        let count = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        let today = calendar.component(.day, from: now)
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 8) {
            ForEach(0 ..< 7, id: \.self) { index in
                Text(symbols[(calendar.firstWeekday - 1 + index) % 7])
                    .font(.caption).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            }
            ForEach(0 ..< offset, id: \.self) { _ in Color.clear.frame(height: 28).accessibilityHidden(true) }
            ForEach(1 ... count, id: \.self) { day in
                ZStack {
                    Circle()
                        .fill(days.contains(day) ? Color.gold : Color.clear)
                        .overlay(Circle().strokeBorder(day == today ? Color.ink : Color.hairline, lineWidth: day == today ? 1 : 0.6))
                    Text("\(day)")
                        .font(.system(size: 11, weight: days.contains(day) ? .semibold : .regular))
                        .foregroundStyle(days.contains(day) ? Color.canvas : Color.inkMuted)
                }
                .frame(minHeight: 28)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day) \(now.formatted(.dateTime.month(.wide))): \(days.contains(day) ? "opened" : "not recorded")\(day == today ? ", today" : "")")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Opened on \(days.count) days this month")
    }
}
