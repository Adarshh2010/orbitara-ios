import Foundation

nonisolated enum ReportKind: String, Codable, CaseIterable, Sendable {
    case compatibility, natal, year2027
    var title: String {
        switch self { case .compatibility: "Compatibility report"; case .natal: "Your Birth Chart"; case .year2027: "Your 2027" }
    }
    var product: OneTimeProduct {
        switch self { case .compatibility: .compatibilityReport; case .natal: .natalChart; case .year2027: .year2027 }
    }
}

@MainActor protocol PreparedReport {
    var kind: ReportKind { get }
    var payload: [String: Any] { get }
    var key: String { get }
    var preview: ReportDocument { get }
    func document(prose: [String: Any]?) -> ReportDocument?
}

/// Content only. Calculations and wording come from the shared Android report builder.
nonisolated struct ReportDocument: Codable, Equatable, Sendable {
    struct Section: Codable, Equatable, Identifiable, Sendable {
        let id: String
        let title: String
        let eyebrow: String?
        let subtitle: String?
        let blocks: [Block]
    }
    struct Block: Codable, Equatable, Sendable {
        struct Row: Codable, Equatable, Sendable {
            let label: String
            let value: String
        }
        let kind: String
        let text: String?
        let lead: Bool?
        let italic: Bool?
        let title: String?
        let items: [String]?
        let rows: [Row]?

        var plainText: String {
            switch kind {
            case "paragraph": text ?? ""
            case "checklist": ([title].compactMap { $0 } + (items ?? []).map { "• " + $0 }).joined(separator: "\n\n")
            case "table": ([title].compactMap { $0 } + (rows ?? []).map { $0.label + ": " + $0.value }).joined(separator: "\n")
            default: ""
            }
        }
    }
    let title: String
    let subtitle: String
    let eyebrow: String
    let dateLine: String
    let frameNote: String
    let provenance: [String]
    let sections: [Section]
    var kind: ReportKind? = nil
    var subject: String? = nil
    var reportKind: ReportKind { kind ?? .compatibility }

    var isComplete: Bool {
        let required: Set<String>
        switch reportKind {
        case .compatibility:
            required = ["glance", "flows", "opening", "attraction", "feelings", "talking", "love", "friction", "long-run", "together", "questions", "letter"]
        case .natal:
            required = ["glance", "big_three", "balance", "gifts", "planet_sun", "area_love", "area_work", "area_money", "letter"]
        case .year2027:
            required = Set(["glance", "key-dates", "opening", "threads", "area-love", "area-work", "area-money", "area-growth", "priorities", "letter"] + (1...12).map { String(format: "month-%02d", $0) })
        }
        return required.isSubset(of: Set(sections.map(\.id))) && sections.allSatisfy { !$0.blocks.isEmpty }
    }

    var preview: ReportDocument {
        ReportDocument(title: title, subtitle: subtitle, eyebrow: eyebrow, dateLine: dateLine,
                       frameNote: frameNote, provenance: provenance, sections: Array(sections.prefix(2)), kind: kind, subject: subject)
    }
}
