import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class FirmwareUpdater: ObservableObject {
    @Published private(set) var release: GaugeRelease?
    @Published private(set) var image: Data?
    @Published private(set) var checking = false
    @Published private(set) var busy = false
    @Published private(set) var importing = false
    @Published private(set) var local: LocalFirmware?
    @Published private(set) var localMessage = ""
    @Published private(set) var releaseMessage = ""

    struct Installation {
        let image: Data
        let version: String
        let filename: String?
        let installed: String
        let transport: BleTransport

        var isReinstall: Bool {
            filename != nil && GaugeRelease.versionsMatch(version, installed)
        }

        var warning: String {
            var warning = "Park first and keep the gauge powered. Wi-Fi and OBD will pause. Wait for the two-finger tap prompt on your phone."
            if let filename {
                warning += "\n\n\(isReinstall ? "Reinstall" : "Install") \(filename) (\(version)) only if you trust its source. Local files are not verified against GitHub."
                if let target = GaugeRelease.version(version), let current = GaugeRelease.version(installed) {
                    if target.lexicographicallyPrecedes(current) {
                        warning += "\n\nThis downgrade may remove Bluetooth firmware updates. You may need Wi-Fi to update again."
                    }
                } else {
                    warning += "\n\nVersion order is unknown. This installation may remove Bluetooth firmware updates. You may need Wi-Fi to update again."
                }
            }
            return warning
        }
    }
    @Published private(set) var progress: Double?
    @Published private(set) var message = ""

    @Published private(set) var cancellable: BleTransport?

    func check(on session: AppSession) async {
        guard !busy, !checking else { return }
        checking = true
        defer { checking = false }
        releaseMessage = "Checking GitHub…"
        do {
            let latest = try await GaugeRelease.latest()
            if release?.tag_name != latest.tag_name { image = nil }
            release = latest
            releaseMessage = ""
            if image == nil, let ble = session.transport as? BleTransport, ble.supportsOTA,
               session.connectionState == .connected, let version = session.bleInfo?.firmware,
               latest.newer(than: version) {
                try await fetchImage(latest)
            }
        } catch { releaseMessage = error.localizedDescription }
    }

    func download() async {
        guard !busy, !checking, let release else { return }
        checking = true
        defer { checking = false }
        do { try await fetchImage(release) }
        catch { releaseMessage = error.localizedDescription }
    }

    private func fetchImage(_ release: GaugeRelease) async throws {
        releaseMessage = "Downloading and verifying firmware…"
        image = try await release.download()
        releaseMessage = "Download verified."
    }

    func importFile(_ selection: Result<URL, Error>) async {
        guard !busy, !importing else { return }
        importing = true
        local = nil
        localMessage = ""
        message = ""
        defer { importing = false }
        do {
            let url = try selection.get()
            local = try await Task.detached(priority: .userInitiated) {
                try LocalFirmware.read(url)
            }.value
        } catch {
            localMessage = error.localizedDescription
        }
    }

    func clearFile() {
        guard !busy, !importing else { return }
        local = nil
        localMessage = ""
        message = ""
    }

    func installation(on session: AppSession, fromFile: Bool) -> Installation? {
        guard !busy, !importing, session.connectionState == .connected,
              let ble = session.transport as? BleTransport, ble.supportsOTA,
              let installed = session.bleInfo?.firmware, !installed.isEmpty else { return nil }
        if fromFile {
            guard let local else { return nil }
            return Installation(image: local.image, version: local.version, filename: local.filename,
                                installed: installed, transport: ble)
        }
        guard !checking, let release, let image, release.newer(than: installed) else { return nil }
        return Installation(image: image, version: release.tag_name, filename: nil,
                            installed: installed, transport: ble)
    }

    func install(_ candidate: Installation, on session: AppSession) async {
        let ble = candidate.transport
        guard !busy, !importing, session.connectionState == .connected,
              session.transport as? BleTransport === ble,
              let peer = session.lastPeerID() else {
            message = "The gauge connection changed. Confirm the update again."
            return
        }
        busy = true
        let wasDisabled = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            busy = false
            progress = nil
            cancellable = nil
            UIApplication.shared.isIdleTimerDisabled = wasDisabled
        }
        message = "Preparing Bluetooth…"
        do {
            let current = try await ble.readDeviceInfo()
            let currentVersion = current.firmware
            guard GaugeRelease.versionsMatch(currentVersion, candidate.installed),
                  session.transport as? BleTransport === ble else {
                message = "The gauge firmware or connection changed. Confirm the update again."
                await session.refreshBleInfo()
                return
            }
            let cache = FirmwareBaseCache.shared
            let targetDigest = await cache.digest(of: candidate.image)
            var base: FirmwareBase?
            if let sourceDigest = current.firmwareCapabilities?.deltaDigest, await ble.supportsDeltaWrites {
                base = await cache.resolve(version: currentVersion, digest: sourceDigest, excluding: targetDigest)
            }
            guard session.transport as? BleTransport === ble, session.lastPeerID() == peer else {
                message = "The gauge connection changed. Confirm the update again."
                return
            }
            let acknowledged = try await ble.installFirmware(candidate.image, base: base, began: {
                guard self.busy else { return }
                self.cancellable = ble
                self.message = "Tap the gauge with two fingers within 15 seconds to authorize."
            }) { value in
                guard self.busy else { return }
                if value == 1 { self.cancellable = nil }
                self.progress = value
                self.message = value == 1 ? "Validating on gauge…" : "Keep this app open and the gauge powered."
            }
            progress = nil
            message = "Checking for restart…"
            // The gauge waits one second after SUCCESS before restarting. Give
            // normal disconnect handling a head start, then retire any stale link.
            let deadline = ContinuousClock.now + .seconds(45)
            try await Task.sleep(for: .seconds(2))
            session.reconnectAfterFirmwareUpdate(from: ble, peer: peer)
            while ContinuousClock.now < deadline {
                try await Task.sleep(for: .seconds(1))
                guard session.lastPeerID() == peer else { break }
                guard session.connectionState == .connected,
                      let restored = session.transport as? BleTransport, restored !== ble,
                      let info = try? await restored.readDeviceInfo(), !info.firmware.isEmpty,
                      session.transport as? BleTransport === restored, session.lastPeerID() == peer else { continue }
                let version = info.firmware
                let runningDigest = info.firmwareCapabilities?.runningDigest
                if !GaugeRelease.versionsMatch(version, candidate.version) {
                    message = "Gauge reported \(version) after reconnecting. Check the update."
                } else if let runningDigest, runningDigest != targetDigest {
                    message = "Gauge reported a different firmware checksum after reconnecting. Check the update."
                } else if acknowledged || !GaugeRelease.versionsMatch(candidate.version, currentVersion)
                            || (runningDigest == targetDigest && current.firmwareCapabilities?.runningDigest.map { $0 != targetDigest } == true) {
                    await cache.remember(candidate.image)
                    message = "Installed \(candidate.version)."
                } else {
                    message = "Reinstall unconfirmed. The gauge reported the same version and the final acknowledgment was lost."
                }
                return
            }
            message = "Installation unconfirmed. Reconnect to check the firmware version."
        } catch is CancellationError {
            message = "Update cancelled. You can restart the transfer."
        } catch {
            message = "\(error.localizedDescription) Reconnect and retry if needed."
        }
    }
}

