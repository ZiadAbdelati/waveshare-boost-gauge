import Compression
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

private final class FirmwareDownloadLimit: NSObject, URLSessionDownloadDelegate, Sendable {
    let limit: Int
    init(_ limit: Int) { self.limit = limit }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > limit || totalBytesExpectedToWrite > limit {
            downloadTask.cancel()
        }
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

    private static func fetch(_ path: String, limit: Int, session: URLSession = .shared, timeout: TimeInterval = 45) async throws -> Data {
        guard let url = URL(string: path) else { throw UpdateError("Invalid release URL.") }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        let (file, response) = try await session.download(for: request, delegate: FirmwareDownloadLimit(limit))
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

    static func deltaBase(version installed: String, digest: String) async throws -> Data? {
        guard let version = version(installed) else { return nil }
        let tag = "v" + version.map(String.init).joined(separator: ".")
        let base = "https://github.com/\(repository)/releases/download/\(tag)/"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 4
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let release = Self(tag_name: tag, assets: [])
        let sums = try await fetch(base + "SHA256SUMS", limit: 65_536, session: session, timeout: 3)
        guard release.checksums(sums) == [digest] else { return nil }
        let image = try await fetch(base + filename, limit: LocalFirmware.maxSize, session: session, timeout: 3)
        try release.validate(image, sums: sums)
        return image
    }

    func validate(_ image: Data, sums: Data) throws {
        let hash = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        // ESP-IDF app descriptor after image and first segment headers.
        guard checksums(sums) == [hash],
              let embedded = Self.imageVersion(image),
              let version = Self.version(tag_name), Self.version(embedded) == version
        else { throw UpdateError("Firmware checksum, model or version mismatch. Installation blocked.") }
    }

    private func checksums(_ sums: Data) -> [String] {
        var entries = [String]()
        for line in String(decoding: sums, as: UTF8.self).split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count == 2 else { continue }
            let filename = String(parts[1])
            if filename == Self.filename || filename == "*" + Self.filename {
                entries.append(parts[0].lowercased())
            }
        }
        return entries
    }
}

struct FirmwareCapabilities: Decodable {
    let ota: Int?
    private let delta: Int?
    private let sha256: String?

    var runningDigest: String? {
        guard let sha256, sha256.utf8.count == 64,
              sha256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return sha256
    }

    var deltaDigest: String? { ota == 2 && delta == 1 ? runningDigest : nil }

    private enum CodingKeys: String, CodingKey { case ota, delta, sha256 }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        ota = try? values.decode(Int.self, forKey: .ota)
        delta = try? values.decode(Int.self, forKey: .delta)
        sha256 = try? values.decode(String.self, forKey: .sha256)
    }
}

actor FirmwareBaseCache {
    static let shared = FirmwareBaseCache(directory: URL.cachesDirectory.appending(path: "FirmwareBases"))
    let directory: URL

    init(directory: URL) { self.directory = directory }

    func digest(of image: Data) -> String {
        SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
    }

    func resolve(version: String, digest expected: String, excluding target: String,
                 download: (String, String) async throws -> Data? = GaugeRelease.deltaBase) async -> FirmwareBase? {
        guard expected != target, expected.utf8.count == 64,
              expected.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        let file = directory.appending(path: expected + ".bin")
        if let handle = try? FileHandle(forReadingFrom: file) {
            defer { try? handle.close() }
            if let image = try? handle.read(upToCount: LocalFirmware.maxSize + 1),
               let base = verified(image, digest: expected) {
                try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
                return base
            }
            try? FileManager.default.removeItem(at: file)
        }
        guard let image = try? await download(version, expected),
              let base = verified(image, digest: expected) else { return nil }
        save(image, digest: expected)
        return base
    }

    func remember(_ image: Data) {
        guard (try? LocalFirmware.validate(image)) != nil else { return }
        save(image, digest: digest(of: image))
    }

    private func verified(_ image: Data, digest expected: String) -> FirmwareBase? {
        guard image.count <= LocalFirmware.maxSize, digest(of: image) == expected,
              (try? LocalFirmware.validate(image)) != nil else { return nil }
        return FirmwareBase(image: image, digest: expected)
    }

    private func save(_ image: Data, digest: String) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try image.write(to: directory.appending(path: digest + ".bin"), options: .atomic)
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey],
                                                                    options: .skipsHiddenFiles)
            let dates = files.filter { $0.pathExtension == "bin" }.map {
                ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
            }
            for (file, _) in dates.sorted(by: { $0.1 > $1.1 }).dropFirst(5) {
                try? FileManager.default.removeItem(at: file)
            }
        } catch { }
    }
}

struct FirmwareBase: Sendable {
    let image: Data
    let digest: String
    private let offsets: [UInt64: Int]

    init(image: Data, digest: String) {
        self.image = Data(image)
        self.digest = digest
        // One fingerprint every 32 bytes. Exclude repeated keys so padding and
        // common instruction sequences cannot dominate candidate selection.
        self.offsets = image.withUnsafeBytes { bytes in
            var index = [UInt64: Int](minimumCapacity: bytes.count / 32)
            for offset in stride(from: 0, to: max(0, bytes.count - 7), by: 32) {
                let key = bytes.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
                index[key] = index[key] == nil ? offset : -1
            }
            return index
        }
    }

