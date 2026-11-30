import SwiftUI

/// Today's reading, the hero of Home (Android: ui/home/today/HoroscopeCard.kt).
///
/// Short readings arrive complete, with their placement and practical picks. Longer archive
/// readings expand by paragraph. An explicit disclosure opens the practice, mood and scores.
struct HoroscopeCardView: View {
    let signName: String
    let isSun: Bool
    let reading: DailyReading?
    let picks: DailyReading?
    let day: String
    let profile: UserProfile
    var risingLocked = false
    @State private var showPro = false
    private struct PracticeKey: Equatable { let profile: UserProfile; let day: String; let uid: String; let expanded: Bool; let todo: String? }
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var expanded = false
    @State private var doneTodo = false
    @State private var donePractice = false
    @State private var practiceLine: String?
    @State private var practiceError: String?
    @State private var reviewOpportunity: ReviewOpportunity?
    @State private var owner = AuthService.shared.accountKey
    @State private var explanation: DailyReadingViewData.Explanation?

    private var firstName: String {
        profile.name.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isSun {
                Text("\(signName), today")
                    .textStyle(.ritual.size(17, lineHeight: 22))
                    .foregroundStyle(.inkSecondary)
                    .padding(.bottom, 16)
            }
            if let reading {
                content(reading)
            } else {
                SkeletonLines(lines: 2, lastLineFraction: 0.55, lineHeight: 22)
                SkeletonLines(lines: 4)
                    .padding(.top, 18)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sensoryFeedback(.impact(weight: .light), trigger: expanded)
        .task(id: PracticeKey(profile: profile, day: day, uid: AuthService.shared.accountKey, expanded: expanded, todo: picks?.todo)) {
            reloadCompletion()
            guard expanded, let picks else { practiceLine = nil; return }
            practiceLine = picks.todo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? DailyPracticeStore.shared.line(owner: owner, day: day, birthYear: profile.birthYear, focus: profile.coreFocus, inIndia: DailyPracticeStore.inIndia)
                : nil
        }
        .onChange(of: JournalStore.shared.entries) { reloadCompletion() }
        .onChange(of: router.tab) { reviewOpportunity = nil; if router.tab == .home { reloadCompletion() } }
        .sheet(item: $explanation) { ReadingExplanationSheet(explanation: $0) }
        .quietReviewOpportunity($reviewOpportunity) { router.tab == .home }
    }

    @ViewBuilder
    private func content(_ r: DailyReading) -> some View {
        let presentation = DailyReadingPresentationBridge.present(r, picks: picks, day: day)
        if r.isGeneralGuidance {
            Eyebrow(r.why.isEmpty ? "Daily reflection" : "On-device reading").padding(.bottom, 12)
        } else if !r.focus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Eyebrow(r.focus).padding(.bottom, 12)
        }
        // 40, not 44: at 44 a line like "Say the thing you keep" broke after "you" and left the
        // right side empty; the headline now runs to the margin.
        Text(TodayText.headline(r))
            .textStyle(.heroHeadline.size(40, lineHeight: 45).tracking(-0.5))
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.ink)
            .accessibilityAddTraits(.isHeader)
        let paragraphs = TodayText.paragraphs(r.text)
        if risingLocked && !r.isGeneralGuidance {
            let parts = Self.halfReading(paragraphs.joined(separator: "\n\n"))
            VStack(alignment: .leading, spacing: 14) {
                Text(parts.open).textStyle(.todayReading).foregroundStyle(Color.ink)
                if !parts.rest.isEmpty {
                    Text(parts.rest)
                        .textStyle(.todayReading)
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(4)
                        .blur(radius: 7)
                        .accessibilityHidden(true)
                    Button { showPro = true } label: {
                        Text("Read the rest with Pro")
                            .textStyle(.todayCaption.size(15).weight(.medium))
                            .foregroundStyle(Color.gold)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("The rest of your Rising reading is part of Pro")
                }
            }
            .padding(.top, 20)
            .sheet(isPresented: $showPro) { PaywallView(reason: .rising) }
        } else {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { i, para in
                if i == 0 || expanded || r.isGeneralGuidance || presentation?.shortReading == true {
                    Text(i == 0 && isSun && r.isPublished ? r.sunOpening(firstName: firstName) + " " + para : para)
                        .textStyle(.todayReading)
                        .foregroundStyle(i == 0 ? Color.ink : Color.inkSecondary)
                }
            }
        }
        .padding(.top, 20)
        }

