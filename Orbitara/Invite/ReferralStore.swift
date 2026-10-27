import CryptoKit
import Foundation
import Observation

enum ReferralClaimResult {
    case applied(account: Data, reward: Int)
    case alreadyApplied(account: Data)
    case rejected(String)
    case retry
}

/// Codes and retry intent only. All rewards come from the server's account response.
@MainActor @Observable
final class ReferralStore {
    private(set) var owner = ""
    private(set) var code: String?
    private(set) var pendingCode: String?
    private(set) var isWorking = false
    private(set) var message: String?
    private let defaults: UserDefaults
    private let account: () -> String
    private let signedIn: () -> Bool
    private let normalize: (String) -> String?
    private let register: (String) async -> String?
    private let claim: (String, String) async -> ReferralClaimResult
    private let applyAccount: (Data) -> Void
    private var generation = UUID()
    private var boundSignedIn = false
    private let unboundKey = "orbitara.invite.unbound"

    var isForCurrentAccount: Bool { owner == account() && boundSignedIn == signedIn() }

    var incomingCode: String? {
        if signedIn() { return isForCurrentAccount ? pendingCode : nil }
        return defaults.string(forKey: unboundKey).flatMap(normalize)
    }

    init(defaults: UserDefaults, account: @escaping () -> String, signedIn: @escaping () -> Bool,
         normalize: @escaping (String) -> String?, register: @escaping (String) async -> String?,
         claim: @escaping (String, String) async -> ReferralClaimResult, applyAccount: @escaping (Data) -> Void) {
        self.defaults = defaults; self.account = account; self.signedIn = signedIn; self.normalize = normalize
        self.register = register; self.claim = claim; self.applyAccount = applyAccount
        reset()
    }

    func reset() {
        guard owner != account() || boundSignedIn != signedIn() else { return }
        generation = UUID(); owner = account(); isWorking = false; message = nil
        boundSignedIn = signedIn()
        code = signedIn() ? defaults.string(forKey: key("code", owner)).flatMap(normalize) : nil
        pendingCode = signedIn() ? defaults.string(forKey: key("pending", owner)).flatMap(normalize) : nil
        bindIncoming()
    }

    @discardableResult
    func capture(_ raw: String) -> Bool {
        reset()
        guard let valid = normalize(raw) else { message = "Check the invite code and try again."; return false }
        if signedIn() {
            guard !defaults.bool(forKey: key("used", owner)) else { message = "This account has already used an invite."; return false }
            guard code != valid else { message = "Use a friend's code, rather than your own."; return false }
            if let pendingCode, pendingCode != valid {
                message = "An invite is waiting to be checked. Try it again before using another code."; return false
            }
            pendingCode = valid
            defaults.set(valid, forKey: key("pending", owner))
        } else if defaults.string(forKey: unboundKey) == nil {
            defaults.set(valid, forKey: unboundKey)
        }
        message = nil
        return true
    }

    func loadCode() async {
        reset()
        guard signedIn(), !isWorking else { return }
        if code != nil { return }
        let uid = owner, epoch = generation
        isWorking = true
        defer { if generation == epoch { isWorking = false } }
        let value = await register(uid)
        guard uid == account(), signedIn(), epoch == generation, !Task.isCancelled else { return }
        guard let value = value.flatMap(normalize) else {
            message = "Your invite couldn't be prepared. Check your connection and try again."; return
        }
        code = value
        defaults.set(value, forKey: key("code", uid))
    }

    func apply(_ raw: String) async {
        guard !isWorking, capture(raw) else { return }
        await resumePending()
    }

    func resumePending() async {
        reset()
        guard signedIn(), !isWorking else { return }
        bindIncoming()
        guard let pendingCode else { return }
        let uid = owner, epoch = generation
        isWorking = true
        defer { if generation == epoch { isWorking = false } }
        let result = await claim(uid, pendingCode)
        guard uid == account(), signedIn(), epoch == generation, !Task.isCancelled else { return }
        switch result {
        case .applied(let account, let reward):
            applyAccount(account)
            finish(uid: uid, used: true)
            message = "Your friend's invite worked. \(reward) free questions were added to your account."
        case .alreadyApplied(let account):
            applyAccount(account)
            finish(uid: uid, used: true)
            message = "This account has already used an invite. Your current balance is up to date."
        case .rejected(let message):
            finish(uid: uid, used: false)
            self.message = message
        case .retry:
            message = "We couldn't check the invite just now. It's saved for this account; try again when you're connected."
        }
    }

    func signedOut() {
        defaults.removeObject(forKey: key("code", owner))
        generation = UUID(); owner = ""; boundSignedIn = false; code = nil; pendingCode = nil; message = nil; isWorking = false
    }

    /// Account deletion removes retry/used metadata; ordinary logout keeps it for that reader.
    func clearAccount(uid: String) {
        for part in ["code", "pending", "used"] { defaults.removeObject(forKey: key(part, uid)) }
        if owner == uid {
            generation = UUID(); code = nil; pendingCode = nil; message = nil; isWorking = false
        }
    }

    private func finish(uid: String, used: Bool) {
        defaults.removeObject(forKey: key("pending", uid)); pendingCode = nil
        if used { defaults.set(true, forKey: key("used", uid)) }
    }
    private func bindIncoming() {
        if signedIn(), !defaults.bool(forKey: key("used", owner)), pendingCode == nil,
           let waiting = defaults.string(forKey: unboundKey).flatMap(normalize) {
            pendingCode = waiting
            defaults.set(waiting, forKey: key("pending", owner))
            defaults.removeObject(forKey: unboundKey)
        }
    }
    private func key(_ part: String, _ uid: String) -> String {
        let digest = SHA256.hash(data: Data(uid.utf8)).map { String(format: "%02x", $0) }.joined()
        return "orbitara.invite.\(part).\(digest)"
    }
}
