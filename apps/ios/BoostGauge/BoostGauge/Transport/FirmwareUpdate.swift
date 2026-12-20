import CryptoKit
import Foundation

struct UpdateError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct GaugeRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let size: Int
    }
    let tag_name: String
    let assets: [Asset]
    private static let repository = "ZiadAbdelati/waveshare-boost-gauge"
    static let filename = "boost_gauge.bin"

    static func version(_ text: String) -> [Int]? {
        let parts = (text.first == "v" ? text.dropFirst() : text[...])
            .split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) && Int($0) != nil })
        else { return nil }
        return parts.compactMap { Int($0) }
    }

    func newer(than installed: String) -> Bool {
        guard let current = Self.version(installed), let latest = Self.version(tag_name) else { return false }
        return current.lexicographicallyPrecedes(latest)
    }

    private static func fetch(_ path: String, limit: Int) async throws -> Data {
        guard let url = URL(string: path) else { throw UpdateError("Invalid release URL.") }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
        let (file, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https", let length = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              (1...limit).contains(length) else {
            throw UpdateError("Couldn’t fetch the GitHub release. Check Internet access and try again.")
        }
        return try Data(contentsOf: file)
    }

    static func latest() async throws -> Self {
        let data = try await fetch("https://api.github.com/repos/\(repository)/releases/latest", limit: 1_048_576)
        let release = try JSONDecoder().decode(Self.self, from: data)
        guard version(release.tag_name) != nil else { throw UpdateError("Unrecognized release version.") }
        return release
    }

    func download() async throws -> Data {
        guard Self.version(tag_name) != nil, let asset = assets.first(where: { $0.name == Self.filename }),
              (112...4_194_304).contains(asset.size), assets.contains(where: { $0.name == "SHA256SUMS" })
        else { throw UpdateError("Release is missing compatible firmware or checksums.") }
        let base = "https://github.com/\(Self.repository)/releases/download/\(tag_name)/"
        let sums = try await Self.fetch(base + "SHA256SUMS", limit: 65_536)
        let image = try await Self.fetch(base + Self.filename, limit: asset.size)
        guard image.count == asset.size else { throw UpdateError("Incomplete firmware download.") }
        try validate(image, sums: sums)
        return image
    }

    func validate(_ image: Data, sums: Data) throws {
        let hash = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        var entries = [String]()
        for line in String(decoding: sums, as: UTF8.self).split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count == 2 else { continue }
            let filename = String(parts[1])
            if filename == Self.filename || filename == "*" + Self.filename {
                entries.append(parts[0].lowercased())
            }
        }
        // ESP-IDF app descriptor after image and first segment headers.
        guard entries == [hash],
              image.count >= 112, image[0] == 0xe9,
              image[80..<112].prefix(while: { $0 != 0 }).elementsEqual("boost_gauge".utf8),
              let version = Self.version(tag_name),
              Self.version(String(decoding: image[48..<80].prefix(while: { $0 != 0 }), as: UTF8.self)) == version
        else { throw UpdateError("Firmware checksum, model or version mismatch. Installation blocked.") }
    }
}

// Confined to BleTransport's serial queue. Advance only on gauge-confirmed boundaries.
final class FirmwareTransfer {
    let image: Data
    let packetSize: Int
    private var offset = 0
    private var boundary = 0
    private var phase = Phase.subscribe
    private enum Phase { case subscribe, begin, data, ack, end, result }

    init(image: Data, packetSize: Int) throws {
        guard packetSize >= 37 else { throw UpdateError("Bluetooth packet size too small. Reconnect and retry.") }
        self.packetSize = min(packetSize, 244)
        self.image = image
    }

    var canCancel: Bool { phase != .result }

    func subscribed() {
        if phase == .subscribe { phase = .begin }
    }

    func nextPacket() -> Data? {
        func header(_ command: UInt8, _ value: Int) -> Data {
            withUnsafeBytes(of: UInt32(value).littleEndian) { Data([command]) + Data($0) }
        }
        switch phase {
        case .begin:
            phase = .ack
            return header(1, image.count) + Data(SHA256.hash(data: image))
        case .data:
            let start = offset
            offset = min(offset + packetSize - 5, boundary)
            if offset == boundary { phase = .ack }
            return header(2, start) + image[start..<offset]
        case .end:
            phase = .result
            return Data([3])
        default: return nil
        }
    }

    func accept(_ data: Data) throws -> (finished: Bool, progress: Double) {
        let invalid = UpdateError("Unexpected gauge response. Retry the transfer.")
        guard data.count == 5 else { throw invalid }
        let value = Int(data.dropFirst().reversed().reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
        if data[0] == 2 { throw UpdateError("Gauge rejected the update (code \(value)).") }
        guard value == offset else { throw invalid }
        if phase == .result && data[0] == 1 { return (true, 1) }
        guard phase == .ack && data[0] == 0 else { throw invalid }
        boundary = min(image.count, offset + 8192)
        phase = offset == image.count ? .end : .data
        return (false, Double(offset) / Double(image.count))
    }
}
