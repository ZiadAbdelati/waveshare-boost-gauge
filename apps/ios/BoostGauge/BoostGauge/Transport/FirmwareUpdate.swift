import CryptoKit
import Foundation

struct UpdateError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct LocalFirmware {
    static let maxSize = 4_194_304
    let filename: String
    let version: String
    let image: Data

    static func read(_ url: URL) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var result: Result<Self, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { file in
            result = Result {
                guard file.pathExtension.lowercased() == "bin",
                      try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                    throw UpdateError("Choose a firmware .bin file.")
                }
                let handle = try FileHandle(forReadingFrom: file)
                defer { try? handle.close() }
                let image = try handle.read(upToCount: maxSize + 1) ?? Data()
                return Self(filename: url.lastPathComponent, version: try validate(image), image: image)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw UpdateError("Couldn’t read the firmware file.") }
        return try result.get()
    }

    static func validate(_ data: Data) throws -> String {
        let invalid = UpdateError("Choose a complete ESP32-S3 Boost Gauge application image.")
        guard (288...maxSize).contains(data.count) else {
            throw UpdateError("Firmware is incomplete or exceeds the 4 MiB update slot.")
        }
        // Use offsets relative to the file, even if the caller supplies a Data slice.
        let image = Data(data)
        guard image[0] == 0xe9, (1...16).contains(image[1]), image[12] == 9, image[13] == 0,
              image[23] == 1, image[32..<36].elementsEqual([0x32, 0x54, 0xcd, 0xab]),
              let version = GaugeRelease.imageVersion(image),
              version.range(of: #"^[A-Za-z0-9][A-Za-z0-9._+\-]{0,30}\z"#, options: .regularExpression) != nil
        else { throw invalid }
        var cursor = 24
        var checksum: UInt8 = 0xef
        for segment in 0..<Int(image[1]) {
            guard cursor + 8 <= image.count else { throw invalid }
            let length = (0..<4).reduce(0) { $0 | (Int(image[cursor + 4 + $1]) << (8 * $1)) }
            cursor += 8
            guard length % 4 == 0, length <= image.count - cursor,
                  segment != 0 || length >= 256 else { throw invalid }
            for byte in image[cursor..<(cursor + length)] { checksum ^= byte }
            cursor += length
        }
        let checksumOffset = cursor | 15
        guard image.count == checksumOffset + 33, image[checksumOffset] == checksum,
              SHA256.hash(data: image.prefix(checksumOffset + 1))
                .elementsEqual(image.suffix(32)) else { throw invalid }
        return version
    }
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

    static func versionsMatch(_ lhs: String, _ rhs: String) -> Bool {
        if let left = version(lhs), let right = version(rhs) { return left == right }
        return lhs == rhs
    }

    static func imageVersion(_ image: Data) -> String? {
        guard image.count >= 112, image[0] == 0xe9 else { return nil }
        func field(_ range: Range<Int>) -> String? {
            let bytes = image[range]
            guard let end = bytes.firstIndex(of: 0) else { return nil }
            return String(bytes: bytes[..<end], encoding: .utf8)
        }
        guard field(80..<112) == "boost_gauge" else { return nil }
        return field(48..<80)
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
              let embedded = Self.imageVersion(image),
              let version = Self.version(tag_name), Self.version(embedded) == version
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
