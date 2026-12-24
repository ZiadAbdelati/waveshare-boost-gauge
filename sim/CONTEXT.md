# Firmware renderer simulator

Exercise the firmware renderer and host harnesses on desktop.

## Inputs

- Working: `CMakeLists.txt`, `main.c`, and the affected firmware source in `../main/`.
- Reference: `README.md` for build and run commands. Read the relevant [display](../docs/maintenance/display.md) and [pressure](../docs/maintenance/pressure.md) guardrails for layout work.

## Process

1. Build the simulator using the existing CMake entry point.
2. Before flashing layout changes, exercise the entire theme × unit matrix, including both pressure references when relevant. Use `./sim/build/boost_gauge_sim --stream` with `python3 tools/sim_panel.py` at `http://127.0.0.1:8787/`. For stills, use `./sim/build/boost_gauge_sim --screenshot DIR --theme <id> --unit <unit>` and `python3 sim/raw_to_png.py DIR`. Run commands from the repository root.

## Outputs

Local simulator build under `build/`, plus captures in the selected output directory. See [previews](../preview/CONTEXT.md) for the reference captures.

## Check

Review each affected theme, unit, and reference combination. Use the [display guardrail](../docs/maintenance/display.md) for physical cadence verification.
