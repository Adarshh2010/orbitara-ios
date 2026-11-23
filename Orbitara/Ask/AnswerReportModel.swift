import Foundation
import Observation

/// Reporting never sends automatically or records private text in app analytics.
@MainActor @Observable final class AnswerReportModel {
    nonisolated enum Phase: Equatable, Sendable { case editing, sending, sent, failed, closed }
    let target: AnswerReportTarget
    @ObservationIgnored private let currentSession: @MainActor () -> ProfileSessionLease
    @ObservationIgnored private let send: @MainActor (AnswerReportPayload, ProfileSessionLease) async -> Bool
    @ObservationIgnored private let appVersion: String
    private var attempt: UUID?
    private var storedReason: AnswerReportReason?
    private var storedNote = ""
    private var storedPhase: Phase = .editing

    init(target: AnswerReportTarget, appVersion: String,
         currentSession: @escaping @MainActor () -> ProfileSessionLease,
         send: @escaping @MainActor (AnswerReportPayload, ProfileSessionLease) async -> Bool) {
        self.target = target; self.appVersion = appVersion
        self.currentSession = currentSession; self.send = send
    }

    var ownsSession: Bool { storedPhase != .closed && currentSession() == target.session }
    var phase: Phase { ownsSession ? storedPhase : .closed }
    var canEdit: Bool { ownsSession && (phase == .editing || phase == .failed) }
    var reason: AnswerReportReason? {
        get { ownsSession ? storedReason : nil }
        set { if canEdit { storedReason = newValue } }
    }
    var note: String {
        get { ownsSession ? storedNote : "" }
        set { if canEdit { storedNote = AnswerReportPayload.prefix(newValue, limit: AnswerReportPayload.noteLimit) } }
    }
    var canSubmit: Bool {
        guard canEdit, let storedReason else { return false }
        return AnswerReportPayload(target: target, reason: storedReason, note: storedNote, appVersion: appVersion) != nil
    }

    func submit() async {
        guard canSubmit, let storedReason,
              let payload = AnswerReportPayload(target: target, reason: storedReason, note: storedNote, appVersion: appVersion) else { return }
        let id = UUID()
        attempt = id; storedPhase = .sending
        let accepted = await send(payload, target.session)
        guard ownsSession, attempt == id else { return }
        guard !Task.isCancelled else { close(); return }
        attempt = nil
        storedPhase = accepted ? .sent : .failed
    }

    func close() {
        attempt = nil; storedNote = ""; storedReason = nil; storedPhase = .closed
    }
}
