import Foundation
import OrbitaraCore

enum DailyReadingPresentationBridge {
    static func present(_ reading: DailyReading, day: String) -> DailyReadingViewData? {
        let raw = DailyReadingPresentation.shared.presentJson(text: reading.text, colour: reading.luckyColor,
            embrace: reading.embrace, release: reading.release, day: day)
        return try? JSONDecoder().decode(DailyReadingViewData.self, from: Data(raw.utf8))
    }
}
