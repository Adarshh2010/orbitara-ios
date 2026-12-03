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
    @State private var restoreOffer: StreakStore.RecoveryOffer?
    @State private var reviewOpportunity: ReviewOpportunity?
    @State private var owner = AuthService.shared.accountKey
    @State private var visit = UUID()
    @State private var grown = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The next milestone ahead (or the last one, once every milestone is behind).
    private var nextMilestone: StreakMilestone? {
        let all = StreakStore.milestones(for: StreakPresentation.current)
        return all.first { $0.day > StreakPresentation.current } ?? all.last
    }

    /// Open type on the canvas, as on Android's rebuilt streak page: the count as a sentence over
    /// a Moon that fills toward the next milestone, a short ledger, the month as plain numerals, freezes and
    /// holds as gold words, and milestones as dated lines between hairlines.
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                ledger.padding(.top, 28)
                if streak.freezesJustUsed > 0 {
                    Text("A freeze covered the day you missed. Your streak is intact.")
                        .textStyle(.todayCaption).foregroundStyle(.ink).padding(.top, 14)
                }
                if StreakPresentation.current > 0 {
                    ShareCardButton(input: ShareCardInput(kind: .streak, name: ProfileStore.shared.profile?.name ?? "", current: StreakPresentation.current, longest: max(StreakPresentation.current, StreakPresentation.longest)),
                        title: "Share", asWord: true)
                        .padding(.top, 6)
                }
                restore
                HStack {
                    Eyebrow("This month")
                    Spacer()
                    Text(streak.monthDays.count == 1 ? "1 day so far" : "\(streak.monthDays.count) days so far")
                        .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                }
                .padding(.top, 34)
                MonthGrid(days: streak.monthDays).padding(.top, 14)
                freezesAndHold.padding(.top, 34)
                milestones.padding(.top, 34)
                PageEnd().padding(.vertical, 40)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.canvas.ignoresSafeArea())
        .tint(.gold)
        .navigationTitle("Days in tune")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: streak.unlocked.count)
        .confirmationDialog("Restore your streak?", isPresented: $confirmsRestore, titleVisibility: .visible, presenting: restoreOffer) { offer in
            Button("Restore streak") {
                Task { await streak.recover(offer) }
            }
        } message: { _ in
            Text("Restoring is included with Pro. Otherwise, it uses four questions.")
        }
        .task { streak.checkIn() }
        .onChange(of: ProfileStore.shared.lease) {
            visit = UUID()
            reviewOpportunity = nil
            confirmsRestore = false
            restoreOffer = nil
            dismiss()
        }
        .onChange(of: router.tab) { visit = UUID(); reviewOpportunity = nil }
        .onChange(of: scenePhase) { if scenePhase != .active { visit = UUID(); reviewOpportunity = nil } }
        .onDisappear { visit = UUID(); reviewOpportunity = nil }
        .quietReviewOpportunity($reviewOpportunity) { router.tab == .profile && !confirmsRestore && claiming == nil && !streak.restoring }
    }

    private var header: some View {
        let current = StreakPresentation.current
        let next = nextMilestone?.day ?? max(current, 1)
        let previous = StreakStore.milestones(for: current).last { $0.day <= current && $0.day < next }?.day ?? 0
        let share = next > previous ? min(max(Double(current - previous) / Double(next - previous), 0), 1) : 1
        // The Moon is the progress: new at the last milestone, full at the next.
        return StreakHero(current: current, next: next, share: share, grown: reduceMotion ? 1 : grown)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            .onAppear { withAnimation(.timingCurve(0.3, 0.1, 0.15, 1, duration: 3.2).delay(0.2)) { grown = 1 } }
    }

    private var ledger: some View {
        let remaining = max((nextMilestone?.day ?? 0) - StreakPresentation.current, 0)
        let reward = nextMilestone?.rewardLabel ?? ""
        let rows: [(String, String)] = [
            ("Next reward", remaining == 0 ? "\(reward), ready to claim" : remaining == 1 ? "\(reward) tomorrow" : "\(reward) in \(remaining) days"),
            ("Best", StreakPresentation.longest == 1 ? "1 day" : "\(StreakPresentation.longest) days"),
            ("Freezes", "\(streak.freezes) of \(StreakStore.maxFreezes)"),
        ]
        return VStack(spacing: 0) {
            Hairline()
            ForEach(rows, id: \.0) { row in
                HStack(alignment: .firstTextBaseline) {
                    Text(row.0).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
                    Spacer(minLength: 16)
                    Text(row.1).textStyle(.todayBody).foregroundStyle(.ink).multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                Hairline()
            }
        }
    }

    @ViewBuilder private var restore: some View {
        if streak.needsRestoreCheck {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow("Streak restore").padding(.top, 30)
                goldWord(streak.restoring ? "Checking…" : "Check original restore") { Task { await streak.checkRestore() } }
                    .disabled(streak.restoring)
                if streak.mayRetryRestore {
                    goldWord("Retry original restore") { Task { await streak.retryRestore() } }
                        .disabled(streak.restoring || AdminPreviewStore.shared.isActive)
                }
                Text("Checking looks up the original restore and uses no questions.")
                    .textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
        } else if let offer = streak.recoveryOffer() {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your \(offer.days)-day streak can come back")
                    .textStyle(.editorialTitle.size(24, lineHeight: 30)).foregroundStyle(.ink)
                    .padding(.top, 30)
                Text(AccountPresentation.shared.isPremium ? "Pro covers this. Restore it at no cost, today only." : "Bring it back for four questions, today only.")
                    .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                goldWord(AccountPresentation.shared.isPremium ? "Restore free" : "Restore for four questions") {
                    restoreOffer = offer
                    confirmsRestore = true
                }
                .disabled(streak.restoring || AdminPreviewStore.shared.isActive)
            }
        }
    }

    private var freezesAndHold: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(streak.isOnVacation ? "Streak on hold" : "Streak freezes")
            if let until = streak.vacationUntil, streak.isOnVacation {
                Text("Protected through \(until.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))). Missed days will not break your run.")
                    .textStyle(.todayBody).foregroundStyle(.ink)
                goldWord("End hold") { streak.endVacation() }
                    .accessibilityHint("End the streak hold early")
            } else {
                Text("A freeze covers a missed day automatically. You earn one for every seven days kept, up to three.")
                    .textStyle(.todayBody).foregroundStyle(.ink)
                Stepper(value: $holdDays, in: 1 ... StreakStore.maxVacationDays) {
                    Text("Going away? Hold for \(holdDays == 1 ? "1 day" : "\(holdDays) days")")
                        .textStyle(.todayBody).foregroundStyle(.inkSecondary)
                }
                .padding(.top, 8)
                goldWord("Hold my streak") { streak.startVacation(days: holdDays) }
                    .accessibilityHint("Missed days will not break your run")
            }
        }
    }

    private var milestones: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow("Milestones").padding(.bottom, 10)
            Hairline()
            ForEach(StreakStore.milestones(for: StreakPresentation.current)) { milestone in
                milestoneRow(milestone)
                Hairline()
            }
            if let notice = streak.claimNotice {
                Text(notice).textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 10)
            }
        }
    }

    private func goldWord(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(OrbitaraFont.sans(15, .medium)).foregroundStyle(.gold)
                .frame(minHeight: 48, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.orbitaraRowPress)
    }

    private func milestoneRow(_ milestone: StreakMilestone) -> some View {
        let reached = StreakPresentation.current >= milestone.day
        let opened = streak.unlocked.contains(milestone.day)
        return HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow("Day \(milestone.day)", color: reached ? .gold : .inkMuted)
                Text(milestone.title).textStyle(.editorialTitle.size(21, lineHeight: 26)).foregroundStyle(.ink)
                Text(milestone.rewardLabel).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
            Spacer(minLength: 12)
            if opened {
                Text("Opened").textStyle(.todayCaption).foregroundStyle(.inkMuted)
            } else if reached {
                goldWord(claiming == milestone.day ? "Opening…" : milestone.day == 30 ? "Open it" : "Claim reward") {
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
                .disabled(claiming != nil || AdminPreviewStore.shared.isActive)
            } else {
                Text("Day \(milestone.day)").textStyle(.todayCaption).foregroundStyle(.inkMuted)
                    .accessibilityLabel("Opens on day \(milestone.day)")
            }
        }
        .padding(.vertical, 14)
    }
}