struct FirmwareSection: View {
    @ObservedObject var updater: FirmwareUpdater
    @EnvironmentObject private var session: AppSession
    @State private var confirm = false
    @State private var candidate: FirmwareUpdater.Installation?
    @State private var choosingFile = false

    private func confirmInstallation(fromFile: Bool) {
        candidate = updater.installation(on: session, fromFile: fromFile)
        confirm = candidate != nil
    }

    var body: some View {
        Section("Firmware update") {
            if updater.local == nil {
                Button("Check for updates") { Task { await updater.check(on: session) } }
                    .disabled(updater.busy || updater.checking)
                if let release = updater.release {
                    LabeledContent("Latest release", value: release.tag_name)
                    if !updater.busy, !updater.checking, let ble = session.transport as? BleTransport, session.connectionState == .connected {
                        if !ble.supportsOTA {
                            Text("Install a Bluetooth-capable release over Wi-Fi once to enable updates here.")
                        } else if let installed = session.bleInfo?.firmware, !installed.isEmpty {
                            if GaugeRelease.version(installed) == nil {
                                Text("This build’s version can’t be compared with GitHub releases.")
                            } else if !release.newer(than: installed) {
                                Text("Firmware is up to date.")
                            } else if updater.image == nil {
                                Button("Download firmware") { Task { await updater.download() } }
                            } else {
                                Button("Install via Bluetooth") { confirmInstallation(fromFile: false) }
                            }
                        } else {
                            Button("Retry reading gauge version") { Task { await session.refreshBleInfo() } }
                        }
                    } else if !updater.busy && !updater.checking {
                        if updater.image == nil {
                            Button("Download firmware") { Task { await updater.download() } }
                        }
                        Text("Connect to your gauge via Bluetooth to install.")
                    }
                }
                if !updater.releaseMessage.isEmpty {
                    Text(updater.releaseMessage).font(.callout)
                }
            }
            Button("Choose firmware file…") { choosingFile = true }
                .disabled(updater.busy || updater.importing)
            if let local = updater.local {
                LabeledContent("Firmware file", value: local.filename)
                LabeledContent("File version", value: local.version)
                LabeledContent("File size", value: local.image.count.formatted(.byteCount(style: .file)))
                if !updater.busy && !updater.importing {
                    Button("Clear firmware file") { updater.clearFile() }
                    if updater.installation(on: session, fromFile: true) != nil {
                        Button("Install via Bluetooth") { confirmInstallation(fromFile: true) }
                    } else if session.connectionState == .connected, let ble = session.transport as? BleTransport {
                        if ble.supportsOTA {
                            Button("Retry reading gauge version") { Task { await session.refreshBleInfo() } }
                        } else {
                            Text("Install a Bluetooth-capable release over Wi-Fi once to enable updates here.")
                        }
                    } else {
                        Text("Connect to your gauge via Bluetooth to install.")
                    }
                }
            }
            if !updater.localMessage.isEmpty {
                Text(updater.localMessage).font(.callout)
            }
            if let progress = updater.progress {
                ProgressView(value: progress) { Text(progress, format: .percent) }
            } else if updater.busy || updater.importing {
                ProgressView()
            }
            if !updater.message.isEmpty {
                Text(updater.message).font(.callout)
            }
            if let ble = updater.cancellable {
                Button("Cancel update", role: .destructive) { ble.cancelFirmware() }
            }
        }
        .fileImporter(isPresented: $choosingFile,
                      allowedContentTypes: [UTType(filenameExtension: "bin") ?? .data]) { result in
            Task { await updater.importFile(result) }
        }
        .alert(candidate?.isReinstall == true ? "Reinstall firmware?" : "Install firmware?",
               isPresented: $confirm, presenting: candidate) { candidate in
            Button(candidate.isReinstall ? "Reinstall" : "Install") { Task { await updater.install(candidate, on: session) } }
            Button("Cancel", role: .cancel) {}
        } message: { candidate in
            Text(candidate.warning)
        }
    }
}
