# Native companion development

Owns changes to the iOS and Android companions and their shared presentation inputs.

## Inputs

- [App parity](PARITY.md) owns companion settings and preview behavior. Read it before view work. Consult the [visual style guide](../docs/app-visual-style.md) for UI changes.
- Use the source trees for [iOS](ios/BoostGauge/) and [Android](android/BoostGauge/). The [shared app assets](shared/) contain the companion icon. The [browser assets](../web/) provide the canonical renderer inputs for the previews and [timezone table](../web/tz.json).
- For BLE, read the [GATT protocol](../docs/bluetooth-gatt.md) and the relevant [regression ledger](../docs/regression-ledger.md) entries. For firmware update selection, transport, or reconnect, also read the [OTA guardrails](../docs/maintenance/ota.md).

## Process

- Trace the affected behavior in both clients, including shared inputs and the applicable transport. Land UI changes in both apps together. Keep companion appearance local to each device.
- Follow the parity rules for preview sizing, settings snapshots, and pressure display. When a change reaches firmware or a shared protocol, follow the corresponding route in the [repository guide](../AGENTS.md).

## Outputs

- Update the affected native sources and regenerate derived files with their existing generators. Record architecture or regression behavior changes in the README, relevant guardrails, and regression ledger.

## Check

- Exercise the affected behavior in both clients. See the [iOS build and test guide](ios/BoostGauge/README.md#build-and-test) and [repository test tooling](../tools/tests/README.md) for focused checks. For real-gauge release verification, follow the [release gates](../docs/maintenance/releases.md).
- Include a parity conformance line in subagent reports. Report the checks run and any behavior that remains unverified.
