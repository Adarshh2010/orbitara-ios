import Foundation
import Observation

nonisolated struct DailyReadingChoice: Decodable, Sendable {
    struct Option: Decodable, Identifiable, Sendable {
        let basis: String
        let label: String
        let sign: String?
        var id: String { basis }
    }
    let requested: String
    let selected: String
    let sign: String?
    let options: [Option]
}

nonisolated struct ReadingBasisGuideData: Decodable, Identifiable, Sendable {
    struct Section: Decodable, Sendable { let title: String; let body: String }
    let title: String
    let sections: [Section]
    let guideID: String
    var id: String { title }
}

/// A device preference, as on Android. Birth details and account information are not stored here.
@MainActor @Observable final class DailyReadingSelectionStore {
    private let defaults: UserDefaults
    private let key = "orbitara.today.readBasis"
    private(set) var saved: String?
    init(defaults: UserDefaults) { self.defaults = defaults; saved = defaults.string(forKey: key) }
    func select(_ basis: String) {
        guard basis != saved else { return }
        defaults.set(basis, forKey: key)
        saved = basis
    }
}
