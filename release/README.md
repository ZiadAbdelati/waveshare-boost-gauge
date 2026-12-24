# v1.1.6 — Faster Bluetooth firmware updates

A gauge running v1.1.5 can install this update over Bluetooth. The first transfer uses the original protocol. Gauges running v1.1.4 or earlier can install `boost_gauge.bin` through the web dashboard or update over USB.

- **Faster BLE.** The phone compresses firmware blocks, and the gauge receives the next block while the previous one is written. The gauge requests faster link settings and logs what the phone negotiates.
- **Phone-generated deltas.** Both apps use the exact running image from their five-image cache or GitHub to calculate patches. A missing or mismatched source falls back to a full transfer. Local files work offline and still support same-version reinstalls.
- **iPhone reconnect.** Build 17 retires the Bluetooth manager from the pre-reboot connection and scans for the saved gauge if the first reconnect fails. It also prevents canceled attempts from taking over newer connections.
- **Neon digits.** The digits and minus sign match the ATMO label strictly between −0.35 and +0.35 gauge psi. The numeric zero fold remains ±0.1 psi, and the rings keep their existing color thresholds.

Android is build 18. The refreshed iOS packages are build 17 and require signing before installation. The firmware and Android APK match the original v1.1.6 release. [iOS build 17 source](https://github.com/ZiadAbdelati/waveshare-boost-gauge/tree/apps-v1.1.6-ios17/apps/ios).

## Downloads

| File | Purpose |
|---|---|
| `boost_gauge.bin` | Application image for web and Bluetooth OTA |
| `boost_gauge_merged.bin` | ESP32-S3 full-flash image at offset `0x0` |
| `bootloader.bin`, `partition-table.bin`, `ota_data_initial.bin` | Separate firmware partitions |
| `flash.sh`, `flash_args` | Full-flash helper and flash layout |
| `BoostGauge-android-debug.apk` | Android and head-unit installer |
| `BoostGauge-1.1.6-ios.ipa` | Unsigned arm64 iOS package for sideloading |
| `BoostGauge-ios-app.zip` | Same iOS device build as an app bundle |
| `SHA256SUMS` | SHA-256 checksums for all packaged files |

Use `boost_gauge.bin` for web OTA. The merged image contains the bootloader,
partition table, OTA data, and app image for a full flash. The iOS packages
require signing before installation on a device.

## Build verification

Physical gauge testing was waived for v1.1.6. Bluetooth throughput, physical display cadence, rollback and radio recovery on a real gauge remain unverified for this release.

Both companion builds passed package validation. The Android APK uses the same signing certificate as the v1.1.5 APK. All four firmware partitions match their offsets in the merged image. A host replay of Swift-generated delta packets reconstructed the v1.1.6 application byte for byte from the v1.1.5 file. This replay measured payload size only and used the host flash and inflate substitutes.

The host suite passed 19 of 20 checks on its first run. The iOS simulator passed 132 of 133 tests. Its offline gauge preview test passed on an isolated retry. The preview assets in the IPA match v1.1.5 byte for byte. Android reported 159 passing unit tests. The staged release passed all 45 version and artifact checks.

The iOS build 17 refresh passed the full 20-check host suite and all 45 release checks. Reconnect behavior on a physical gauge remains unverified.
