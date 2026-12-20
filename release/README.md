# v1.1.5 — Bluetooth firmware updates

**One Wi-Fi or USB update is required.** If your gauge runs v1.1.4 or earlier, install this release using `boost_gauge.bin` through the web dashboard or flash over USB. Once v1.1.5 is running, you can reinstall it over Bluetooth with the updated companion app.

- **Local files.** In **Settings → About**, tap **Choose firmware file…** and select a trusted `.bin` from your phone. To test a reinstall, use this release’s `boost_gauge.bin`. The app checks the chip, application, image structure and embedded checksums before you can install. These checks cannot authenticate the author. Older firmware may remove Bluetooth updates and require Wi-Fi or USB to recover.
- **Phone downloads.** Settings → About checks GitHub and downloads newer gauge firmware on the phone. Both apps verify the application name, version and SHA-256 before offering installation.
- **Bluetooth installation.** Park and keep the gauge powered. Choose **Install via Bluetooth**, then briefly tap the gauge with two fingers within 15 seconds. Gauge Wi-Fi and OBD pause during transfer. Keep the app open while the gauge verifies the image and restarts. If interrupted before validation, retry from the beginning.
- **Appearance.** A single sun or moon in the upper right of Settings switches modes. Both apps remember the choice and keep the tab titles aligned.

Firmware and both apps use version 1.1.5. The refreshed Android app is build 17 and iOS is build 15. The gauge firmware is unchanged. [Companion app source](https://github.com/ZiadAbdelati/waveshare-boost-gauge/tree/apps-v1.1.5-ios15-android17/apps) is tagged separately from the original firmware. The iOS packages are unsigned and require signing before installation.

**Verification limits.** No physical gauge run for this version. Bluetooth update speed, radio recovery, installation and reboot on the gauge, and wireless CarPlay coexistence remain unverified. v0.9.7 is the last release with recorded physical verification.

## Downloads

| File | Purpose |
|---|---|
| `boost_gauge.bin` | Application image for web and Bluetooth OTA |
| `boost_gauge_merged.bin` | ESP32-S3 full-flash image at offset `0x0` |
| `bootloader.bin`, `partition-table.bin`, `ota_data_initial.bin` | Separate firmware partitions |
| `flash.sh`, `flash_args` | Full-flash helper and flash layout |
| `BoostGauge-android-debug.apk` | Android and head-unit installer |
| `BoostGauge-1.1.5-ios.ipa` | Unsigned arm64 iOS package for sideloading |
| `BoostGauge-ios-app.zip` | Same iOS device build as an app bundle |
| `SHA256SUMS` | SHA-256 checksums for all packaged files |

Use `boost_gauge.bin` for web OTA. The merged image contains the bootloader,
partition table, OTA data, and app image for a full flash. The iOS packages
require signing before installation on a device.

## Build verification

All 19 host checks passed, including the iOS simulator suite. All 153 Android unit tests passed. Both local file readers accepted the tagged application images and rejected 23 invalid files each. The four firmware partitions match their offsets in the merged image. Physical gauge testing was waived for v1.1.5.
