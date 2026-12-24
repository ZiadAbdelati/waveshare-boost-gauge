# Browser dashboard

Maintain the embedded browser dashboard and its live gauge and settings.

## Inputs

- Working: `app.js`, `index.html`, `settings.html`, `styles.css`, and `tz.json` as applicable.
- Reference: `../docs/maintenance/telemetry.md` for transport and live state. For pressure, GIFs, or firmware updates, read the corresponding [pressure](../docs/maintenance/pressure.md), [media](../docs/maintenance/media.md), or [OTA](../docs/maintenance/ota.md) guardrail.

## Process

1. Inspect the affected firmware route and read the corresponding [regression ledger](../docs/regression-ledger.md) rows.
2. Regenerate embedded web assets after editing dashboard assets in `web/`. Run `python3 tools/embed_web.py web main/generated_web_assets.c main/generated_web_assets.h` from the repository root. The firmware build consumes these generated files directly.

## Outputs

Dashboard sources and the generated `../main/generated_web_assets.c` and `../main/generated_web_assets.h`. Commit the generated files with their sources.

## Check

Exercise the affected browser route and transports. Verify served assets by decompressing the HTTP body before checking its contents. See [test tooling](../tools/tests/README.md) for focused dashboard checks.
