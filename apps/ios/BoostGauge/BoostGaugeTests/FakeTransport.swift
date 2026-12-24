import Foundation
@testable import BoostGauge

class FakeTransport: GaugeTransport {
    let transportKind = "FAKE"

    var responses: [String: Resp] = [:]
    /// Responses consumed in order by successive calls to the same path, before
    /// falling back to `responses[path]`. Lets a test script a 409 followed by a
    /// 200 retry on one route.
    var responseQueues: [String: [Resp]] = [:]
    var stream: AsyncStream<Result<Data, Error>>?
    // Theme, config and state GETs arrive concurrently.
    private let lock = NSLock()
    private var requests: [(method: String, path: String, body: [String: Any]?)] = []
    var recordedMethods: [String] { lock.withLock { requests.map { $0.method } } }
    var recordedPaths: [String] { lock.withLock { requests.map { $0.path } } }
    var recordedBodies: [[String: Any]] { lock.withLock { requests.compactMap { $0.body } } }

    func get(_ path: String) async throws -> Resp {
        lock.withLock { requests.append(("GET", path, nil)) }
        guard let response = responses[path] else {
            throw URLError(.resourceUnavailable)
        }
        return response
    }

    func send(_ method: String, path: String, body: [String: Any]) async throws -> Resp {
        lock.withLock { requests.append((method, path, body)) }
        if var queue = responseQueues[path], !queue.isEmpty {
            let response = queue.removeFirst()
            responseQueues[path] = queue
            return response
        }
        guard let response = responses[path] else {
            throw URLError(.resourceUnavailable)
        }
        return response
    }

    func readLogSamples(limit: Int) async throws -> [LogSample] {
        let response = try await get("logs?limit=\(limit)")
        return try JSONDecoder().decode(LogResponse.self, from: response.body).samples
    }

    func liveStatusStream() -> AsyncStream<Result<Data, Error>> {
        stream ?? AsyncStream { $0.finish() }
    }

    func disconnect() {}

    static func resp(_ status: Int, _ object: [String: Any]) -> Resp {
        Resp(status: status, body: try! JSONSerialization.data(withJSONObject: object))
    }

    static func resp(_ status: Int, _ string: String) -> Resp {
        Resp(status: status, body: Data(string.utf8))
    }
}
