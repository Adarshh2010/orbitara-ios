import Foundation
import OrbitaraCore

enum PalmReadingBridge {
    static func parse(_ data: Data) -> PalmReading? {
        guard let json = String(data: data, encoding: .utf8),
              let canonical = PalmReadingContract.shared.normalize(raw: json) else { return nil }
        return try? JSONDecoder().decode(PalmReading.self, from: Data(canonical.utf8))
    }
    static func canRead(_ area: PalmArea, isPro: Bool) -> Bool {
        PalmReadingAccess.shared.canRead(area: area.rawValue, isPro: isPro)
    }
}
