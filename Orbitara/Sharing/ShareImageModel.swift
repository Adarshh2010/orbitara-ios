import Foundation
import Observation

/// One selected preview is the export. Stale options/accounts can never publish a late bitmap.
@MainActor @Observable final class ShareImageModel {
    let owner: String
    private(set) var options: ShareImageOptions
    private(set) var image: Data?
    private(set) var working = false
    private(set) var message: String?
    private var generation = UUID()
    private let account: () -> String
    private let render: (ShareImageOptions) async throws -> Data
    init(owner: String, options: ShareImageOptions, account: @escaping () -> String, render: @escaping (ShareImageOptions) async throws -> Data) {
        self.owner = owner; self.options = options; self.account = account; self.render = render
    }
    var isCurrent: Bool { owner == account() }
    func select(_ options: ShareImageOptions) {
        guard options != self.options else { return }
        cancel(); self.options = options
    }
    func cancel() { generation = UUID(); image = nil; working = false; message = nil }
    func refresh() async {
        guard isCurrent, !working else { return }
        let epoch = generation, selected = options
        working = true; message = nil
        defer { if generation == epoch { working = false } }
        do {
            let result = try await render(selected)
            guard isCurrent, generation == epoch, !Task.isCancelled else { return }
            guard !result.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            image = result
        } catch {
            if isCurrent, generation == epoch, !Task.isCancelled { message = "Couldn't draw your card. Check your words and try again." }
        }
    }
}