        if !r.why.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            HStack(alignment: .top, spacing: 10) {
                OrbitMark().frame(width: 13, height: 13).padding(.top, 3)
                Text(r.why).textStyle(.todayCaption).foregroundStyle(.inkSecondary)
            }
            .padding(.top, 16)
            // No "How to read this" link: the ⓘ beside the sign already explains how the reading
            // is made, so the receipt line stands alone (as on Android).
        }

        // The day at a glance, on the first screen rather than behind "More for today": the five
        // areas from the day's real sky, then mood and number, then what to wear, carry and try.
        if !r.scores.isEmpty {
            Hairline().padding(.top, 24)
            Eyebrow("Today at a glance").padding(.top, 18)
            TodayAtAGlance(scores: r.scores).padding(.top, 14)
        }
        dayStats()
        if let presentation, !presentation.picks.isEmpty {
            DailyPicksView(picks: presentation.picks) { explanation = $0 }.padding(.top, 22)
        }

        if expanded {
            details(r)
                .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: -OrbitaraMotion.revealRise)))
        }

        if r.isPublished || picks != nil {
            Button {
                withAnimation(OrbitaraMotion.animation(.standard, reduced: reduceMotion)) { expanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(expanded ? "Show less" : "More for today")
                        .textStyle(.todayCaption.size(14).weight(.medium))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(.gold)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.orbitaraRowPress)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .padding(.top, 6)
        }
    }

    @ViewBuilder
    private func details(_ r: DailyReading) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline().padding(.top, 22)
            let todo = picks?.todo.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !todo.isEmpty || practiceLine != nil {
                Eyebrow("One thing to do").padding(.top, 20)
                if !todo.isEmpty { practiceItem(todo, kind: .reading, done: $doneTodo).padding(.top, 8) }
                else if let practiceLine { practiceItem(practiceLine, kind: .practice, done: $donePractice).padding(.top, 8) }
                if let practiceError { Text(practiceError).textStyle(.todayCaption).foregroundStyle(.inkSecondary).padding(.top, 6) }
            }
        }
    }

    /// Mood and number side by side, read at a glance.
    @ViewBuilder
    private func dayStats() -> some View {
        let number = picks?.luckyNumber ?? 0
        let stats = [("Mood", picks?.mood ?? ""), ("Number", number > 0 ? "\(number)" : "")].filter { !$0.1.isEmpty }
        if !stats.isEmpty {
            Hairline().padding(.top, 22)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 20) {
                ForEach(stats, id: \.0) { label, value in
                    VStack(alignment: .leading, spacing: 6) {
                        Eyebrow(label, color: .inkMuted)
                        Text(value.prefix(1).uppercased() + value.dropFirst())
                            .textStyle(OrbitaraTextStyle(face: .serif, weight: .regular, size: 26, lineHeight: 30, tracking: 0))
                            .foregroundStyle(.ink)
                    }
                }
            }
            .padding(.top, 16)
        }
    }

    private func practiceItem(_ words: String, kind: DailyPracticeKind, done: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(words).textStyle(.todayBody.size(17).weight(.medium)).foregroundStyle(done.wrappedValue ? Color.inkMuted : Color.ink)
            Button(done.wrappedValue ? "Done, in your journal" : "Mark done") {
                do {
                    if try DailyPracticeRecorder.shared.markDone(owner: owner, day: day, kind: kind, text: words) {
                        done.wrappedValue = true; practiceError = nil
                        reviewOpportunity = ReviewOpportunity(owner: owner, trigger: "practice_done")
                    }
                } catch { practiceError = "Couldn't save this to your journal. Please try again." }
            }.textStyle(.todayCaption.size(14)).foregroundStyle(done.wrappedValue ? Color.inkMuted : Color.gold)
                .disabled(done.wrappedValue || day != DailyHoroscopeService.dateKey() || owner != AuthService.shared.accountKey)
                .frame(minHeight: 44).sensoryFeedback(.success, trigger: done.wrappedValue)
                .accessibilityHint("Saves this task to your journal")
        }
    }
    private func reloadCompletion() {
        doneTodo = DailyPracticeRecorder.shared.isDone(owner: owner, day: day, kind: .reading)
        donePractice = DailyPracticeRecorder.shared.isDone(owner: owner, day: day, kind: .practice)
    }
}

