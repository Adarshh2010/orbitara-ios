import Foundation
import OrbitaraCore

enum DailyReadingPresentationBridge {
    static func present(_ reading: DailyReading, picks: DailyReading?, day: String) -> DailyReadingViewData? {
        let raw = DailyReadingPresentation.shared.presentJson(text: reading.text, colour: picks?.luckyColor ?? "",
            embrace: picks?.embrace ?? [], release: picks?.release ?? [], day: picks == nil ? "" : day)
        return try? JSONDecoder().decode(DailyReadingViewData.self, from: Data(raw.utf8))
    }
}
