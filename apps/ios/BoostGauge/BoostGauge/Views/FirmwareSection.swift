import SwiftUI

@MainActor
final class FirmwareUpdater: ObservableObject {
    @Published private(set) var release: GaugeRelease?
    @Published private(set) var image: Data?
    @Published private(set) var busy = false
    @Published private(set) var progress: Double?
    @Published private(set) var message = ""

    @Published private(set) var cancellable: BleTransport?

    func check(on session: AppSession) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        message = "Checking GitHub…"
        do {
            let latest = try await GaugeRelease.latest()
            if release?.tag_name != latest.tag_name { image = nil }
            release = latest
            message = ""
            if image == nil, let ble = session.transport as? BleTransport, ble.supportsOTA,
               session.connectionState == .connected, let version = session.bleInfo?.firmware,
               latest.newer(than: version) {
                try await fetchImage(latest)
            }
        } catch { message = error.localizedDescription }
    }

    func download() async {
        guard !busy, let release else { return }
        busy = true
        defer { busy = false }
        do { try await fetchImage(release) }
        catch { message = error.localizedDescription }
    }

    private func fetchImage(_ release: GaugeRelease) async throws {
        message = "Downloading and verifying firmware…"
        image = try await release.download()
        message = "Download verified."
    }

    func install(on session: AppSession) async {
        guard !busy, let release, let image, let ble = session.transport as? BleTransport,
              let installed = session.bleInfo?.firmware, release.newer(than: installed) else { return }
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
            try await ble.installFirmware(image, began: {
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
            // AppSession owns reconnection. Only a fresh device-info read can confirm the boot.
            for _ in 0..<45 {
                try await Task.sleep(for: .seconds(1))
                if let current = session.transport as? BleTransport, current !== ble {
                    if session.bleInfo?.firmware.isEmpty != false { await session.refreshBleInfo() }
                    if let version = session.bleInfo?.firmware, !version.isEmpty {
                        message = GaugeRelease.version(version) == GaugeRelease.version(release.tag_name)
                            ? "Installed \(release.tag_name)." : "Gauge reported \(version) after restarting. Check the update."
                        return
                    }
                }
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

    var body: some View {
        Section("Firmware update") {
            Button("Check for updates") { Task { await updater.check(on: session) } }
                .disabled(updater.busy)
            if let release = updater.release {
                LabeledContent("Latest release", value: release.tag_name)
                if !updater.busy, let ble = session.transport as? BleTransport, session.connectionState == .connected {
                    if !ble.supportsOTA {
                        Text("Install a Bluetooth-capable release over Wi-Fi once to enable updates here.")
                    } else if let installed = session.bleInfo?.firmware, GaugeRelease.version(installed) != nil {
                        if !release.newer(than: installed) {
                            Text("Firmware is up to date.")
                        } else if updater.image == nil {
                            Button("Download firmware") { Task { await updater.download() } }
                        } else {
                            Button("Install via Bluetooth") { confirm = true }
                        }
                    } else {
                        Button("Retry reading gauge version") { Task { await session.refreshBleInfo() } }
                    }
                } else if !updater.busy {
                    if updater.image == nil {
                        Button("Download firmware") { Task { await updater.download() } }
                    }
                    Text("Connect to your gauge via Bluetooth to install.")
                }
            }
            if let progress = updater.progress {
                ProgressView(value: progress) { Text(progress, format: .percent) }
            } else if updater.busy {
                ProgressView()
            }
            if !updater.message.isEmpty {
                Text(updater.message).font(.callout)
            }
            if let ble = updater.cancellable {
                Button("Cancel update", role: .destructive) { ble.cancelFirmware() }
            }
        }
        .alert("Install firmware?", isPresented: $confirm) {
            Button("Install") { Task { await updater.install(on: session) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Park first and keep the gauge powered. Wi-Fi and OBD will pause. Wait for the two-finger tap prompt on your phone.")
        }
    }
}
