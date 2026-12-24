# Firmware

Maintain the ESP-IDF gauge component and the interfaces its clients consume. Start with one route and load more when the change crosses a boundary.

## Inputs

- Working: `CMakeLists.txt` and the affected source files in this component.
- Reference: select the affected path below.

| Change | Read |
| --- | --- |
| Renderer, touch, display DMA, rotation | [Display and cadence](../docs/maintenance/display.md) |
| Pressure units, reference, formatting | [Pressure presentation](../docs/maintenance/pressure.md) |
| HTTP, WebSocket, or BLE Control routes | [Telemetry](../docs/maintenance/telemetry.md) |
| GIF storage or playback | [Media](../docs/maintenance/media.md) |
| Firmware update or reboot verification | [OTA](../docs/maintenance/ota.md) |
| BLE startup, OBD, sensors, wall time, boot | [Hardware](../docs/maintenance/hardware.md) |

## Process

1. Locate the owning source and its callers. Read the relevant [regression ledger](../docs/regression-ledger.md) rows.
2. Follow the route’s constraints. Consult the [dashboard](../web/CONTEXT.md) and [companion apps](../apps/CONTEXT.md) when a shared interface changes.

## Outputs

Firmware source and configuration changes in their owning files, with guardrail and evidence updates when the behavior changes.

## Check

Run the affected host and firmware checks from [test tooling](../tools/tests/README.md). Use the [simulator](../sim/CONTEXT.md) for layout changes and the board checks in the selected guardrail for physical behavior.
