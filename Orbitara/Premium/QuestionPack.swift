import Foundation

/// Store identifiers and display quantities match Android CreditCatalog and backend pricing.js.
nonisolated enum QuestionPack: String, CaseIterable, Identifiable, Codable, Sendable {
    case starter = "orbitara_questions_4_"
    case seeker = "orbitara_questions_12"
    case devoted = "orbitara_questions_20"
    case luminary = "orbitara_questions_40"

    var id: String { rawValue }
    var questions: Int {
        switch self {
        case .starter: 4
        case .seeker: 12
        case .devoted: 20
        case .luminary: 40
        }
    }
}
