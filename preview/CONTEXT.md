# Reference previews

Keep the images used to show the gauge and companion apps in project documentation.

## Inputs

- Working: `sim/` for renderer reference captures, or the corresponding app screenshot.
- Reference: `README.md` for the preview index, `../sim/CONTEXT.md` for gauge capture, or `../apps/PARITY.md` for companion preview behavior.

## Process

1. Regenerate the relevant capture from the current renderer or companion app.
2. Update the intended reference image and check its documentation links.

## Outputs

Reference images under `sim/` or companion screenshots in this folder. Keep ad hoc render captures separate from reference images.

## Check

Open the rendered documentation and confirm the updated images match the relevant UI and still load at their linked paths.
