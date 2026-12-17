# v1.1.4 — Bluetooth, Themes, and True Black fixes

Firmware 1.1.4 (ESP-IDF 5.5.1), Android 1.1.4 (build 15, Android 10+), and
iOS 1.1.4 (build 13, iOS 17+).

## What changed

- **Android pairing.** The in-app scanner identifies BoostGauge from the
  advertised service or the name in the current scan response. Pairing waits
  for Android to finish bonding, including on head units that take longer to
  report the first pairing event.
- **Android Themes.** The preview follows edits as you make them and stays
  centered inside the gauge. Neon options recover from lost BLE replies,
  layout names such as Segments and Marquee fit on one line, and the Themes
  and Logs headers line up with the other tabs.
- **iOS Themes.** BLE status polling and theme requests use bounded timeouts.
  A delayed response can’t overwrite a newer edit. If a Neon save reply goes
  missing, the app checks what the gauge saved and keeps unconfirmed edits
  available to retry.
- **Both apps.** Use **Settings → Appearance** to choose System, Light, or
  Dark. Each device remembers its choice.
- **Gauge firmware.** Dyno Cell keeps its unlit track color when True Black is
  enabled, while the background goes fully black.

## Downloads

| File | Purpose |
|---|---|
| `boost_gauge.bin` | Gauge firmware for web OTA |
| `boost_gauge_merged.bin` | ESP32-S3 full-flash image at offset `0x0` |
| `bootloader.bin`, `partition-table.bin`, `ota_data_initial.bin` | Separate firmware partitions |
| `flash.sh`, `flash_args` | Full-flash helper and flash layout |
| `BoostGauge-android-debug.apk` | Android and head-unit installer |
| `BoostGauge-1.1.4-ios.ipa` | Unsigned arm64 iOS package for sideloading |
| `BoostGauge-ios-app.zip` | Same iOS device build as an app bundle |
| `SHA256SUMS` | SHA-256 checksums for all packaged files |

Use `boost_gauge.bin` for web OTA. The merged image contains the bootloader,
partition table, OTA data, and app image for a full flash. The iOS packages
require signing before installation on a device.

## Verification

The Android pairing fix was confirmed on the reporting head unit with an
earlier test APK. The firmware simulator verified the Dyno Cell track color
with True Black on and off in psi, bar, and kPa.

The release builds passed all 45 artifact and version checks. The merged image
matches all four individual partition files. All 145 Android unit tests and
125 iOS simulator tests passed, including BLE tests for dropped replies and
timeouts.

Physical gauge testing was waived for this release because the gauge is
installed in the car. v0.9.7 remains the last firmware release with recorded
hardware verification.
