import Foundation

/// Authenticated calls bind their body, token and client ID to one coherent Firebase session.
@MainActor enum BackendClient {
    struct Measurement { let owner: String; let path: String; let status: Int; let milliseconds: Int }
    static var measure: (Measurement) -> Void = { _ in }
    struct Response {
        let status: Int
        let data: Data
        let retryAfterSeconds: Int?
        init(status: Int, data: Data, retryAfterSeconds: Int? = nil) {
            self.status = status
            self.data = data
            self.retryAfterSeconds = retryAfterSeconds
        }
    }

    static func send(_ path: String, method: String = "GET", json: [String: Any]? = nil,
                     timeout: TimeInterval = 30, expectedAccount: String? = nil,
                     shouldSend: () -> Bool = { true }) async -> Response? {
        guard !Task.isCancelled, shouldSend(), let base = BackendConfig.url else { return nil }
        let body: Data?
        if let json {
            guard JSONSerialization.isValidJSONObject(json), let encoded = try? JSONSerialization.data(withJSONObject: json) else { return nil }
            body = encoded
        } else { body = nil }
        guard let initial = await AuthService.shared.authorizeBackend(expectedAccount: expectedAccount) else { return nil }
        let proof = initial.proof
        for attempt in 0..<2 {
            guard shouldSend(), AuthService.shared.isCurrentBackendSession(proof) else { return nil }
            let receipt: AuthTokenReceipt
            if attempt == 0 { receipt = initial }
            else {
                guard let refreshed = await AuthService.shared.refreshBackendSession(proof), refreshed.proof == proof else { return nil }
                receipt = refreshed
            }
            var request = URLRequest(url: base.appending(path: path), timeoutInterval: timeout)
            request.httpMethod = method
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            if let body { request.httpBody = body; request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
            guard await addStandardHeaders(to: &request, receipt: receipt),
                  shouldSend(), AuthService.shared.isCurrentBackendSession(proof) else { return nil }
            let started = Date()
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  !Task.isCancelled, let http = response as? HTTPURLResponse else {
                if path != "events", AuthService.shared.isCurrentBackendSession(proof) {
                    measure(Measurement(owner: proof.identity.key, path: path, status: -1, milliseconds: Int(Date().timeIntervalSince(started) * 1000)))
                }
                return nil
            }
            guard AuthService.shared.isCurrentBackendSession(proof) else {
                // Deletion can itself remove the SDK user before the server reply lands. A
                // confirmed erasure can complete for its original owner, never a new account.
                if path == "account-data", method == "DELETE", expectedAccount == proof.identity.key,
                   (200..<300).contains(http.statusCode), AuthService.shared.canReceiveAccountErasure(proof),
                   let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   value["success"] as? Bool == true, value["authDeleted"] as? Bool == true {
                    return Response(status: http.statusCode, data: data)
                }
                return nil
            }
            if path != "events" {
                measure(Measurement(owner: proof.identity.key, path: path, status: http.statusCode, milliseconds: Int(Date().timeIntervalSince(started) * 1000)))
            }
            if http.statusCode == 401, attempt == 0 { continue }
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After")?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return Response(status: http.statusCode, data: data, retryAfterSeconds: retryAfter.flatMap { Int($0) })
        }
        return nil
    }

    /// Fresh installs read public defaults without Auth creation. Existing users retain their
    /// targeted flags/variants through a coherent optional token.
    static func appConfiguration(timeout: TimeInterval = 20) async -> Response? {
        guard !Task.isCancelled, let base = BackendConfig.url else { return nil }
        var request = URLRequest(url: base.appending(path: "app-config"), timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let authorization = await AuthService.shared.configurationAuthorization()
        let stillCurrent: @MainActor () -> Bool
        switch authorization {
        case .unavailable: return nil
        case .publicRead:
            stillCurrent = { AuthService.shared.canReadPublicConfiguration }
            request.setValue(ClientID.installation, forHTTPHeaderField: "x-client-id")
            if let appCheck = await AppCheckSetup.token() { request.setValue(appCheck, forHTTPHeaderField: "X-Firebase-AppCheck") }
            request.setValue(String(TimeZone.current.secondsFromGMT() / 60), forHTTPHeaderField: "x-timezone-offset")
        case .session(let receipt):
            stillCurrent = { AuthService.shared.isCurrentBackendSession(receipt.proof) }
            guard await addStandardHeaders(to: &request, receipt: receipt) else { return nil }
        }
        guard stillCurrent(), let (data, response) = try? await URLSession.shared.data(for: request),
              !Task.isCancelled, let http = response as? HTTPURLResponse else { return nil }
        guard stillCurrent() else { return nil }
        return Response(status: http.statusCode, data: data)
    }

    static func deleteAccountData(expectedAccount: String) async -> AccountErasureReceipt? {
        guard let response = await send("account-data", method: "DELETE", expectedAccount: expectedAccount),
              (200..<300).contains(response.status),
              let json = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              json["success"] as? Bool == true else { return nil }
        return json["authDeleted"] as? Bool == true ? .accountErased : .dataErased
    }

    private static func addStandardHeaders(to request: inout URLRequest, receipt: AuthTokenReceipt) async -> Bool {
        let proof = receipt.proof
        guard AuthService.shared.isCurrentBackendSession(proof) else { return false }
        request.setValue("Bearer \(receipt.token)", forHTTPHeaderField: "Authorization")
        if let appCheck = await AppCheckSetup.token() { request.setValue(appCheck, forHTTPHeaderField: "X-Firebase-AppCheck") }
        guard AuthService.shared.isCurrentBackendSession(proof) else { return false }
        if request.url?.lastPathComponent == "ask", let limited = await AppCheckSetup.limitedUseToken() {
            request.setValue(limited, forHTTPHeaderField: "X-Firebase-AppCheck-Limited")
        }
        guard AuthService.shared.isCurrentBackendSession(proof) else { return false }
        request.setValue(proof.identity.key, forHTTPHeaderField: "x-client-id")
        request.setValue(String(TimeZone.current.secondsFromGMT() / 60), forHTTPHeaderField: "x-timezone-offset")
        return true
    }
}
