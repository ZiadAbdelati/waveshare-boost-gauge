# Boost Gauge

An open-source digital boost/vacuum gauge and dashboard for the **[Waveshare ESP32-S3-Touch-AMOLED-1.75](https://www.waveshare.com/esp32-s3-touch-amoled-1.75.htm)** (466x466 CO5300 AMOLED).

It runs an ESP-IDF + LVGL firmware that samples a GM 3-bar MAP sensor through an ADS1115 (with an optional BMP280 for ambient reference), renders a crisp 60 Hz analog-style gauge, and serves a companion web dashboard for telemetry, theming, TPMS, and Wi-Fi/OTA setup.

It swaps straight onto the Waveshare board, replacing the stock factory launcher.

## Screenshots

| Boost / vacuum | Overboost | Neon theme |
|---|---|---|
| ![Boost gauge](preview/sim/dyno-cell/gauge_boost.png) | ![Overboost](preview/sim/dyno-cell/gauge_over.png) | `tools/sim` generates more |

More rendered previews live in [`preview/`](preview/).

## Features

- **Live gauge at 60 Hz** - a single filled arc that changes climate at zero: teal vacuum, lime boost, red overboost, with a big signed PSI readout and peak hold.
- **Five full gauge faces** (themes), each a distinct layout, not just a palette swap: Dyno Cell, Vault-Tec, Night City, Big Digit, and Neon.
- **Selectable pressure units** (PSI / bar / kPa) across every face, the web dashboard, and both companion apps; the panel also cycles units from the two-finger overlay's UNITS button.
- **Selectable pressure reference** (Relative / Absolute). Absolute adds the BMP280 barometric baseline the gauge is itself zeroed against, so an engine-off 0 psi reads ~14.7 psi / ~101 kPa. Wire values stay gauge pressure; the reference is display-only, exactly like the unit.
- **Neon variants** - three layouts, four color presets, and SF Alien or Doto readout fonts.
- **Touch gestures** - tap to reset peak, swipe up/down to change themes, swipe left/right for TPMS, hold to dim, and two-finger hold for the AP QR code.
- **Web dashboard** - live cockpit, sparkline, settings, Wi-Fi setup, theme editor, and OTA updates over HTTP/WebSocket.
- **OBD-II / BLE TPMS** - Mazda MX-5 ND tire pressure plus generic mode-01 PIDs and battery voltage through a BLE ELM327 adapter.
- **Battery-backed clock** via a DS3231 RTC, DST-aware timezones, and dim-schedule control.
- **GIF playback** from the raw `media` partition.

## Hardware

- Waveshare ESP32-S3-Touch-AMOLED-1.75
- GM 12223861 (3-bar MAP) sensor through an ADS1115 on the sensor I2C bus
- Optional BMP280 ambient-pressure sensor
- Optional DS3231 RTC
- Optional BLE OBD-II/ELM327 adapter

## Quick start

The prebuilt image needs no ESP-IDF toolchain:

```bash
git clone https://github.com/ZiadAbdelati/waveshare-boost-gauge.git
cd waveshare-boost-gauge/release
python -m pip install esptool

# Linux / macOS
./flash.sh /dev/ttyACM0

# Windows PowerShell (replace COM5 with your port)
python -m esptool --chip esp32s3 -p COM5 -b 460800 `
  --before default_reset --after hard_reset write_flash `
  --flash_mode dio --flash_size 16MB --flash_freq 80m `
  0x0 boost_gauge_merged.bin
```

The latest prebuilt firmware is **v1.1.6** (ESP-IDF 5.5.1), available on the [releases page](https://github.com/ZiadAbdelati/waveshare-boost-gauge/releases/latest). See [`release/README.md`](release/README.md) for the binaries and flashing options.

### Connect

- With saved Wi-Fi: use the address printed to serial as `BOOST_WEB_IP=`.
- Without saved Wi-Fi: join **`BoostGauge-XXXX`** / `boost1234`, then open `http://192.168.4.1/`.

### Connect the Android app over Bluetooth

1. Hold two fingers on the gauge until the QR code appears. Swipe left once and turn on **APP BLE**. **OBD BLE** controls the separate connection to the OBD adapter.
2. Disconnect any other phone or tablet using the gauge. The gauge accepts one companion connection and stops advertising while that connection is active.
3. Open **Settings → Connection → Scan for BoostGauge** in the app. Allow Location on Android 10–11 or Nearby devices on Android 12 and later. On Android 10–11, also check that system Location is on.
4. Tap **Connect** beside **BoostGauge** and accept Android’s pairing prompt if it appears. The gauge has no pairing PIN.

A **Saved gauge** can appear even when the gauge is out of range. If a previous attempt saved an unfamiliar name, tap **Disconnect** if shown, then **Forget** in the app and scan again. This clears the app’s remembered selection. If a retry fails, check the error under the connection status.

### Companion app appearance

Tap the sun or moon at the top right of **Settings** to switch between light and dark. The app follows the system until you choose a mode, then remembers your choice locally. The gauge face and brightness stay unchanged.

### Update the gauge from iOS or Android

Gauges on v1.1.4 or earlier need one Wi-Fi or USB installation of a BLE-capable release (v1.1.5 or later). After that, the app can install firmware over Bluetooth from GitHub or a local file.

1. Park with stable power, connect the companion app over Bluetooth and open **Settings → About**. Choose the firmware source.
   - **Check for updates** fetches a newer release from GitHub using the phone’s internet connection.
   - **Choose firmware file…** opens the native file picker. Select a trusted `.bin` already on the phone for offline use. To test Bluetooth with the current version, select [boost_gauge.bin](https://github.com/ZiadAbdelati/waveshare-boost-gauge/releases/download/v1.1.6/boost_gauge.bin) on a gauge running v1.1.6. Review the filename, embedded version and size. A downgrade can remove Bluetooth updates.
2. Choose **Install via Bluetooth**. When prompted, tap the gauge with two fingers and release within one second. You have 15 seconds to approve. Holding both fingers for 2.2 seconds opens the normal settings overlay instead.
3. Keep the app open and gauge powered until it restarts. The gauge pauses Wi-Fi and OBD during transfer. If verification stalls after the gauge restarts, reconnect to the saved gauge and check its firmware in About before retrying. On iOS build 16 and earlier, closing and reopening the app can recover the saved connection. Starting with build 17, the iOS reconnect path releases the old Bluetooth manager and scans for the saved gauge if the first reconnect fails.

When both the phone and the running gauge support compressed BLE updates, the phone compresses each 8 KiB block where useful. The gauge receives the next block while writing to flash and verifies the original image before rebooting. A gauge running v1.1.5 uses the original BLE transfer for the first upgrade. Later transfers negotiate compression automatically. See the [GATT protocol](docs/bluetooth-gatt.md#negotiated-compression-and-pipelining).

For both local files and GitHub updates, the app can send just the differences from the running image. It keeps up to five validated firmware images in the phone’s private cache, including confirmed custom installs. The OS can clear this cache. If the gauge supports deltas, the app looks up the exact running SHA-256. On a miss it may check the matching GitHub release’s checksums and download the original binary if the checksum matches. No firmware files or hashes are uploaded. The version in the requested release URL is visible to GitHub.

If you’re offline, the build is custom, or you’ve skipped releases, installation still works. The app uses a patch only where it saves bytes and the source is verified. Otherwise it sends the full data using the best supported mode. An identical local reinstall always uses a full transfer. The gauge reconstructs the entire target in the inactive slot and checks its SHA-256 before switching.

If interrupted before validation, retry from the beginning. The previous app stays bootable. For local images the phone checks the ESP32-S3 target, application descriptor, segment boundaries, size, checksum and embedded SHA-256. The GitHub path checks the release checksum. Firmware signing is disabled, so only install files from a trusted source. The app also compares the post-reboot SHA-256 when available. On older firmware a version alone cannot distinguish custom builds with the same version.

### Test the iOS BLE connection

On a Mac with Xcode and an iOS simulator runtime, run `python3 tools/test_suite.py --filter ios_ble`. The [iOS tests](apps/ios/BoostGauge/README.md#ble-simulation) simulate a gauge and delayed BLE replies without a board. For a real phone over Bluetooth, the [Mac peripheral simulator](tools/ble_gauge_sim/README.md) advertises as BoostGauge.

## Build from source

Requires ESP-IDF **v5.5.1** with the `esp32s3` target.

```bash
git clone https://github.com/ZiadAbdelati/waveshare-boost-gauge.git
cd waveshare-boost-gauge
idf.py set-target esp32s3
idf.py build
idf.py -p /dev/ttyACM0 flash monitor
```

The first build fetches the Waveshare BSP and LVGL from the ESP-IDF component registry using the versions and package hashes in `dependencies.lock`. The release workflow uses IDF Component Manager 2.5.0 to resolve the same graph on Linux. For a stubborn flash, hold **BOOT**, tap **RESET**, start flashing, then release **BOOT** when upload begins.

## Building release binaries on GitHub

Run **Build release binaries** from the [Actions tab](https://github.com/ZiadAbdelati/waveshare-boost-gauge/actions/workflows/release-build.yml), or push a new `vMAJOR.MINOR.PATCH` tag. The workflow builds the ESP32-S3 firmware, Android APK, and unsigned iOS packages. Download the verified `BoostGauge-v…-release-assets` bundle from the run. It includes `SHA256SUMS` and is retained for 14 days.

A draft GitHub Release is optional. Complete the [release gates](AGENTS.md#release-gates) before publishing the bundle. If you run the extracted flash helper locally, use `bash flash.sh` or restore its executable bit.

To build an Android APK that updates existing installs, set the Actions secret `ANDROID_DEBUG_KEYSTORE_BASE64` to the base64-encoded existing BoostGauge Android keystore. Builds on `main` and release tags that use the secret verify the APK signer against the published signing certificate. Builds without it use a temporary key and are for testing on fresh installs.

## Themes

Swipe vertically or use Settings:

```text
Dyno Cell -> Vault-Tec -> Night City -> Big Digit -> Neon -> Dyno Cell ...
```

Neon digits and the minus sign match the ATMO label strictly between −0.35 and +0.35 gauge psi. The numeric reading still folds to zero at ±0.1 psi inclusive before reference and unit conversion. Ring colors keep their existing thresholds.

Zone colors, arc range, zero angle, and theme-specific settings such as Neon layout, preset, and font persist in NVS. Dyno Cell and Night City each offer a persisted **True black background** toggle that drives unused AMOLED pixels fully off. Dyno Cell keeps the same unlit track color in both modes.

In the Android app, tap a theme name to activate it or its arrow to preview and edit it. The checkmark shows the active face. Neon layout, preset, font and spin changes sync automatically. The preview follows your edits while Bluetooth catches up. Use **Apply Neon options** to save edited zone colors or retry an unconfirmed change. Changing the preset resets the gauge’s zone colors to that preset.

## Project layout

```text
main/       ESP-IDF firmware
web/        dashboard sources embedded into firmware
tools/      asset, mock, benchmark, and cadence utilities
sim/        host LVGL simulator
release/    prebuilt firmware
docs/       technical documentation and measurements
preview/    simulator reference renders
```

## Documentation

- [Architecture](docs/architecture.md)
- [Display & cadence](docs/display-and-cadence.md)
- [Network & telemetry](docs/network-and-telemetry.md)
- [GIF playback](docs/gif-playback.md)
- [TPMS & OBD](docs/tpms-obd.md)
- [Sensors & calibration](docs/sensors-and-calibration.md)
- [GUI guide](docs/gui-guide.md)
- [Themes](docs/themes.md)
- [Release notes](docs/release-notes.md)
- [Regression ledger](docs/regression-ledger.md)

## License

Third-party code and OFL fonts are attributed in their sources. Doto's license ships as [`web/OFL-Doto.txt`](web/OFL-Doto.txt).
