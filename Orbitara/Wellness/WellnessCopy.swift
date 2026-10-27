import Foundation

/// Copy is exported from Android's SoundSanctuaryScreen and VoidCopy by sync-wellness-copy.py.
struct WellnessCopy: Decodable {
    struct Tone: Decodable, Identifiable {
        let hz: Int
        let name: String
        let oneLine: String
        let moments: [String]
        let ritual: String
        let story: String
        let evidence: String
        let evidenceNote: String
        var id: Int { hz }
    }
    struct Line: Decodable {
        let start: Double
        let end: Double
        let text: String
    }
    let tones: [Tone]
    let timeline: [Line]
    static let shared: WellnessCopy? = {
        guard let url = Bundle.main.url(forResource: "wellness-copy", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WellnessCopy.self, from: data)
    }()
}
