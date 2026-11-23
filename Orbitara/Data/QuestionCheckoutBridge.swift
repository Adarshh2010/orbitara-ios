import Foundation

extension QuestionCheckout {
    static func live() -> QuestionCheckout {
        QuestionCheckout(storage: QuestionCheckoutStorage(directory:
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Orbitara/QuestionCheckouts", isDirectory: true)),
            legacy: { UserDefaults.standard.data(forKey: legacyKey($0)) })
    }
    static func legacyKey(_ uid: String) -> String { "orbitara.questionPurchase.pending." + uid }
}
