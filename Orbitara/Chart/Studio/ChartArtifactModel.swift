import Foundation
import Observation

nonisolated enum ChartStudioMode: String, Hashable, Sendable { case poster, natalCard, wallpaper }
nonisolated struct ChartStudioOptions: Equatable, Sendable {
    var page = "Medium"
    var stock = "Ivory"
    var post = false
    var night = true
    var includeName = false
}
nonisolated enum ChartArtifact: Equatable, Sendable { case pdf(URL), png(Data) }
nonisolated enum NatalArtifactAccess: Equatable, Sendable { case owned, locked, unavailable }

/// Owns the selected proof and export together: edits, revoked access and account changes
/// invalidate both, including a result that finishes after its page has closed.
@MainActor @Observable final class ChartArtifactModel {
    let owner: String
    let mode: ChartStudioMode
    private(set) var options = ChartStudioOptions()
    private(set) var preview: Data?
    private(set) var artifact: ChartArtifact?
    private(set) var working = false
    private(set) var hasAccess = false
    private(set) var accessState: NatalArtifactAccess?
    private(set) var message: String?
    private var generation = UUID()
    private var authorization = UUID()
    private let account: () -> String
    private let signedIn: () -> Bool
    private let access: () async -> NatalArtifactAccess
    private let proof: (ChartStudioOptions) async throws -> Data
    private let export: (ChartStudioOptions) async throws -> ChartArtifact
    private let dispose: (ChartArtifact) -> Void
    private let cancelWork: () -> Void

    init(owner: String, mode: ChartStudioMode, account: @escaping () -> String, signedIn: @escaping () -> Bool,
         access: @escaping () async -> NatalArtifactAccess, proof: @escaping (ChartStudioOptions) async throws -> Data,
         export: @escaping (ChartStudioOptions) async throws -> ChartArtifact, dispose: @escaping (ChartArtifact) -> Void,
         cancelWork: @escaping () -> Void) {
        self.owner = owner; self.mode = mode; self.account = account; self.signedIn = signedIn
        self.access = access; self.proof = proof; self.export = export; self.dispose = dispose; self.cancelWork = cancelWork
    }
    var isCurrent: Bool { owner == account() }
    var canUseArtifact: Bool { isCurrent && (mode == .wallpaper || (signedIn() && hasAccess)) && artifact != nil }

    func select(_ options: ChartStudioOptions) {
        guard options != self.options else { return }
        invalidate(); self.options = options
    }
    func cancel() { invalidate(); hasAccess = false; accessState = nil }
    private func invalidate() {
        generation = UUID(); cancelWork(); preview = nil; working = false; message = nil
        if let artifact { dispose(artifact) }; artifact = nil
    }
    private func valid(_ epoch: UUID) -> Bool { generation == epoch && isCurrent && !Task.isCancelled }
    private func authorize(_ epoch: UUID) async -> Bool {
        guard valid(epoch) else { return false }
        if mode == .wallpaper { return true }
        let ticket = UUID(); authorization = ticket
        guard signedIn() else {
            hasAccess = false
            accessState = .locked
            if mode == .natalCard { preview = nil }
            if let artifact { dispose(artifact) }; artifact = nil
            message = "Log in from Profile before opening your purchased chart."; return false
        }
        let state = await access()
        guard valid(epoch), authorization == ticket else { return false }
        hasAccess = state == .owned
        accessState = state
        if !hasAccess {
            if mode == .natalCard { preview = nil }
            if let artifact { dispose(artifact) }; artifact = nil
            message = state == .locked ? "Your natal chart is a separate one-time purchase. Pro doesn't include chart exports." : "Couldn't verify your chart purchase. Check your connection and try again."
        }
        return hasAccess
    }
    @discardableResult func checkAccess() async -> Bool {
        guard !working, isCurrent else { return false }
        return await authorize(generation)
    }
    func refreshPreview() async {
        guard isCurrent, !working else { return }
        let epoch = generation, selection = options
        working = true; message = nil
        defer { if generation == epoch { working = false } }
        if mode == .natalCard, !(await authorize(epoch)) { return }
        do {
            let data = try await proof(selection)
            guard valid(epoch) else { return }
            if mode == .natalCard, !(await authorize(epoch)) { return }
            guard !data.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            preview = data
        } catch { if valid(epoch) { message = "Couldn't draw your preview. Please try again." } }
    }
    func prepareExport() async {
        guard isCurrent, !working else { return }
        let epoch = generation, selection = options
        working = true; message = nil
        defer { if generation == epoch { working = false } }
        guard await authorize(epoch) else { return }
        do {
            let result = try await export(selection)
            guard valid(epoch) else { dispose(result); return }
            switch (mode, result) {
            case (.poster, .pdf), (.natalCard, .png), (.wallpaper, .png): break
            default: dispose(result); throw CocoaError(.fileReadCorruptFile)
            }
            guard await authorize(epoch) else { dispose(result); return }
            if let artifact { dispose(artifact) }
            artifact = result
            message = mode == .poster ? "Your PDF is ready. Save a copy to Files or share it." : "Your image is ready. Choose where to save or share it."
        } catch { if valid(epoch) { message = "Couldn't prepare your file. Please try again." } }
    }
}
