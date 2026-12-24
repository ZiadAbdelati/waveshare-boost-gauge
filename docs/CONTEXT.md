# Engineering references and evidence

## Inputs

- Working input is the change and its measured results.
- Reference inputs are the [docs index](README.md), the affected guardrail below, and the relevant [regression ledger](regression-ledger.md) entries.

| Change | Guardrail |
| --- | --- |
| Panel, theme rendering or gestures | [Display and cadence](maintenance/display.md) |
| Unit layout, pressure reference or readout zones | [Pressure presentation](maintenance/pressure.md) |
| Shared state, HTTP, browser cadence or telemetry | [Telemetry and protocol parity](maintenance/telemetry.md) |
| GIF playback or media storage | [Media](maintenance/media.md) |
| Firmware transfer, validation or reconnect | [OTA](maintenance/ota.md) |
| Radio coexistence, sensors, time or boot | [Hardware](maintenance/hardware.md) |
| Release or flash-to-car | [Release gates](maintenance/releases.md#release-gates) |

## Process

1. Use the owning implementation for behavior, the guardrail for invariants, and the ledger for the measurement and commands behind each decision.
2. Update the existing reference when a constraint changes. Keep plans and research in their existing shelves as engineering history.

## Outputs

Update the relevant reference under `docs/` and record evidence in `docs/regression-ledger.md`.

## Check

Walk the affected links from the [contributor entry](../AGENTS.md) to the owner and confirm the cited commands and evidence match the change.
