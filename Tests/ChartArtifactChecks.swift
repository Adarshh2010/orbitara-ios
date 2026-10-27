import Foundation

@MainActor final class ArtifactHarness {
    var uid = "reader-A"
    var signedIn = true
    var responses: [NatalArtifactAccess] = [.owned]
    var proofs = 0
    var exports = 0
    var removals: [ChartArtifact] = []
    var holdProof = false
    var holdExport = false
    var holdAccess = false
    var accessWait: [CheckedContinuation<NatalArtifactAccess, Never>] = []
    var proofWait: CheckedContinuation<Data, Never>?
    var exportWait: CheckedContinuation<ChartArtifact, Never>?
    let image = Data("fake-image".utf8)
    let file = ChartArtifact.pdf(URL(fileURLWithPath: "/test/reader-A.pdf"))
    var result: ChartArtifact?
    func access() async -> NatalArtifactAccess {
        if holdAccess { return await withCheckedContinuation { accessWait.append($0) } }
        await Task.yield(); return responses.count > 1 ? responses.removeFirst() : responses[0]
    }
    func proof(_ options: ChartStudioOptions) async throws -> Data {
        proofs += 1
        if holdProof { return await withCheckedContinuation { proofWait = $0 } }
        return image
    }
    func export(_ options: ChartStudioOptions) async throws -> ChartArtifact {
        exports += 1
        if holdExport { return await withCheckedContinuation { exportWait = $0 } }
        return result ?? file
    }
    func make(_ mode: ChartStudioMode) -> ChartArtifactModel {
        .init(owner: uid, mode: mode, account: { self.uid }, signedIn: { self.signedIn },
            access: access, proof: proof, export: export, dispose: { self.removals.append($0) }, cancelWork: {})
    }
}
@main enum ChartArtifactChecks {
    @MainActor static func wait(_ condition: () -> Bool) async { for _ in 0..<1000 { if condition() { return }; await Task.yield() }; preconditionFailure("Artifact did not settle") }
    @MainActor static func main() async {
        let h = ArtifactHarness(), poster = h.make(.poster)
        h.responses = [.locked]
        await poster.refreshPreview()
        precondition(poster.preview == h.image, "The free proof is allowed before purchase")
        await poster.prepareExport()
        precondition(poster.artifact == nil && h.exports == 0 && !poster.hasAccess)
        h.responses = [.owned]
        await poster.prepareExport()
        precondition(poster.artifact == h.file && poster.canUseArtifact)
        var choice = poster.options; choice.page = "A2"; poster.select(choice)
        precondition(poster.artifact == nil && poster.preview == nil && h.removals == [h.file])

        let card = h.make(.natalCard)
        h.responses = [.locked]
        let previousProofs = h.proofs
        await card.refreshPreview()
        precondition(card.preview == nil && h.proofs == previousProofs, "A paid card cannot leak a preview before its natal purchase")
        h.responses = [.owned]
        await card.refreshPreview(); precondition(card.preview != nil)
        h.responses = [.owned, .locked]
        await card.refreshPreview()
        precondition(card.preview == nil, "Access lost while drawing must not expose the paid card preview")
        h.responses = [.locked]
        await card.checkAccess(); precondition(card.preview == nil && !card.canUseArtifact)
        h.responses = [.owned, .locked]
        h.result = .png(h.image)
        await card.prepareExport()
        precondition(card.artifact == nil && h.removals.last == .png(h.image), "Revocation during rendering discards the result")

        h.result = nil
        h.responses = [.owned]; h.holdExport = true
        let interrupted = h.make(.poster)
        let task = Task { await interrupted.prepareExport() }
        await wait { h.exportWait != nil }
        h.uid = "reader-B"; h.exportWait?.resume(returning: h.file); h.exportWait = nil; await task.value
        precondition(interrupted.artifact == nil && !interrupted.canUseArtifact && h.removals.last == h.file)
        h.uid = "reader-A"
        let edited = h.make(.poster)
        let pending = Task { await edited.prepareExport() }
        await wait { h.exportWait != nil }
        var changed = edited.options; changed.stock = "Midnight"; edited.select(changed)
        h.exportWait?.resume(returning: h.file); h.exportWait = nil; await pending.value
        precondition(edited.artifact == nil)
        h.holdExport = false; h.holdProof = true
        let obsolete = h.make(.poster)
        let old = Task { await obsolete.refreshPreview() }
        await wait { h.proofWait != nil }
        obsolete.cancel(); h.proofWait?.resume(returning: h.image); h.proofWait = nil; await old.value
        precondition(obsolete.preview == nil && !obsolete.working)

        h.holdProof = false; h.signedIn = false
        h.result = .png(h.image)
        let anonymous = h.make(.wallpaper)
        await anonymous.refreshPreview(); await anonymous.prepareExport()
        precondition(anonymous.preview != nil && anonymous.canUseArtifact, "Wallpaper is free, including without a registered account")
        let signedOut = h.make(.poster)
        let before = h.exports
        await signedOut.prepareExport()
        precondition(h.exports == before && signedOut.artifact == nil)
        h.signedIn = true
        let wrongType = h.make(.poster)
        await wrongType.prepareExport()
        precondition(wrongType.artifact == nil && h.removals.last == .png(h.image), "A PNG cannot be presented as a print-ready PDF")
        h.holdAccess = true
        let concurrent = h.make(.natalCard)
        let earlier = Task { await concurrent.checkAccess() }
        await wait { h.accessWait.count == 1 }
        let later = Task { await concurrent.checkAccess() }
        await wait { h.accessWait.count == 2 }
        h.accessWait[1].resume(returning: .locked)
        let latestAllowed = await later.value
        h.accessWait[0].resume(returning: .owned)
        let staleAllowed = await earlier.value
        precondition(!latestAllowed && !staleAllowed && !concurrent.hasAccess && concurrent.accessState == .locked,
                     "A late older ownership response cannot replace a newer denial")
        print("Chart artifact checks passed: free proof/wallpaper, paid-card preview, per-export ownership, revocation, stale accounts/options, discarded files, cancellation and signed-out gating. No real store or file operation was used.")
    }
}
