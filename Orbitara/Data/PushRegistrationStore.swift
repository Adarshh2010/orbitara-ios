import Foundation

/// Captures the signed-in owner across permission/token callbacks. Never persists or logs tokens.
@MainActor final class PushRegistrationStore {
    private let owner: () -> String?
    private let permission: () async -> Bool
    private let token: () async -> String?
    private let upload: (String, String) async -> Void
    private let prepare: () async -> Bool
    private let activate: () -> Void
    private let providedIsCurrent: (String) -> Bool
    private var generation = UUID()

    init(owner: @escaping () -> String?, permission: @escaping () async -> Bool,
         token: @escaping () async -> String?, upload: @escaping (String, String) async -> Void,
         prepare: @escaping () async -> Bool = { true }, activate: @escaping () -> Void = {},
         providedIsCurrent: @escaping (String) -> Bool = { _ in true }) {
        self.owner = owner; self.permission = permission; self.token = token; self.upload = upload
        self.prepare = prepare; self.activate = activate; self.providedIsCurrent = providedIsCurrent
    }

    func refresh(providedToken: String? = nil) async {
        let ticket = UUID()
        generation = ticket
        guard let account = owner(), !account.isEmpty else { return }
        guard await permission(), current(ticket, account: account) else { return }
        guard await prepare(), current(ticket, account: account) else { return }
        activate()
        guard current(ticket, account: account) else { return }
        let value: String?
        if let providedToken, providedIsCurrent(providedToken) { value = providedToken }
        else { value = await token() }
        guard let value, current(ticket, account: account), Self.valid(value) else { return }
        await upload(account, value)
    }

    func cancel() { generation = UUID() }

    private func current(_ ticket: UUID, account: String) -> Bool {
        !Task.isCancelled && ticket == generation && owner() == account
    }

    private static func valid(_ token: String) -> Bool {
        !token.isEmpty && token.count <= 4096 && !token.contains(where: \.isWhitespace) &&
            !token.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }
}
