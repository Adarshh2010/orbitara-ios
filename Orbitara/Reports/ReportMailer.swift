import Foundation

/// After a report is written, its PDF goes to the reader's own email too
/// (backend POST /report-email → lifecycleService.reportEmail). Best effort: the report is
/// already open and saved on the phone, so a failed email only changes the line shown.
@MainActor
enum ReportMailer {
    /// Returns the line to show under the report, or nil when nothing could be sent.
    static func send(_ document: ReportDocument, uid: String) async -> String? {
        guard let url = try? ReportPDF.export(document, uid: uid),
              let data = try? Data(contentsOf: url) else { return nil }
        defer { try? FileManager.default.removeItem(at: url) }
        return await post(data: data, title: document.title)
    }

    /// A PDF already made (the natal chart from Chart Studio), sent once per report [key].
    static func sendOnce(pdf url: URL, title: String, key: String, uid: String) async {
        let mark = "reportMailed.\(uid).\(key)"
        guard !UserDefaults.standard.bool(forKey: mark), let data = try? Data(contentsOf: url) else { return }
        if await post(data: data, title: title) != nil { UserDefaults.standard.set(true, forKey: mark) }
    }

    private static func post(data: Data, title: String) async -> String? {
        let body: [String: Any] = [
            "title": title,
            "filename": "Orbitara – \(title)",
            "pdf": data.base64EncodedString(),
        ]
        guard let response = await BackendClient.send("/report-email", method: "POST", json: body, timeout: 60),
              response.status == 200 else { return nil }
        let email = (try? JSONSerialization.jsonObject(with: response.data) as? [String: Any])?["email"] as? String
        return email.map { "📩 We’ve also emailed the PDF to \($0)." } ?? "📩 We’ve also emailed the PDF to you."
    }
}
