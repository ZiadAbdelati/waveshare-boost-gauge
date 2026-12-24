import CryptoKit
import XCTest
import zlib
@testable import BoostGauge

final class FirmwareUpdateTests: XCTestCase {
    func testVersionAndImageChecks() throws {
        let release = GaugeRelease(tag_name: "v77.42.99", assets: [])
        XCTAssertTrue(release.newer(than: "77.9.99"))
        for version in ["v77.42.99", "78.42.99", "unknown", "1.0", "1..0", "77.42.98-dirty"] {
            XCTAssertFalse(release.newer(than: version))
        }
        var image = Data(repeating: 0, count: 112)
        image[0] = 0xe9
        image[48..<56] = Data("77.42.99".utf8)
        image[80..<91] = Data("boost_gauge".utf8)
        let hash = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        let sums = Data("\(hash)  boost_gauge.bin\n".utf8)
        try release.validate(image, sums: sums)
        XCTAssertThrowsError(try release.validate(image, sums: Data("\(hash)  boost_gauge_merged.bin".utf8)))
        XCTAssertThrowsError(try GaugeRelease(tag_name: "v77.42.100", assets: []).validate(image, sums: sums))
        image[1] = 1
        XCTAssertThrowsError(try release.validate(image, sums: sums))
    }

    func testLocalFirmwareImageValidation() throws {
        var image = Data(repeating: 0, count: 304)
        image[0] = 0xe9
        image[1] = 1
        image[12] = 9
        image[23] = 1
        image[29] = 1  // 256-byte first segment.
        image[32..<36] = Data([0x32, 0x54, 0xcd, 0xab])
        image[48..<53] = Data("7.8.9".utf8)
        image[80..<91] = Data("boost_gauge".utf8)

        func seal(_ bytes: Data) -> Data {
            var sealed = bytes
            sealed[303] = sealed[32..<288].reduce(0xef, ^)
            return sealed + Data(SHA256.hash(data: sealed))
        }
        var developmentImage = image
        let developmentVersion = "v7.7.4-9-gd095db6-dirty"
        developmentImage[48..<(48 + developmentVersion.utf8.count)] = Data(developmentVersion.utf8)
        XCTAssertEqual(try LocalFirmware.validate(seal(developmentImage)), developmentVersion)
        XCTAssertTrue(GaugeRelease.versionsMatch(developmentVersion, developmentVersion))
        XCTAssertFalse(GaugeRelease.versionsMatch(developmentVersion, "v7.7.4"))
        XCTAssertTrue(GaugeRelease.versionsMatch("v7.8.9", "7.8.9"))
        XCTAssertFalse(GaugeRelease(tag_name: developmentVersion, assets: []).newer(than: "7.7.0"))
        let valid = seal(image)
        XCTAssertEqual(try LocalFirmware.validate(valid), "7.8.9")
        for index in [0, 1, 12, 23, 28, 32, 48, 80] {
            var invalid = image
            invalid[index] ^= 0xff
            XCTAssertThrowsError(try LocalFirmware.validate(seal(invalid)), "offset \(index)")
        }
        var corrupt = valid
        corrupt[242] ^= 1
        XCTAssertThrowsError(try LocalFirmware.validate(corrupt))
        corrupt = valid
        corrupt[335] ^= 1
        XCTAssertThrowsError(try LocalFirmware.validate(corrupt))
        XCTAssertThrowsError(try LocalFirmware.validate(valid.dropLast()))
        XCTAssertThrowsError(try LocalFirmware.validate(valid + Data([0])))
        XCTAssertThrowsError(try LocalFirmware.validate(Data(count: LocalFirmware.maxSize + 1)))
    }

    func testWindowedTransfer() throws {
        let image = Data((0..<8193).map { UInt8(truncatingIfNeeded: $0) })
        XCTAssertThrowsError(try FirmwareTransfer(image: image, packetSize: 36))
        for size in [37, 182, 244, 512] {
            let transfer = try FirmwareTransfer(image: image, packetSize: size)
            XCTAssertNil(transfer.nextPacket())
            transfer.subscribed()
            let begin = try XCTUnwrap(transfer.nextPacket())
            XCTAssertEqual(begin, Data([1, 1, 32, 0, 0]) + Data(SHA256.hash(data: image)))
            XCTAssertNil(transfer.nextPacket())
            XCTAssertThrowsError(try transfer.accept(Data([0, 1, 0, 0, 0])))
            XCTAssertThrowsError(try transfer.accept(Data([2, 1, 0, 0, 0])))
            _ = try transfer.accept(Data([0, 0, 0, 0, 0]))
            var received = Data()
            while let packet = transfer.nextPacket() {
                XCTAssertLessThanOrEqual(packet.count, min(244, size))
                XCTAssertEqual(packet[0], 2)
                let offset = packet.dropFirst().prefix(4).reversed().reduce(0) { ($0 << 8) + Int($1) }
                XCTAssertEqual(offset, received.count)
                received.append(packet.dropFirst(5))
            }
            XCTAssertEqual(received, image.prefix(8192))
            _ = try transfer.accept(Data([0, 0, 32, 0, 0]))
            XCTAssertEqual(transfer.nextPacket(), Data([2, 0, 32, 0, 0, 0]))
            XCTAssertNil(transfer.nextPacket())
            XCTAssertFalse(try transfer.accept(Data([0, 1, 32, 0, 0])).finished)
            XCTAssertTrue(transfer.canCancel)
            XCTAssertEqual(transfer.nextPacket(), Data([3]))
            XCTAssertFalse(transfer.canCancel)
            XCTAssertTrue(try transfer.accept(Data([1, 1, 32, 0, 0])).finished)
        }
    }

