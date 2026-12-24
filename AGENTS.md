<!-- BEGIN @agent-native/skills -->
When using a high-cost frontier model for codebase-heavy work, use the /efficient-frontier skill always.
<!-- END @agent-native/skills -->

# Boost Gauge contributor entry

This is the ESP32-S3 AMOLED boost gauge firmware, web dashboard, and iOS and Android companions.

Current release is **`v1.1.6`**. See the [release gates](docs/maintenance/releases.md#release-gates) for verification status.

Read the [development workflow](tools/CONTEXT.md) before editing. Open the contract for your task, then follow only its relevant references.

| Task | Start here |
| --- | --- |
| Firmware, panel, pressure, sensors or gauge radios | [Firmware contract](main/CONTEXT.md) |
| Browser, embedded web assets or shared telemetry | [Web contract](web/CONTEXT.md) |
| iPhone, Android, companion parity or phone-side BLE OTA | [Companion contract](apps/CONTEXT.md) |
| Renderer simulation or reference screenshots | [Simulator contract](sim/CONTEXT.md) and [preview contract](preview/CONTEXT.md) |
| Build or publish a release, or flash the car | [Release gates](docs/maintenance/releases.md#release-gates) |
| Architecture, operating constraints or regression evidence | [Documentation contract](docs/CONTEXT.md) |

The [repository map](CONTEXT.md) shows how these areas connect.
