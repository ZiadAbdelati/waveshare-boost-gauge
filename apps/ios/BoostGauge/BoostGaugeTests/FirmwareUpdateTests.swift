import CryptoKit
import XCTest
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
}
