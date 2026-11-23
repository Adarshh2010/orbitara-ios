import Foundation
import OrbitaraCore

/// The active Android submit rule, using its shared question classifier.
enum AskPersonAccess {
    static func requiresPerson(category: String, question: String) -> Bool {
        category.caseInsensitiveCompare("Partner") == .orderedSame ||
        category.caseInsensitiveCompare("Compatibility") == .orderedSame ||
        AskQuestionBank.shared.isAboutSpecificPerson(question: question)
    }
    static var hasPerson: Bool { YourPersonStore.shared.current != nil }
    static func refresh() async -> Bool { await YourPersonStore.shared.refresh() }
}
