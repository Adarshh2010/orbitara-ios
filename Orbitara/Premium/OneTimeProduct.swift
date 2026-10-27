import Foundation

/// Identifiers shared with Android and the existing RevenueCat webhook.
nonisolated enum OneTimeProduct: String, CaseIterable, Identifiable, Codable, Sendable {
    case compatibilityReport = "orbitara_compatibility_report"
    case partnerChange = "orbitara_partner_change"
    case natalChart = "orbitara_natal_chart_lifetime"
    case year2027 = "orbitara_forecast_2027"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .compatibilityReport: "Compatibility report"
        case .partnerChange: "Change your person"
        case .natalChart: "Your Birth Chart"
        case .year2027: "Your 2027"
        }
    }
    var detail: String {
        switch self {
        case .compatibilityReport: "One report for one couple. Yours to keep, read and download."
        case .partnerChange: "One extra change. Your current person stays until you save someone new."
        case .natalChart: "Your birth chart reading, unlocked for your account. Read it, keep it and download it."
        case .year2027: "Your personal guide to 2027, month by month. Read it, keep it and download it."
        }
    }

    var isConsumable: Bool { self == .compatibilityReport || self == .partnerChange }
}
