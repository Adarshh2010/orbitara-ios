import Foundation

/// A separate, read-only route. Never retry through the generation endpoint on 404/offline.
@MainActor struct PublishedReadingService {
    let base: URL?
    var session: URLSession = .shared
    var token: String?
    var clientID: String?

    func fetch(sign: String, date: String) async -> PublishedReading? {
        guard let base, var url = URLComponents(url: base.appending(path: "horoscope/published"), resolvingAgainstBaseURL: false) else { return nil }
        url.queryItems = [URLQueryItem(name: "sign", value: sign.lowercased()), URLQueryItem(name: "date", value: date)]
        guard let address = url.url else { return nil }
        var request = URLRequest(url: address, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let clientID { request.setValue(clientID, forHTTPHeaderField: "x-client-id") }
        request.setValue(String(TimeZone.current.secondsFromGMT() / 60), forHTTPHeaderField: "x-timezone-offset")
        guard let (data, response) = try? await session.data(for: request), !Task.isCancelled,
              (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 262_144,
              let reading = try? JSONDecoder().decode(PublishedReading.self, from: data), reading.isPublished else { return nil }
        return reading
    }
}
