# Boost Gauge release and flash workflow

## Inputs

- Working version comes from [version.txt](../../version.txt). Both apps mirror it. Keep the [iOS XcodeGen spec](../../apps/ios/BoostGauge/project.yml) and [generated project](../../apps/ios/BoostGauge/BoostGauge.xcodeproj/project.pbxproj) in sync.
- Reference inputs are the [release asset list](../../release/README.md#downloads), [host and board checks](../../tools/tests/README.md), and [regression ledger](../regression-ledger.md).
- The last hardware-verified release is **`v0.9.7`**. Physical gauge testing was waived for v1.1.5 and v1.1.6. Their evidence comes from builds, host tests, and simulators. Cite v0.9.7 or a fresh board run for physical results.

## Process

1. Build from the intended release commit using the [GitHub Actions workflow](../../.github/workflows/release-build.yml) or the local [firmware](../../tools/build_release_firmware.sh), [Android](../../tools/build_release_android.sh), and [iOS](../../tools/build_release_ios.sh) helpers. Use the [project README](../../README.md#building-release-binaries-on-github) for workflow dispatch and Android signing.
2. Stage the application, bootloader, partition table, initial OTA data, merged full-flash image, flash helper, companion packages, and refreshed `SHA256SUMS`. Use the merged image for a complete reset and the application image for OTA.
3. Complete the release gates below before publishing. Tag the validated release commit, publish the assets except documentation-only metadata, mark the release latest, and verify the published checksums.

## Outputs

The staged binaries and manifest live in [release/](../../release/) or in the Actions release artifact. Summarize actual physical and host evidence in [release documentation](../../release/README.md) and keep measured results in the ledger. Keep this workflow guide outside the staged asset directory because the artifact check enumerates and hashes the files it finds there.

## Check

### Release gates

- Before a release or flash-to-car, run `python3 tools/check_hardware_gates.py`. Verify boot and serial errors, network access, physical cadence, transport badges, and media upload, abort, and delete on a board.
- Verify BLE OTA on both native clients against a real gauge, including cancellation, link loss, radio restoration, rollback, and the running version after reboot. Confirm the expected inactive slot and measure the serial BLE OTA rate. Follow the [OTA guardrails](ota.md).
- Before publishing, verify the staged binaries and checksums with `python3 tools/tests/test_version_consistency.py --release`. Add `--release-dir DIR` for a staging directory other than `release/`.
