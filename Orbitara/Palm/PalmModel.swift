import Foundation
import Observation

@MainActor
@Observable
final class PalmModel {
    enum NoticeKind { case retry, allowance, signIn, pro, rejected }
    struct Notice { let kind: NoticeKind; let text: String }
    private(set) var photo: PalmPhoto?
    private(set) var reading: PalmReading?
    private(set) var isLoading = false
    private(set) var notice: Notice?
    private(set) var session: PalmSession?
    private var generation = UUID()
    private var task: Task<Void, Never>?
    private var owner = ""
    var isForCurrentAccount: Bool { owner == AuthService.shared.accountKey }

    func restore() {
        cancel()
        owner = AuthService.shared.accountKey
        photo = nil; reading = nil; notice = nil; session = nil
        guard AuthService.shared.isSignedIn, let value = PalmSessionStore.load(uid: owner) else { return }
        session = value
        photo = value.photo
        if let response = value.response { reading = PalmReadingBridge.parse(response) }
        if reading == nil { notice = Notice(kind: .retry, text: "An unfinished reading is waiting. Check it before starting another one.") }
    }

    func usePhoto(_ value: PalmPhoto) {
        guard !isLoading, session == nil else { return }
        owner = AuthService.shared.accountKey
        photo = value; reading = nil; notice = nil
    }

    /// The only path that creates a new chargeable request, after the user's send confirmation.
    func begin(profile: UserProfile) {
        guard !isLoading, session == nil, let photo else { return }
        guard AuthService.shared.isSignedIn else {
            notice = Notice(kind: .signIn, text: "Log in from Profile before sending your palm photo.")
            return
        }
        owner = AuthService.shared.accountKey
        let value = PalmSession(owner: owner, requestID: UUID().uuidString.lowercased(), createdAt: .now,
            photo: photo, userName: String(profile.name.prefix(40)), gender: String(profile.gender.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20)),
            goal: String(profile.coreFocus.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)), response: nil)
        guard PalmSessionStore.save(value) else {
            notice = Notice(kind: .retry, text: "Couldn’t prepare this reading on your phone. Please try again.")
            return
        }
        session = value
        send()
    }

    func retry() {
        guard !isLoading, reading == nil, session != nil, notice?.kind != .rejected else { return }
        send()
    }

    func startOver() {
        cancel()
        if !owner.isEmpty { PalmSessionStore.clear(uid: owner) }
        photo = nil; reading = nil; notice = nil; session = nil
    }

    func cancel() { generation = UUID(); task?.cancel(); task = nil; isLoading = false }
    func expireIfNeeded() {
        if let session, !session.isUsable(owner: AuthService.shared.accountKey) { startOver() }
    }
    func showPhotoError(_ text: String) { notice = Notice(kind: .rejected, text: text) }

    private func send() {
        guard let session, session.owner == AuthService.shared.accountKey, AuthService.shared.isSignedIn else { return }
        guard session.isUsable(owner: AuthService.shared.accountKey) else {
            notice = Notice(kind: .rejected, text: "This photo session has expired. Start over to prepare a new reading.")
            return
        }
        let epoch = generation
        isLoading = true
        notice = nil
        task = Task {
            defer { if epoch == generation { isLoading = false } }
            guard !Task.isCancelled, epoch == generation, session.owner == AuthService.shared.accountKey,
                  AuthService.shared.isSignedIn else { return }
            let response = await BackendClient.send("palmistry", method: "POST", json: session.body, timeout: 65, expectedAccount: session.owner)
            guard !Task.isCancelled, epoch == generation, session.owner == AuthService.shared.accountKey else { return }
            guard let response else {
                notice = Notice(kind: .retry, text: "We couldn’t confirm this reading. Check again when you’re online before starting another one.")
                return
            }
            let object = (try? JSONSerialization.jsonObject(with: response.data)) as? [String: Any] ?? [:]
            if let account = object["account"] as? [String: Any] { AccountState.shared.apply(account) }
            if response.status == 200, let result = PalmReadingBridge.parse(response.data) {
                reading = result
                var saved = session
                saved.response = try? JSONEncoder().encode(result)
                self.session = saved
                if !PalmSessionStore.save(saved) {
                    notice = Notice(kind: .retry, text: "Your reading is ready, but it couldn’t be saved on this phone. Keep this page open to read it.")
                }
                return
            }
            switch response.status {
            case 401: notice = Notice(kind: .signIn, text: "Sign in again to get your palm reading.")
            case 402: notice = Notice(kind: .allowance, text: "You’re out of questions. Check your balance or get more questions before retrying this reading.")
            case 403: notice = Notice(kind: .pro, text: "Palm reading is part of Orbitara Pro for this account.")
            case 400: notice = Notice(kind: .rejected, text: "That photo couldn’t be read. Please start over and choose a clear photo of your open palm.")
            case 409: notice = Notice(kind: .retry, text: "This request was already processed, but its reading isn’t available yet. Check again shortly or contact support before starting another reading.")
            case 429:
                notice = Notice(kind: object["code"] as? String == "pro_daily_cap" ? .allowance : .retry,
                    text: object["code"] as? String == "pro_daily_cap" ? "Today’s Pro questions are used. Check your balance before trying again." : "That’s a lot at once. Please check this reading again in a minute.")
            default: notice = Notice(kind: .retry, text: "The reading couldn’t be completed. Please check this reading again shortly, or contact support.")
            }
        }
    }
}