    func candidates(for target: Data, at offset: Int) -> [Int] {
        let last = image.count - target.count
        var votes: [Int: Int] = [:]
        target.withUnsafeBytes { bytes in
            for position in stride(from: 0, to: max(0, bytes.count - 7), by: 257) {
                for probe in position..<min(position + 32, bytes.count - 7) {
                    let key = bytes.loadUnaligned(fromByteOffset: probe, as: UInt64.self)
                    guard let match = offsets[key], match >= 0 else { continue }
                    let source = match - probe
                    if (0...max(0, last)).contains(source), source <= last, source != offset {
                        votes[source, default: 0] += 1
                    }
                }
            }
        }
        let shifted = votes.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        return (offset <= last ? [offset] : []) + shifted.prefix(2).map(\.key)
    }

    func xor(_ target: Data, source: Int) -> Data {
        var patch = Data(count: target.count)
        patch.withUnsafeMutableBytes { (output: UnsafeMutableRawBufferPointer) in
            target.withUnsafeBytes { (targetBytes: UnsafeRawBufferPointer) in
                image.withUnsafeBytes { (sourceBytes: UnsafeRawBufferPointer) in
                    for i in 0..<output.count {
                        output[i] = targetBytes[i] ^ sourceBytes[source + i]
                    }
                }
            }
        }
        return patch
    }
}

// Confined to BleTransport's serial queue. Advance only on gauge-confirmed boundaries.
final class FirmwareTransfer {
    let image: Data
    let packetSize: Int
    private var offset = 0
    private var boundary = 0
    private var block = Data()
    private var encodedOffset = 0
    private var terminalOpcode: UInt8 = 2
    private let base: FirmwareBase?
    private var deltaEnabled = false
    private var version2 = false
    private var phase = Phase.subscribe
    private enum Phase { case subscribe, begin, data, ack, end, result }

    init(image: Data, packetSize: Int, base: FirmwareBase? = nil) throws {
        guard packetSize >= 37 else { throw UpdateError("Bluetooth packet size too small. Reconnect and retry.") }
        self.packetSize = min(packetSize, 244)
        self.image = image
        self.base = base
    }

    var canCancel: Bool { phase != .result }
    var hasBegun: Bool { phase != .subscribe && phase != .begin }
    var canUseVersion2: Bool { packetSize >= 137 }

    func negotiate(deviceInfo: Data?) {
        guard phase == .subscribe, canUseVersion2, let deviceInfo else { return }
        let capabilities = try? JSONDecoder().decode(FirmwareCapabilities.self, from: deviceInfo)
        version2 = capabilities?.ota == 2
        deltaEnabled = base.map { $0.digest == capabilities?.deltaDigest } ?? false
    }

    private static func deflate(_ bytes: Data) -> Data? {
        guard bytes.count > 1 else { return nil }
        // Apple's COMPRESSION_ZLIB emits raw RFC 1951 DEFLATE.
        var encoded = Data(count: bytes.count - 1)
        let count = encoded.withUnsafeMutableBytes { output in
            bytes.withUnsafeBytes { input in
                compression_encode_buffer(
                    output.bindMemory(to: UInt8.self).baseAddress!, output.count,
                    input.bindMemory(to: UInt8.self).baseAddress!, input.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard count > 0 else { return nil }
        encoded.count = count
        return encoded
    }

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
            let begin = header(deltaEnabled ? 8 : (version2 ? 5 : 1), image.count) + Data(SHA256.hash(data: image))
            guard deltaEnabled, let base else { return begin }
            let digits = Array(base.digest.utf8)
            func nibble(_ byte: UInt8) -> UInt8 { byte < 58 ? byte - 48 : byte - 87 }
            return begin + Data(stride(from: 0, to: 64, by: 2).map { nibble(digits[$0]) << 4 | nibble(digits[$0 + 1]) })
        case .data:
            let start = encodedOffset
            encodedOffset = min(start + packetSize - 5, block.count)
            var opcode: UInt8 = 2
            let wireOffset = offset + start
            if encodedOffset == block.count {
                opcode = terminalOpcode
                offset = boundary
                phase = .ack
            }
            return header(opcode, wireOffset) + block[block.startIndex + start..<block.startIndex + encodedOffset]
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
        if phase == .data {
            let raw = image[(image.startIndex + offset)..<(image.startIndex + boundary)]
            let encoded = version2 ? Self.deflate(raw) : nil
            block = encoded ?? raw
            terminalOpcode = version2 ? (encoded == nil ? 7 : 6) : 2
            if deltaEnabled, let base {
                for source in base.candidates(for: raw, at: offset) {
                    guard let delta = Self.deflate(base.xor(raw, source: source)),
                          delta.count + 4 < block.count else { continue }
                    block = withUnsafeBytes(of: UInt32(source).littleEndian) { Data($0) } + delta
                    terminalOpcode = 9
                }
            }
            encodedOffset = 0
        }
        return (false, Double(offset) / Double(image.count))
    }
}