/// This month as a small calendar: a gold disc on each day the reading was opened.
private struct MonthGrid: View {
    let days: Set<Int>
    @ScaledMetric(relativeTo: .caption) private var dayCellSize: CGFloat = 28
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var lit = false

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        let preferred = Calendar.current
        calendar.locale = preferred.locale
        calendar.firstWeekday = preferred.firstWeekday
        calendar.timeZone = preferred.timeZone
        return calendar
    }

    var body: some View {
        let calendar = self.calendar
        let now = Date()
        let count = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        let today = calendar.component(.day, from: now)
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let opened = days.sorted()
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 8) {
            ForEach(0 ..< 7, id: \.self) { index in
                Text(symbols[(calendar.firstWeekday - 1 + index) % 7])
                    .font(OrbitaraFont.sans(12)).foregroundStyle(.inkSecondary).accessibilityHidden(true)
            }
            ForEach(0 ..< offset, id: \.self) { _ in Color.clear.frame(height: dayCellSize).accessibilityHidden(true) }
            ForEach(1 ... count, id: \.self) { day in
                // An opened day is in a gold disc; today wears a gold ring.
                let open = days.contains(day) && (lit || reduceMotion)
                let order = Double(opened.firstIndex(of: day) ?? 0)
                Text("\(day)")
                    .textStyle(.editorialTitle.size(18, lineHeight: 22))
                    .monospacedDigit()
                    .foregroundStyle(open ? Color.canvas : Color.inkSecondary)
                    .frame(width: max(dayCellSize, 38), height: max(dayCellSize, 38))
                    .background { Circle().fill(Color.gold).padding(4).scaleEffect(open ? 1 : 0.6).opacity(open ? 1 : 0) }
                    .overlay { if day == today { Circle().strokeBorder(Color.gold, lineWidth: 1) } }
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.4).delay(0.15 + order * 1.8 / Double(opened.count + 3)), value: lit)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day) \(calendar.monthSymbols[calendar.component(.month, from: now) - 1]): \(days.contains(day) ? "opened" : "not recorded")\(day == today ? ", today" : "")")
            }
        }
        // The opened days light one after another when the month is scrolled to.
        .onScreen($visible)
        .onChange(of: visible, initial: true) { if visible { lit = true } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Opened on \(days.count) days this month")
    }
}

private struct StreakHero: View, Animatable {
    let current: Int
    let next: Int
    let share: Double
    var grown: Double
    var animatableData: Double { get { grown } set { grown = newValue } }

    var body: some View {
        let shown = Int(Double(current) * grown + 0.5)
        VStack(spacing: 0) {
            // A little light from the first day, so a new streak is never a black disc.
            MoonFilm(elongation: (28 + 152 * share) * grown, size: 196)
            Image(systemName: current > 0 ? "flame.fill" : "flame").font(.system(size: 26)).foregroundStyle(.gold)
                .padding(.top, 16).accessibilityHidden(true)
            Text(current == 0 ? "Your streak starts today" : current == 1 ? "1 day in a row" : "\(shown) days in a row")
                .textStyle(.heroHeadline.size(40, lineHeight: 46))
                .monospacedDigit()
                .foregroundStyle(.ink)
                .padding(.top, 10)
                .accessibilityLabel(current == 1 ? "1 day in a row" : "\(current) days in a row")
                .accessibilityAddTraits(.isHeader)
            Text("Your Moon is full on day \(next)")
                .textStyle(.ritual.size(18, lineHeight: 24))
                .foregroundStyle(.gold)
                .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
    }
}
