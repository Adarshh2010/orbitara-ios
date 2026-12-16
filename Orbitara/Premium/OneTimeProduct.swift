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
        case .partnerChange: "Change my person"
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

    /// The buy button names only the action (Android 83838a94); the price sits in full above it.
    var buyTitle: String {
        switch self {
        case .compatibilityReport: "Get this match"
        case .partnerChange: "Get one more change"
        case .natalChart: "Get my birth chart"
        case .year2027: "Get your 2027"
        }
    }
    /// What follows "₹449, paid once." beside the button.
    var priceDetail: String? {
        switch self {
        case .natalChart: "Your whole chart, yours to keep."
        case .year2027, .compatibilityReport: "Yours to keep."
        case .partnerChange: nil
        }
    }

    var isConsumable: Bool { self == .compatibilityReport || self == .partnerChange }
}
