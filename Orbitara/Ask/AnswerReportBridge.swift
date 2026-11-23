import FirebaseAuth
import FirebaseFirestore

@MainActor enum AnswerReportBridge {
    static func submit(_ payload: AnswerReportPayload, session: ProfileSessionLease) async -> Bool {
        guard ProfileStore.shared.isCurrent(session),
              AuthService.shared.deletingAccount != session.owner,
              let user = AuthService.shared.user, user.uid == session.owner,
              Auth.auth().currentUser?.uid == user.uid else { return false }
        var data: [String: Any] = payload.fields.mapValues { $0 as Any }
        data["createdAt"] = FieldValue.serverTimestamp()
        let reports = Firestore.firestore().collection("users").document(session.owner).collection("answer_reports")
        return await withCheckedContinuation { continuation in
            // Completion is the server acknowledgement, not the local/offline cache write.
            _ = reports.addDocument(data: data) { error in
                continuation.resume(returning: error == nil)
            }
        }
    }
}
