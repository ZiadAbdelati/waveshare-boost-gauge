# Firmware update guardrails

Read these rules for changes to firmware updates over HTTP or BLE, including companion release lookup, local file selection, caching, and post-update reconnect.

## Implementation and verification

- Firmware owns the shared writer in [boost_ota.c](../../main/boost_ota.c) and BLE staging in [boost_ble_ota.c](../../main/boost_ble_ota.c). Read the [shared writer host test](../../tools/tests/test_ota_writer.py) and the [BLE OTA host test](../../tools/tests/test_ble_ota.py).
- Companion entry points include [iOS FirmwareUpdate.swift](../../apps/ios/BoostGauge/BoostGauge/Transport/FirmwareUpdate.swift), [iOS BleTransport.swift](../../apps/ios/BoostGauge/BoostGauge/Transport/BleTransport.swift), [Android BleOta.kt](../../apps/android/BoostGauge/app/src/main/java/com/boostgauge/app/data/transport/BleOta.kt), and [Android FirmwareViewModel.kt](../../apps/android/BoostGauge/app/src/main/java/com/boostgauge/app/ui/viewmodels/FirmwareViewModel.kt). Use the [companion contract](../../apps/CONTEXT.md) for changes that span the clients.
- See the [release gates](releases.md) for physical acceptance, release artifact checks, and evidence.

## Guardrails

- `boost_ota.c` owns the single writer for HTTP and BLE plus inactive-slot validation. `boost_ble_ota.c` owns the bounded queue and 8192-byte offset ACK windows. Negotiate v2 only on explicit support and sufficient write capacity. Bound raw DEFLATE output and grant at most one block ahead. ACK EOF after flash and verify the original bytes. Preserve v1 interoperability. Require an encrypted bond and fresh local two-finger consent, flash from the worker, pause Wi-Fi and OBD only after consent, and restore them on abort. See [GATT protocol](../bluetooth-gatt.md) and the OTA host tests before editing either transport.
- Key phone delta caches by whole-file SHA-256 and verify each hit. A release tag only locates a candidate. Missing or mismatched sources must allow full OTA. Bind delta BEGIN to the running image hash, limit references to that image, and verify the reconstructed target. Keep the Device info snapshot stable across long reads. NimBLE applies the offset.
- Keep the local picker independent of GitHub. Validate the exact selected bytes on both phones before offering OTA. Keep the embedded ESP image hash distinct from the whole-file BLE digest. Allow same-version local reinstalls, warn before downgrades or unknown version order, and retain the newer-only GitHub rule. After OTA, verify the running version on a fresh link to the same gauge. A delayed iOS reconnect must never detach a replacement link or override an explicit disconnect. Retire the old iOS Bluetooth manager before automatic retry. Only the current reconnect task may publish a link or clear the task slot, and release that slot before monitoring the new link.
