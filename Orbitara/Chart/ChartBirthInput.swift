import Foundation

nonisolated struct ChartBirthInput: Codable, Equatable, Sendable {
    let name: String
    let year: String
    let month: Int
    let day: Int
    let time: String
    let zone: String?
    let latitude: Double?
    let longitude: Double?
}