/// Today at a glance: five areas from the shared reading, each a percentage with a thin bar that
/// grows in once (Android: TodayAtAGlance, TodayScoreScale).
struct TodayAtAGlance: View {
    let scores: [String: Double]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var grown = false

    private static let areas: [(key: String, label: String, color: Color)] = [
        ("relationship", "Love", .areaRose),
        ("career", "Work", .areaOchre),
        ("finances", "Money", .areaSage),
        ("health", "Health", .areaTeal),
        ("mind", "Mind", .areaLavender),
    ]

    var body: some View {
        let shown = TodayText.displayScores(scores.filter { k, _ in Self.areas.contains { $0.key == k } })
        let items = Self.areas.compactMap { a in shown[a.key].map { (a.label, a.color, $0) } }
        if !items.isEmpty {
            let columns = dynamicTypeSize.isAccessibilitySize ? 1 : dynamicTypeSize >= .xxLarge ? 2 : 5
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: columns), alignment: .leading, spacing: 16) {
                ForEach(items, id: \.0) { label, color, percent in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(percent)%")
                            .textStyle(.todayBody.size(15).weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.ink)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.inkMuted.opacity(0.18))
                                Capsule().fill(color)
                                    .frame(width: geo.size.width * CGFloat(percent) / 100 * (grown ? 1 : 0))
                            }
                        }
                        .frame(height: 3)
                        Text(label)
                            .textStyle(.todayCaption.size(11))
                            .foregroundStyle(.inkMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label)
                    .accessibilityValue("\(percent) percent")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Today at a glance")
            .onAppear {
                if reduceMotion { grown = true } else {
                    withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 1).delay(0.25)) { grown = true }
                }
            }
        }
    }
}

/// The tiny orbit that marks the line a reading came from (Android: ReceiptLine).
private struct OrbitMark: View {
    var body: some View {
        Canvas { context, size in
            let r = size.width / 2
            context.stroke(Path(ellipseIn: CGRect(x: 0.6, y: 0.6, width: size.width - 1.2, height: size.height - 1.2)), with: .color(Color.gold.opacity(0.55)), lineWidth: 1)
            let c = CGPoint(x: size.width * 0.82, y: size.height * 0.28)
            context.fill(Path(ellipseIn: CGRect(x: c.x - 2, y: c.y - 2, width: 4, height: 4)), with: .color(.gold))
            _ = r
        }
        .accessibilityHidden(true)
    }
}

/// Placeholder lines while real content loads: a soft breathing opacity, no sweeping shimmer
/// (Android: SkeletonLines).
struct SkeletonLines: View {
    let lines: Int
    var lastLineFraction: CGFloat = 0.6
    var lineHeight: CGFloat = 12

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(0 ..< lines, id: \.self) { i in
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.inkMuted.opacity(0.22))
                        .frame(width: geo.size.width * (i == lines - 1 ? lastLineFraction : 1))
                }
                .frame(height: lineHeight)
            }
        }
        .opacity(reduceMotion ? 0.65 : dim ? 0.35 : 0.75)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.95).repeatForever(autoreverses: true), value: dim)
        .task(id: reduceMotion) { dim = !reduceMotion }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

