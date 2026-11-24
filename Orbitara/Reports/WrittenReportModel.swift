import Foundation
import Observation

@MainActor
@Observable
final class WrittenReportModel {
    let prepared: any PreparedReport
    let owner: String
    private(set) var document: ReportDocument
    private(set) var unlocked = false
    private(set) var checking = false
    private(set) var writing = false
    private(set) var statusKnown = false
    private(set) var notice: String?
    private(set) var writingLimitReached = false
    private var generation = UUID()

    init(_ prepared: any PreparedReport) {
        self.prepared = prepared
        owner = AuthService.shared.accountKey
        let saved = AuthService.shared.isSignedIn ? ReportArchive.load(key: prepared.key, uid: owner).flatMap {
            $0.document.reportKind == prepared.kind ? $0 : nil
        } : nil
        unlocked = saved != nil
        document = saved?.document ?? prepared.preview
    }

    var accountMatches: Bool { AuthService.shared.isSignedIn && owner == AuthService.shared.accountKey }
    var canExport: Bool { accountMatches && unlocked && document.isComplete }

    /// Opening a preview only checks status; it cannot consume an allowance.
    func checkStatus() async {
        guard !checking, !writing, accountMatches else { return }
        checking = true
        let epoch = generation
        defer { if epoch == generation { checking = false } }
        await AccountState.shared.refresh()
        guard valid(epoch) else { return }
        guard let response = await request(mode: "status", timeout: 30), valid(epoch), response.status == 200,
              let json = object(response.data), let serverUnlocked = json["unlocked"] as? Bool else {
            if valid(epoch) { notice = "Couldn’t check this report. You can read a saved copy offline, or try again when you’re online." }
            return
        }
        statusKnown = true
        unlocked = serverUnlocked
        if !serverUnlocked {
            document = prepared.preview
            ReportArchive.remove(key: prepared.key, uid: owner)
        }
        notice = nil
        // Reopening a server-unlocked report is free, including retries after writing failed.
        if serverUnlocked { await write(allowSpend: false) }
    }

    /// Called only by an explicit confirmation, or for an already server-unlocked couple.
    func write(allowSpend: Bool) async {
        guard !writing, !writingLimitReached, accountMatches,
              unlocked || (allowSpend && statusKnown && prepared.kind == .compatibility) else { return }
        writing = true
        notice = nil
        let epoch = generation
        defer { if epoch == generation { writing = false } }
        let response = await request(mode: "write", timeout: 165)
        guard valid(epoch) else { return }
        let json = response.flatMap { object($0.data) }
        if let account = json?["account"] as? [String: Any] { AccountState.shared.apply(account) }
        if response?.status == 200, let prose = json?["prose"] as? [String: Any],
           let full = prepared.document(prose: prose), full.reportKind == prepared.kind, full.isComplete {
            unlocked = true
            statusKnown = true
            document = full
            if !ReportArchive.save(document: full, key: prepared.key, uid: owner) {
                notice = "Your report is open, but it couldn’t be saved on this phone. Export a PDF or reopen it online later."
            } else {
                notice = "📩 Sending the PDF to your email…"
                let sentTo = await ReportMailer.send(full, uid: owner)
                if valid(epoch) { notice = sentTo ?? "Your report is saved here. You can export the PDF any time." }
            }
            return
        }
        // A failed write may already have unlocked the couple. Check before offering a purchase.
        if let status = await request(mode: "status", timeout: 30), valid(epoch), status.status == 200,
           let confirmed = object(status.data)?["unlocked"] as? Bool {
            unlocked = confirmed
            statusKnown = true
            if !confirmed { document = prepared.preview }
        } else { statusKnown = false }
        guard valid(epoch) else { return }
        switch response?.status {
        case 402: notice = "This report isn’t unlocked. Check your purchases before buying it."
        case 409:
            writingLimitReached = json?["code"] as? String == "report_limit_reached"
            notice = writingLimitReached
                ? "This purchase has reached its writing limit. Open a saved report or contact support."
                : "This report is already being written. Please check again in a moment."
        case 429: notice = "Orbitara is busy with reports right now. Please try again shortly."
        case 400: notice = "Please check the birth details before trying again."
        case 401, 403: notice = "Please sign in again to open this report."
        default: notice = unlocked
            ? "This report is unlocked. Your writing isn’t ready yet. Try again shortly; retrying won’t require another purchase."
            : "We couldn’t finish this report. Check its status when you’re online before trying again."
        }
    }

    func cancel() { generation = UUID(); checking = false; writing = false }
    private func valid(_ epoch: UUID) -> Bool { epoch == generation && accountMatches && !Task.isCancelled }
    private func object(_ data: Data) -> [String: Any]? { try? JSONSerialization.jsonObject(with: data) as? [String: Any] }
    private func request(mode: String, timeout: TimeInterval) async -> BackendClient.Response? {
        await BackendClient.send("report-writing", method: "POST", json: ["kind": prepared.kind.rawValue, "mode": mode, "version": 1, "facts": prepared.payload], timeout: timeout, expectedAccount: owner)
    }
}
