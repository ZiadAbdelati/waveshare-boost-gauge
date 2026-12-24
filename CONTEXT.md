# Boost Gauge repository map

Use [AGENTS.md](AGENTS.md) to choose an entry point. The unit of work is a change that starts at an owning source, crosses its affected consumers, and ends at the check in its contract.

| Area | Role | Main handoff |
| --- | --- | --- |
| [Firmware](main/CONTEXT.md) | ESP-IDF application and hardware owners | Shared renderer to the simulator and state/control to clients |
| [Web](web/CONTEXT.md) | Browser dashboard and timezone data | Generated assets to the firmware and shared preview inputs to the phones |
| [Companions](apps/CONTEXT.md) | Native clients and shared preview tooling | iPhone and Android builds using the same gauge protocols |
| [Simulator](sim/CONTEXT.md) | Host renderer for testing and capture | Frames and theme/unit evidence to preview and verification |
| [Previews](preview/CONTEXT.md) | Published visual examples | Reference images for the README |
| [Tools](tools/CONTEXT.md) | Generators, checks, fixtures, and build helpers | Reports and staged binaries |
| [Docs](docs/CONTEXT.md) | Stable references and measured history | Domain guardrails to the owner of each change |
| [Release gates](docs/maintenance/releases.md) | Build, verify, and publish | Staged firmware and companion binaries to GitHub Releases |

Folder names identify component ownership. The release contract uses ordered steps where the order matters. Existing source, documentation and artifact paths are the workspace layout because ESP-IDF, Xcode, Gradle, the asset generators and published downloads resolve those paths. Test reports and the regression ledger carry verification status. This map has no separate status index.
