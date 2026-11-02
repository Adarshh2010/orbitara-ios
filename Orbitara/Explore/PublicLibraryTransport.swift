import Foundation

nonisolated enum PublicLibraryTransport {
    /// Keep the bounded byte loop off the UI actor and propagate caller cancellation.
    static func fetch(_ request: URLRequest, session: URLSession = .shared) async -> String? {
        let work = Task.detached(priority: .utility) { () -> String? in
            do {
                let (bytes, response) = try await session.bytes(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200, response.expectedContentLength <= 1_048_576 else { return nil }
                var data = Data()
                if response.expectedContentLength > 0 { data.reserveCapacity(Int(response.expectedContentLength)) }
                for try await byte in bytes {
                    guard !Task.isCancelled, data.count < 1_048_576 else { return nil }
                    data.append(byte)
                }
                return String(data: data, encoding: .utf8)
            } catch { return nil }
        }
        return await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
    }
}
