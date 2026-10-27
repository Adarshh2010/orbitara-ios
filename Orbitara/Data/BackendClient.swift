import Foundation

/// Calls to the Orbitara backend that need the reader's session (Android: data/BackendApiClient.kt).
///
/// Every call carries the headers Android sends: the Firebase ID token as a Bearer token (an
/// anonymous one before sign-up), `x-client-id` for fair rate limiting, and the time zone offset.
/// App Check is monitor-only on the server for now; the iPhone adds App Attest once the Apple
/// Developer account is set up (see PORTING.md).
@MainActor enum BackendClient {
    struct Measurement { let owner: String; let path: String; let status: Int; let milliseconds: Int }
    static var measure: (Measurement) -> Void = { _ in }
    struct Response {
        let status: Int
        let data: Data
    }

    /// Sends a request to [path] under the backend URL. Nil when there is no backend URL or the
    /// network failed; otherwise the status and body, whatever the status. A 401 is retried once
    /// with a freshly forced token.
    static func send(_ path: String, method: String = "GET", json: [String: Any]? = nil, timeout: TimeInterval = 30, expectedAccount: String? = nil) async -> Response? {
        guard let base = BackendConfig.url else { return nil }
        let body = json.flatMap { try? JSONSerialization.data(withJSONObject: $0) }
        for attempt in 0 ..< 2 {
            if let expectedAccount, expectedAccount != AuthService.shared.accountKey || !AuthService.shared.isSignedIn { return nil }
            var request = URLRequest(url: base.appending(path: path), timeoutInterval: timeout)
            request.httpMethod = method
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            if let body {
                request.httpBody = body
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            await addStandardHeaders(to: &request)
            // Token lookup can suspend while the reader changes accounts. Never upload an
            // account-bound body with the next person's token, including on a 401 retry.
            if let expectedAccount, expectedAccount != AuthService.shared.accountKey || !AuthService.shared.isSignedIn { return nil }
            let started = Date(), reportingOwner = AuthService.shared.accountKey
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let http = response as? HTTPURLResponse
            else {
                if path != "events", !Task.isCancelled, reportingOwner == AuthService.shared.accountKey {
                    measure(Measurement(owner: reportingOwner, path: path, status: -1, milliseconds: Int(Date().timeIntervalSince(started) * 1000)))
                }
                return nil
            }
            if path != "events", !Task.isCancelled, reportingOwner == AuthService.shared.accountKey {
                measure(Measurement(owner: reportingOwner, path: path, status: http.statusCode, milliseconds: Int(Date().timeIntervalSince(started) * 1000)))
            }
            if http.statusCode == 401, attempt == 0, await AuthService.shared.forceRefresh() { continue }
            return Response(status: http.statusCode, data: data)
        }
        return nil
    }

    /// DELETE /account-data: the server removes the reader's whole tree before Auth deletes them.
    static func deleteAccountData(expectedAccount: String) async -> AccountErasureReceipt? {
        guard let response = await send("account-data", method: "DELETE", expectedAccount: expectedAccount),
              (200 ..< 300).contains(response.status),
              let json = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              json["success"] as? Bool == true else { return nil }
        return json["authDeleted"] as? Bool == true ? .accountErased : .dataErased
    }

    private static func addStandardHeaders(to request: inout URLRequest) async {
        if let token = await AuthService.shared.idToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let appCheck = await AppCheckSetup.token() {
            request.setValue(appCheck, forHTTPHeaderField: "X-Firebase-AppCheck")
        }
        // Calls that spend money also carry a single-use token, as on Android.
        if request.url?.lastPathComponent == "ask", let limited = await AppCheckSetup.limitedUseToken() {
            request.setValue(limited, forHTTPHeaderField: "X-Firebase-AppCheck-Limited")
        }
        request.setValue(ClientID.current, forHTTPHeaderField: "x-client-id")
        let offsetMinutes = TimeZone.current.secondsFromGMT() / 60
        request.setValue(String(offsetMinutes), forHTTPHeaderField: "x-timezone-offset")
    }
}

/// What the backend's rate limiter keys on (Android: ClientIdProvider): the Firebase uid, so one
/// person is one budget across reinstalls, or a per-install id before there is one. Not a secret.
@MainActor enum ClientID {
    private static let key = "orbitara.installId"

    static var current: String {
        if AuthService.shared.user != nil { return AuthService.shared.accountKey }
        if let existing = UserDefaults.standard.string(forKey: key), !existing.isEmpty { return existing }
        let id = UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: key)
        return id
    }
}