/// Text rules for Today, as Android applies them.
enum TodayText {
    static func headline(_ reading: DailyReading) -> String {
        sentenceCase(reading.headline.isEmpty ? (reading.focus.isEmpty ? "Your day, read from the sky" : reading.focus) : reading.headline)
    }
    private static let keepCaps: Set<String> = [
        "I", "Sun", "Moon", "Mercury", "Venus", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune", "Pluto",
        "Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo", "Libra", "Scorpio", "Sagittarius", "Capricorn",
        "Aquarius", "Pisces", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday",
    ]

    /// "Focus On Close Bonds" to "Focus on close bonds": headlines read like a person wrote them.
    static func sentenceCase(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        let words = trimmed.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard words.count >= 3 else { return trimmed }
        let longer = words.filter { w in (w.first?.isLetter ?? false) && w.filter(\.isLetter).count > 3 }
        guard !longer.isEmpty, longer.allSatisfy({ $0.first?.isUppercase ?? false }) else { return trimmed }
        return words.enumerated().map { i, w in
            let bare = w.filter(\.isLetter)
            if i == 0 { return w }
            if keepCaps.contains(bare) || (bare.count >= 2 && bare.allSatisfy(\.isUppercase)) { return w }
            return w.lowercased()
        }.joined(separator: " ")
    }

    /// The reading in paragraphs: its own breaks, or two halves of four sentences or more.
    static func paragraphs(_ text: String) -> [String] {
        let parts = text.components(separatedBy: "\n").split { $0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { $0.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if parts.count > 1 { return parts }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let sentences = trimmed.replacingOccurrences(of: #"(?<=[.!?])\s+(?=[A-Z])"#, with: "\u{1F}", options: .regularExpression)
            .components(separatedBy: "\u{1F}").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard sentences.count >= 4 else { return [trimmed] }
        let half = (sentences.count + 1) / 2
        return [sentences.prefix(half).joined(separator: " "), sentences.dropFirst(half).joined(separator: " ")]
    }

    /// The day's areas spread around the day's own average onto 45...98, order unchanged
    /// (Android: TodayScoreScale.displayAll).
    static func displayScores(_ scores: [String: Double]) -> [String: Int] {
        guard !scores.isEmpty else { return [:] }
        let rawMin = 0.12, rawMax = 0.96, spread = 2.2
        let mean = scores.values.reduce(0, +) / Double(scores.count)
        return scores.mapValues { raw in
            let v = min(max(mean + (raw - mean) * spread, rawMin), rawMax)
            let t = min(max((v - rawMin) / (rawMax - rawMin), 0), 1)
            return Int((45 + t * (98 - 45)).rounded())
        }
    }
}

extension OrbitaraTextStyle {
    func tracking(_ value: CGFloat) -> Self {
        OrbitaraTextStyle(face: face, weight: weight, size: size, lineHeight: lineHeight, tracking: value, italic: italic)
    }
}

extension HoroscopeCardView {
    /// Cuts at the sentence end nearest the middle, so the open half reads complete.
    static func halfReading(_ text: String) -> (open: String, rest: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count > 80 else { return (t, "") }
        let mid = t.count / 2
        var best: String.Index?
        var bestGap = Int.max
        var i = t.startIndex
        while i < t.endIndex {
            let ch = t[i]
            let next = t.index(after: i)
            if ".!?".contains(ch), next == t.endIndex || t[next].isWhitespace {
                let gap = abs(t.distance(from: t.startIndex, to: next) - mid)
                if gap < bestGap { bestGap = gap; best = next }
            }
            i = next
        }
        guard let cut = best, cut < t.endIndex else { return (t, "") }
        return (String(t[..<cut]).trimmingCharacters(in: .whitespacesAndNewlines),
                String(t[cut...]).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
