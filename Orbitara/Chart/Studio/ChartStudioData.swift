import CoreGraphics
import Foundation

nonisolated struct StudioCatalog: Decodable, Sendable {
    struct Page: Decodable, Equatable, Identifiable, Sendable {
        let id: String; let label: String; let inches: String; let width: Int; let height: Int
        var bounds: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }
    }
    struct Stock: Decodable, Equatable, Identifiable, Sendable {
        let id: String; let label: String; let blurb: String
        let paper: String; let ink: String; let accent: String; let subtle: String
        var isLight: Bool { id == "Ivory" }
    }
    let sizes: [Page]
    let stocks: [Stock]
}

nonisolated struct ChartBirthRecord: Decodable, Equatable, Sendable {
    let name: String; let born: String; let place: String; let coordinates: String?; let note: String?
    let sunLabel: String; let moonLabel: String; let risingLabel: String
    let sun: String; let moon: String; let rising: String
}

nonisolated struct ChartPosterSpec: Equatable, Sendable {
    let chart: ChartSnapshot
    let record: ChartBirthRecord
    let page: StudioCatalog.Page
    let stock: StudioCatalog.Stock

    var valid: Bool {
        page.width > 0 && page.width <= 2000 && page.height > 0 && page.height <= 2500 &&
        record.sun == chart.sun && record.moon == (chart.moon ?? "Unconfirmed") && record.rising == (chart.rising ?? "Unknown") &&
        !record.name.isEmpty && !record.born.isEmpty && !chart.planets.isEmpty
    }
}