    func testVersion2RawDeflateWindows() throws {
        var random: UInt32 = 1
        let prefix = (0..<1024).map { _ in
            random = 1_664_525 &* random &+ 1_013_904_223
            return UInt8(truncatingIfNeeded: random >> 24)
        }
        let original = Data(prefix) + Data(repeating: 0, count: 8192 - prefix.count)
        let image = original + Data([42])
        let transfer = try FirmwareTransfer(image: image, packetSize: 137)
        transfer.negotiate(deviceInfo: Data(#"{"ota":2}"#.utf8))
        transfer.subscribed()
        XCTAssertEqual(transfer.nextPacket(), Data([5, 1, 32, 0, 0]) + Data(SHA256.hash(data: image)))
        _ = try transfer.accept(Data([0, 0, 0, 0, 0]))
        var encoded = Data()
        var opcodes = [UInt8]()
        while let packet = transfer.nextPacket() {
            XCTAssertLessThanOrEqual(packet.count, 137)
            let offset = packet.dropFirst().prefix(4).reversed().reduce(0) { ($0 << 8) + Int($1) }
            XCTAssertEqual(offset, encoded.count)
            opcodes.append(packet[0])
            encoded.append(packet.dropFirst(5))
        }
        XCTAssertGreaterThan(opcodes.count, 1)
        XCTAssertTrue(opcodes.dropLast().allSatisfy { $0 == 2 })
        XCTAssertEqual(opcodes.last, 6)

        XCTAssertEqual(try inflateRaw(encoded, size: original.count), original)
        let encodedAck = withUnsafeBytes(of: UInt32(encoded.count).littleEndian) { Data([0]) + Data($0) }
        XCTAssertThrowsError(try transfer.accept(encodedAck))
        XCTAssertEqual(try transfer.accept(Data([0, 0, 32, 0, 0])).progress, 8192.0 / 8193.0)
        XCTAssertEqual(transfer.nextPacket(), Data([7, 0, 32, 0, 0, 42]))
        XCTAssertNil(transfer.nextPacket())
        _ = try transfer.accept(Data([0, 1, 32, 0, 0]))
        XCTAssertEqual(transfer.nextPacket(), Data([3]))
        XCTAssertTrue(try transfer.accept(Data([1, 1, 32, 0, 0])).finished)
    }

    private func inflateRaw(_ bytes: Data, size: Int) throws -> Data {
        var encoded = bytes
        var stream = z_stream()
        guard inflateInit2_(&stream, -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            XCTFail("Could not initialize raw zlib decoder")
            throw UpdateError("Could not initialize raw zlib decoder")
        }
        defer { inflateEnd(&stream) }
        var decoded = Data(count: size)
        let result = encoded.withUnsafeMutableBytes { (input: UnsafeMutableRawBufferPointer) in
            decoded.withUnsafeMutableBytes { (output: UnsafeMutableRawBufferPointer) in
                stream.next_in = input.bindMemory(to: UInt8.self).baseAddress
                stream.avail_in = UInt32(input.count)
                stream.next_out = output.bindMemory(to: UInt8.self).baseAddress
                stream.avail_out = UInt32(output.count)
                return inflate(&stream, Z_FINISH)
            }
        }
        XCTAssertEqual(result, Z_STREAM_END)
        XCTAssertEqual(stream.avail_in, 0)
        return decoded
    }

    func testVersion2RequiresNumericAdvertisementAndEnoughWriteCapacity() throws {
        for (size, advertisement, opcode) in [
            (136, #"{"ota":2}"#, UInt8(1)),
            (137, #"{"ota":"2"}"#, 1),
            (137, #"{"ota":2.5}"#, 1),
            (244, #"{"ota":3}"#, 1),
            (512, "{}", 1),
            (512, #"{"ota":2}"#, 5),
        ] {
            let transfer = try FirmwareTransfer(image: Data([42]), packetSize: size)
            transfer.negotiate(deviceInfo: Data(advertisement.utf8))
            transfer.subscribed()
            XCTAssertEqual(transfer.nextPacket()?.first, opcode)
            XCTAssertLessThanOrEqual(transfer.packetSize, 244)
        }
    }
    func testDeltaNegotiationAndShiftedBlock() throws {
        var random: UInt32 = 1
        let target = Data((0..<8192).map { _ in
            random = 1_664_525 &* random &+ 1_013_904_223
            return UInt8(truncatingIfNeeded: random >> 24)
        })
        let source = Data(repeating: 0, count: 47) + target
        let digest = SHA256.hash(data: source).map { String(format: "%02x", $0) }.joined()
        let base = FirmwareBase(image: source, digest: digest)
        let advert = Data(#"{"ota":2,"delta":1,"sha256":"\#(digest)"}"#.utf8)
        for (capacity, advertisement, opcode) in [
            (136, advert, UInt8(1)),
            (137, Data(#"{"ota":2,"delta":1,"sha256":"different"}"#.utf8), 5),
            (137, Data(#"{"ota":2,"delta":"1","sha256":"\#(digest)"}"#.utf8), 5),
            (137, advert, 8),
        ] {
            let transfer = try FirmwareTransfer(image: target + Data([42]), packetSize: capacity, base: base)
            transfer.negotiate(deviceInfo: advertisement)
            transfer.subscribed()
            let begin = try XCTUnwrap(transfer.nextPacket())
            XCTAssertEqual(begin.first, opcode)
            if opcode == 8 {
                XCTAssertEqual(begin.count, 69)
                XCTAssertEqual(begin.suffix(32), Data(SHA256.hash(data: source)))
                _ = try transfer.accept(Data([0, 0, 0, 0, 0]))
                let delta = try XCTUnwrap(transfer.nextPacket())
                XCTAssertEqual(delta.prefix(9), Data([9, 0, 0, 0, 0, 47, 0, 0, 0]))
                XCTAssertLessThan(delta.count, 137)
                let patch = try inflateRaw(Data(delta.dropFirst(9)), size: target.count)
                XCTAssertEqual(Data(zip(source.dropFirst(47), patch).map { $0 ^ $1 }), target)
                _ = try transfer.accept(Data([0, 0, 32, 0, 0]))
                XCTAssertEqual(transfer.nextPacket(), Data([7, 0, 32, 0, 0, 42]))
            }
        }
    }

    func testDeltaBaseCacheEvictsAndFallsBack() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = FirmwareBaseCache(directory: directory)
        var images: [Data] = []
        var digests: [String] = []
        for index in 1...6 {
            var image = Data(repeating: 0, count: 304)
            image[0] = 0xe9
            image[1] = 1
            image[12] = 9
            image[23] = 1
            image[29] = 1
            image[32..<36] = Data([0x32, 0x54, 0xcd, 0xab])
            image[48..<53] = Data("7.8.9".utf8)
            image[80..<91] = Data("boost_gauge".utf8)
            image[180] = UInt8(index)
            image[303] = image[32..<288].reduce(0xef, ^)
            image += Data(SHA256.hash(data: image))
            images.append(image)
            let digest = await cache.digest(of: image)
            digests.append(digest)
            await cache.remember(image)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: Double(index))],
                                                   ofItemAtPath: directory.appending(path: digest + ".bin").path)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).count, 5)
        let evicted = await cache.resolve(version: "7.8.9", digest: digests[0], excluding: "") { _, _ in nil }
        XCTAssertNil(evicted)
        let cached = await cache.resolve(version: "7.8.9", digest: digests[5], excluding: "") { _, _ in
            XCTFail("A verified cache hit should skip the network")
            return nil
        }
        XCTAssertEqual(cached?.image, images[5])
        let identical = await cache.resolve(version: "7.8.9", digest: digests[5], excluding: digests[5]) { _, _ in
            XCTFail("An identical target should skip delta lookup")
            return nil
        }
        XCTAssertNil(identical)
        try Data([42]).write(to: directory.appending(path: digests[5] + ".bin"))
        let wrongDownload = await cache.resolve(version: "7.8.9", digest: digests[5], excluding: "") { _, _ in images[4] }
        XCTAssertNil(wrongDownload)
        let exactDownload = await cache.resolve(version: "7.8.9", digest: digests[5], excluding: "") { _, _ in images[5] }
        XCTAssertEqual(exactDownload?.image, images[5])
    }

}
