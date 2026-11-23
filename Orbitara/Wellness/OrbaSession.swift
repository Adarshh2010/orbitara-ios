import Foundation
import Observation

/// Foreground presentation state only. The thought has no persistence or network adapter.
@MainActor @Observable final class OrbaSession {
    nonisolated enum Phase: Equatable, Sendable { case input, breathing, complete, closed }
    let session: ProfileSessionLease
    @ObservationIgnored private let currentSession: @MainActor () -> ProfileSessionLease?
    private var storedPhase = Phase.input
    private var storedThought = ""
    private var storedElapsed = 0.0
    private var foreground = false
    private var lastTick: TimeInterval?

    init(session: ProfileSessionLease, currentSession: @escaping @MainActor () -> ProfileSessionLease?) {
        self.session = session; self.currentSession = currentSession
    }

    var ownsSession: Bool { storedPhase != .closed && currentSession() == session }
    var phase: Phase { ownsSession ? storedPhase : .closed }
    var thought: String {
        get { ownsSession ? storedThought : "" }
        set { if ownsSession && storedPhase == .input { storedThought = String(newValue.prefix(400)) } }
    }
    var elapsed: Double { ownsSession ? storedElapsed : 0 }
    var progress: Double { elapsed / 60 }
    var remainingSeconds: Int { max(0, Int(ceil(60 - elapsed))) }
    var canBegin: Bool { phase == .input && foreground && !storedThought.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    @discardableResult func begin(at uptime: TimeInterval) -> Bool {
        guard canBegin, uptime.isFinite else { return false }
        storedPhase = .breathing; storedElapsed = 0; lastTick = uptime
        return true
    }

    func setForeground(_ active: Bool) {
        guard ownsSession else { close(); return }
        foreground = active
        lastTick = nil
    }

    func tick(at uptime: TimeInterval) {
        guard ownsSession else { close(); return }
        guard uptime.isFinite else { return }
        guard storedPhase == .breathing, foreground else { lastTick = nil; return }
        defer { lastTick = uptime }
        guard let previous = lastTick else { return }
        // Match Android's foreground frame-clock policy: long gaps never skip the minute.
        storedElapsed = min(60, storedElapsed + min(0.1, max(0, uptime - previous)))
        if storedElapsed >= 60 { storedPhase = .complete }
    }

    /// This explicit handoff consumes the private thought once. Ask still waits for Send.
    func takePrompt() -> String? {
        guard phase == .complete else { return nil }
        let clean = storedThought.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let prompt = "Something has been on my mind:\n\n\(clean)\n\nHelp me think this through calmly. Keep it kind and plain. If my chart is relevant, use it briefly; if not, leave astrology out."
        close()
        return prompt
    }

    func close() {
        storedThought = ""; storedElapsed = 0; storedPhase = .closed
        foreground = false; lastTick = nil
    }
}
