# Regression ledger (full history)

The [contributor entry](../AGENTS.md) routes to the current [engineering guardrails](CONTEXT.md).
This ledger records bugs, experiments, measurements, and the rules they produced. It
was extracted from AGENTS.md on 2026-08-14. When adding a row, reflect the resulting
invariant in the relevant guardrail.

Many rows below are executable through the regression runners: the host suite
in `tools/tests/` (run via `python3 tools/test_suite.py`) and the hardware
release gates (`python3 tools/check_hardware_gates.py`). See
[`tools/tests/README.md`](../tools/tests/README.md) for the row -> test mapping.

The ledger table below has one row per entry: | Sequence | Symptom / finding | Root cause | Fix | Guard now required |.

## Chronological regression ledger

| Sequence | Symptom / finding | Root cause | Fix | Guard now required |
|---|---|---|---|---|
| iOS reconnect retries after OTA | Owner reported that v1.1.6 reached reconnect attempt 5 after a reinstall. Relaunching reconnected to the gauge. | Source review found overlapping managers with the same restoration identifier and canceled tasks that could publish over a newer attempt. The device failure has not been reproduced. | Retire the original manager even while firmware verification retains the transport. Scan for the saved UUID after the first failed attempt. Guard task cleanup and link publication by ownership. | The iOS device build, 32 focused simulator tests and 18 quick host checks passed. AppSession tests cover canceled attempts and immediate link loss. On an iPhone, reinstall over BLE and verify the saved gauge reconnects and About confirms the running image without relaunch. |
| v1.1.6 release (2026-12-20, hardware waiver) | Owner requested publication of BLE improvements, the iPhone reconnect fix and Neon ATMO ink. | Physical gauge testing was waived. | Built ESP32-S3, Android 18 and iOS 16. Verified the flashed partition offsets and compared reconstructed delta output with the release image. | Passed 45 package checks and 159 Android tests. The full host suite passed 19/20 on first run, with an offline WKWebView preview pixel-count failure. The isolated retry passed and the IPA preview assets matched v1.1.5 byte for byte. Record physical BLE throughput and display cadence on a fresh board run. |
| Phone-side delta OTA (development, 2026-12-20) | A custom build can have the same version as a release. A longer Device info response exposed double application of ATT offsets. | Version strings cannot establish byte identity. NimBLE already slices the callback output. | Pin the exact running image digest, use a five-entry private cache and optional tagged download, and reconstruct independent difference blocks. Snapshot Device info at offset zero. | `python3 tools/tests/test_delta_source.py` checks hash coverage, slot bounds and fragmented reads. `python3 tools/tests/test_ble_ota.py` exercises mixed packets, wrong bases and aborts. A host replay of Swift frames from the v1.1.4 file to the v1.1.5 file delivered 261,179 payload bytes and matched all 2,683,600 reconstructed bytes in the C receiver with mocked flash and zlib. Verify real ROM inflation, boot timing and both phones on hardware before release. |
| BLE v2 and Neon ink (development, 2026-12-20) | Owner timed an iPhone reinstall at roughly 120 s. Neon digits could change color while ATMO remained visible. | V1 serialized 328 flash windows with reception. Digits inherited ring thresholds. | Negotiate raw DEFLATE per block, grant one block of credit during writes, request 15 ms and log GAP changes. Share Neon word ink and track recoloring separately from ring invalidation. | `python3 tools/bench_ble_ota.py` on the v1.1.5 image models 1,558,540 payload bytes vs 2,683,600 with host zlib. `python3 tools/tests/test_ble_ota.py` covers both protocols using host inflate. `python3 tools/tests/test_readout_deadzone.py` guards ink and invalidation. Six 6 s simulator audits across three Neon layouts in psi and bar reported no stale pixels. Measure actual throughput, ROM decoding, abort/reconnect and physical cadence on hardware. |
| iOS post-OTA reconnect (2026-12-20) | Owner reported a roughly two-minute BLE reinstall and a gauge reboot. The iPhone reconnected only after reopening the app. | The updater depended on a disconnect event to replace the link. Exact device cause unknown. | After the one-second reboot grace period, retire the original link at two seconds if still current and use saved-peer recovery. | Run `AppSessionTests.testFirmwareRebootWithoutDisconnectCallback` in the BoostGauge scheme. On hardware, verify automatic reconnection and a fresh version read, and capture the serial `ble_ota` rate separately from wall time. |
| v1.1.5 companion refresh (iOS 15, Android 17, 2026-12-20) | The newer-only GitHub path prevented testing a same-version reinstall, and historical development builds can report Git-derived versions. | Local app images need independent validation and explicit confirmation. A reconnect alone cannot prove a same-version installation. | Both apps validate a bounded local file offline, compare the embedded hash separately from the transfer digest, and warn on downgrade or unknown version order. | Require a final ACK and a fresh matching version for reinstalls. Host readers accepted all 48 tagged application images and two copies, and rejected 23 malformed or incorrect inputs per platform including merged, bootloader, oversized, truncated, wrong-chip, wrong-project and bad-checksum files. Run `FirmwareUpdateTests` and `LocalFirmwareTest`. Physical BLE reinstall and rollback remain unverified. |
| v1.1.5 release (2026-12-20, hardware waiver for this version only) | No USB gauge was present and the configured LAN address did not respond to the boot-health check within 5 s. | The physical board was unavailable. | ESP-IDF 5.5.1 produced a 2,683,600-byte application. All four partition files matched the merged image. The host suite passed 19/19 including the iOS simulator, and Android passed 149 unit tests. | No physical performance, installation or radio recovery claim. Retain v0.9.7 as the last physical baseline and run hardware gates before flashing to the car. |
| Companion firmware updates (2026-12-20, development build, host only) | Joining the gauge AP disrupted wireless CarPlay and removed phone internet access during manual update preparation. | Only the HTTP handler owned OTA. Existing BLE Control serializes JSON requests, and Just Works pairing alone cannot establish installation intent. | Both apps verify the GitHub application image locally. The bonded companion sends binary windows after a fresh two-finger tap. HTTP and BLE share the inactive-slot writer. | Keep the 8192-byte offset ACK and radio restoration tests in `test_ble_ota.py` and `test_ota_writer.py`. Before release, measure the `ble_ota` serial rate on each platform and test cancellation, link loss, Wi-Fi/OBD restoration, rollback and running-version verification with a real gauge. CarPlay coexistence and speed remain unmeasured. |
| iOS companion round 4: theme-specific settings moved to Themes-tab dropdowns, 5-minute logs window on both transports, landscape two-pane layouts (2026-08-26, iOS 26.3 simulator AF01E940 + host xcodebuild: 61 unit tests + 8 SimAcceptance green, Round4ScreenshotUITests portrait+landscape to /tmp/boostgauge-shots, vision QA PASS) | (1) Settings → Theme & demo still carried the three THEME-SPECIFIC toggles (Vault needle red, Vault needle tail, Big digit static bg) that `apps/PARITY.md` moved into the Themes-tab editor dropdowns; (2) the Logs graph defaulted to `limit=300` and then a background task re-fetched the FULL one-hour ring (`readLogSamples(limit: 18_000)`) — that payload times out over BLE into the 8-sample BGL1 fallback and an hour of dense sweep rendered as meaningless top/bottom bands; (3) every screen was single-column portrait-stacked, wasting the extra width in landscape. | The pre-PARITY Settings page combined global and theme flags; `LogsViewModel` was written when the app still offered a full-hour HTTP history surface (round-3 ledger), so it defaulted small then upgraded to 18,000; no orientation branching existed in the SwiftUI views (the Info.plist already declared landscape — the project had no orientation lock to lift). | (1) Removed the three toggles from `SettingsView.themeFlagsSection` and stripped `vaultNeedleRed`/`vaultNeedleTail`/`bigDigitStaticBg` from `SettingsViewModel` (published vars, `saveThemeFlags()` body, `applyThemeFlags()` decode) — the Theme & demo PUT now sends only demoMode/demoFastSweep/rotation/regionDBuf/teSync/teScanline/pixelShift(+interval) and can never clobber theme settings. The three settings already lived in the Themes editor dropdowns with their established labels (vault-tec: "Red needle"/"Counterweight tail", big-digit: "Static background"); bindings/save paths unchanged. (2) `LogsViewModel.load()` now fetches `GET /logs?limit=1500` (5 min at the 5 Hz log rate, `graphLimit`) as the PRIMARY on both paths — HTTP transport, or the derived HTTP host for BLE, or the BLE Control /logs route on the simulator — with NO 18,000 background fetch; the 8-sample BGL1 window (`readLogSamples(limit: 8)`) is a last-resort degraded error state ("BLE diagnostic window · 8 samples" + "5-minute history unavailable: …"). Copy updated: "Full history · N" → "Last 5 minutes · N samples". `SimBleTransport` now honors `?limit=` on `/logs` (no limit = the 18,000 ring; 1500 = the last 5 minutes) and `readLogSamples`/`readLog` always return the capped 8-sample window, mirroring the real Log characteristic. (3) Landscape via `@Environment(\.verticalSizeClass)`: StatusView lays the gauge card beside a TPMS/sensors/OBD2 stack in compact-vertical (landscape); ThemesView shows the circular preview in a 360 pt sidebar beside the theme List; Logs and Settings stay single-column. Same cards, colors, bezels, typography — no stretching. | Settings → Theme & demo is global/demo/debug flags ONLY (PARITY.md); theme-specific settings live exclusively in the Themes-tab editor dropdowns and the Settings save must never send them. The Logs graph fetches `/logs?limit=1500` on both transports and NEVER defaults to the 18,000 ring; the 8-sample BGL1 window is an error state only. Landscape layouts branch on `verticalSizeClass == .compact`; a capture quirk note for future sim work: rotating via `XCUIDevice.shared.orientation` makes the app lay out landscape (AX window 844×390) but the simulator framebuffer keeps the portrait buffer with the UI rotated 90°, so landscape screenshots must rotate the raw `app.windows.firstMatch.screenshot()` by 90° before review. |
| iOS companion round 5: single-series logs graph, graph readability (psi gridlines, time ticks, crosshair, window chips), width-relative landscape layouts (2026-08-26, iOS 26.3 simulators AF01E940 16e + C27D49FE Pro Max: build green, 65 unit tests + 10/10 SimAcceptance + 2/2 mock-backed UI tests green, Round5BScreenshotUITests portrait+landscape fresh captures to /tmp/boostgauge-shots/ios-round5b-*, Gemini vision QA PASS after one FAIL iteration) | (1) On a physical iPhone the logs graph drew TWO squiggly lines at a constant vertical offset; (2) the graph had no axis labels, no time ticks, no crosshair, and no window control — just a raw stroke; (3) round-4 landscape used fixed pt widths tuned on the small 16e sim, so on the Pro Max landscape Status/Themes content cramped into the left third, and the Themes landscape sidebar painted a different background below its pane boundary (a List-vs-custom-background seam). Vision QA additionally caught: landscape captures rotated the wrong way (180° off) and the five full "HH:mm:ss" time-tick labels collided on narrow portrait plots. | (1) The chart previously reduced each display column to a per-column MIN and MAX pair and stroked BOTH extrema as separate cyan lines — on the demo fast-sweep triangle (symmetric ±12 psi) the two extrema sit ~6 psi apart, so a dense sweep rendered as two parallel squiggles at constant offset. (2) The chart was a bare `Path` stroke with no axis furniture. (3) `StatusView`'s compact HStack and `ThemesView`'s 360 pt preview sidebar were content-sized or fixed-width, so they did not span a wide landscape screen; the Themes preview pane had no grouped-background treatment, so the List's own background ended at the pane boundary. The landscape raw window capture is stored by the simulator in a portrait buffer rotated 90°, and `sips -r 90` was the wrong direction (needs 270°). | (1) `LogPressureChart.series()` now reduces each column to ONE representative value (the column's last raw sample) and the chart strokes exactly one cyan line; psi is the only series drawn (peakPsi never enters the chart). Regression tests pin it: `testLogPressureChartSeriesIsOneValuePerColumn` (never a min/max envelope pair), `testLogPressureChartSeriesPreservesFastSweepExtremes` (full raw extent, no second track), `testLogPressureChartSampleIndexMapsColumnToRawSample`. (2) Graph readability added in `LogsView`: left psi gridlines with values (`chartDomain` snaps to nice steps, always includes 0), bottom time ticks (compact "HH:mm", collision-dropped when the plot is too narrow to fit five), a tap/drag crosshair showing psi + timestamp in a cyan pill that clears on release (fixture-pinned by `-e2eCrosshair` for screenshots), window chips 1m/5m/15m → `/logs?limit=300/1500/4500` with 5m default (`LogWindow`, `graphLimit` 1500). (3) Landscape: StatusView branches on `verticalSizeClass == .compact` into two `.frame(maxWidth: .infinity)` panes; ThemesView uses a width-relative preview pane via `containerRelativeFrame` (clamped 40% / 300-420 pt) beside the theme list, with `.scrollContentBackground(.hidden)` + `Color(.systemGroupedBackground)` on the preview pane so both panes share one grouped background (no seam). Landscape captures are host-rotated by `sips -r 270`. | The logs graph renders ONE psi series per display column — never a min/max envelope or a second peakPsi track, or the fast sweep draws twin parallel lines. The graph keeps the 5-minute default (`/logs?limit=1500`, never the 18,000 ring) and its window chips must stay 1m/5m/15m → 300/1500/4500. Time-tick labels must never overlap: compact "HH:mm" plus drop labels that collide on narrow plots. Landscape layout must be width-relative (GeometryReader/containerRelativeFrame/`.frame(maxWidth:.infinity)`) on BOTH device sizes — never fixed-pt panes — and any pane beside a List must share the List's grouped background so the shade never changes partway. The simulator landscape capture is a portrait buffer rotated 90°; host rotation must be 270°. Re-run: unit suite, SimAcceptance, and the Round5B screenshot capture before committing; verify fresh screenshots with the multimodal QA agent. |
| Android companion round 5: single-series logs graph, graph readability (psi gridlines, time ticks, crosshair, window chips) — iOS round-5 parity (2026-08-26, emulator-5554 simBle on demo fast-sweep triangle: compileDebugKotlin + testDebugUnitTest green with 56 unit tests incl. 9 new LogsChartReductionTest, assembleDebug + install green, portrait/landscape/crosshair captures to /tmp/boostgauge-shots/android-round5-logs-{portrait,landscape,crosshair}.png, Gemini vision QA PASS after one FAIL iteration on the landscape fold) | (1) The Android logs chart rendered the same two-line bug the iOS chart just fixed: it downsampled each display column to a per-column MIN/MAX pair and stroked BOTH the smoothed minima and maxima as separate cyan lines, so the demo fast-sweep triangle (symmetric ~±10-15 psi) drew as two parallel squiggles at a constant offset. (2) The chart had no psi gridlines/value labels, no time ticks, no crosshair, and no window control. (3) Round-4 Android chips were capped at {300,1500} and there was no 1m/5m/15m chip group or `/logs?limit=300/1500/4500` mapping; the graph also had no anchor-based absolute time labels. | Android `LogPressureChart` in `LogsScreen.kt` used `downsample()` returning `(mins, maxs)` per column and drew `trace(smoothMins,…)` AND `trace(smoothMaxs,…)` as two cyan `drawPath` strokes — the exact envelope pattern that renders as twin parallel lines under a dense sweep. There were no axis/gesture layers and `LogsViewModel` had no window enum or `/state` anchor for wall-clock labels. | (1) `LogPressureChart` now reduces each column to ONE representative value — the column's LAST raw sample (`chartSeries()`) — and strokes exactly one cyan path; `downsample`/`smoothEnvelope`/`smooth` deleted. Pinned by 9 new `LogsChartReductionTest` cases (one value per column, fast-sweep extremes preserved, sample-index mapping, nice-step domain, tick labels, collision-dropped axis ticks). Verified against the LIVE board fast sweep (`http://192.168.50.102/api/v1/logs?limit=1500`, raw -14.49/9.99 psi): 988 display columns, one value each, series extremes identical to raw — a single line, never an envelope. (2) Ported the iOS `LogsView.swift` furniture: horizontal psi gridlines with right-aligned value labels in the left gutter (`chartDomain` nice-step bounds, zero included), dashed zero line, bottom HH:mm time ticks collision-dropped when the plot is too narrow (46 dp min spacing), and a tap/drag crosshair (dashed cyan vertical line + dot + cyan pill "X.X psi · HH:mm:ss") that clears on release, anchored to absolute wall-clock via `repository.status` epoch/uptime/offset with a relative "-M:SS" fallback. `--ez e2eCrosshair true` fixture mirrors iOS `-e2eCrosshair` for deterministic captures. (3) `LogWindow` enum added (1m/5m/15m → 300/1500/4500, default 5m/1500) with cyan-highlighted capsule chips in the card header; source label reads the window scope. Chart geometry is density-consistent (single `plotRectPx` shared by draw and pointer mapping) so the crosshair column snap matches the drawn columns. | The logs graph renders ONE psi series per display column — never a min/max envelope or a second track, or the fast sweep draws twin parallel lines. Keep the graph's 5-minute default (`/logs?limit=1500`, never the 18,000 ring) and the chips at 1m/5m/15m → 300/1500/4500. Time-tick labels must never overlap (compact HH:mm + collision drop on narrow plots). The crosshair must clear on release and the psi gridlines/time ticks must stay legible in both orientations; Logs is a scrolling list in landscape, so captures must scroll the chart clear of the bottom nav bar (a swipe starting on the chart is consumed by the crosshair gesture, matching iOS). Re-run: Gradle compile/unit tests with `--rerun-tasks`, fresh emulator captures, and the multimodal QA agent before committing. |
| Android companion round 4: theme-specific settings moved out of Settings, 5-minute logs window on both transports, landscape two-pane layouts (2026-08-26, host + emulator-5554 simBle, vision QA) | (1) Settings → Theme & demo still carried the theme-specific toggles (Vault needle red, Vault needle tail, Big digit static bg) that PARITY.md moved into the Themes-tab editor dropdowns; (2) the logs graph defaulted to `limit=300` and BLE-without-LAN silently graphed the 8-sample BGL1 diagnostic window as if it were history; (3) all screens were single-column, wasting the extra width in landscape. | The pre-PARITY Settings page combined global and theme flags; `LogsViewModel` defaulted to 300 and `GaugeApi.getLogs` fell back to `readLog()` (8 samples) when the device-info STA IP was unreachable; no orientation branching existed in the Compose screens. | (1) Removed `vaultNeedleRed`/`vaultNeedleTail`/`bigDigitStaticBg` from `SettingsViewModel.FieldState` and the `saveThemeFlags` patch; Theme & demo now saves only demoMode/demoFastSweep/rotation/regionDBuf/teSync/teScanline/pixelShift(+interval). The three settings live only in the Themes editor dropdown with the iOS labels (Red needle, Counterweight tail, Static background — Android previously said "Needle tail"). (2) Logs default to `limit=1500` (5 min at the 5 Hz log rate, `LogsViewModel.LOG_WINDOW_SAMPLES`); chips capped at {300, 1500}; source label reads "Last 5 minutes · N samples". `GaugeApi.getLogs` on BLE prefers the LAN HTTP host from device-info, then a transport-served window (the emulator sim), else throws — an 8-sample BGL1 band is never graphed (error state only). (3) Landscape: Dashboard splits into two scrolling panes (hero+sensors | TPMS+OBD+error+footer); Themes becomes a square preview pane left of the scrolling theme list, capped to the pane's shorter side so it never overflows the short viewport; Settings stays single-column. Colors/bezels/typography unchanged. | Settings → Theme & demo is global/demo/debug flags ONLY; theme-specific settings appear exclusively inside the matching theme's editor dropdown with labels identical to iOS. The logs graph is the last 5 minutes (`/logs?limit=1500`) on BOTH transports and the 8-sample BGL1 window is a last-resort error state, never graph data. Landscape must use the extra width (side-by-side panes), never letterbox/stretch, and keep the portrait style identical. |
| iOS companion settings restructured to the canonical PARITY.md IA; sim transport made the scheme-default launch (2026-08-26, iOS 26.3 simulator AF01E940 + host xcodebuild, vision QA PASS) | The iOS Settings view had drifted from `apps/PARITY.md`: the psi range fields were duplicated on the "Display" page (Display should be brightness + dim schedule only), `appBle` had no spec home, and the default Xcode/simulator run showed no live data (no sim transport). Two latent defects surfaced while wiring it: (1) `project.yml` used `launchArguments:` (not a real XcodeGen key) so the scheme XML had an EMPTY LaunchAction command-line block; (2) when `commandLineArguments` was added to the top-level scheme, the BoostGauge TARGET's `scheme: testTargets:` block shadowed the top-level scheme, so the generated LaunchAction STILL had no `-e2eSimBle`; and once the arg finally landed, the 9 AppSessionTests broke because app-hosted unit tests inherit the scheme's Run-action launch args (`PROCESS_ARGS=...App|-e2eSimBle` proven in a scratch project), so `AppSession.init` saw `-e2eSimBle` and forced `SimBleTransport` for every test. SimBleTransport also lacked `tpms/config`, so the Settings root showed a spurious "TPMS: The selected gauge is no longer in range" error banner. | (1) XcodeGen only recognizes `commandLineArguments: {arg: enabled}` under run/test/profile; `launchArguments` is silently ignored. (2) A target-level `scheme:` block and a same-named top-level `schemes:` entry collide, and the target scheme wins (drops the run args). (3) `ProcessInfo.processInfo.arguments` in a hosted XCTest process contains the scheme's LaunchAction arguments, so E2E launch-arg flags leak into unit tests. (4) `SimBleTransport.get/send` handled only state/themes/config/calibration/logs — not `tpms/config`. | SettingsView: Display = brightness high/low + dim schedule + start/end + `appBle` (kept per "keep all bindings identical"; PARITY table omits it — intentional exception) + Save; Range = psiMin/psiMax/psiOverboost/zeroAngle + Save; TPMS BLE link moved off Theme & demo onto the TPMS page; root order Connection → Display → Range → Theme & demo → Clock & timezone → TPMS. project.yml: removed the redundant target-level `scheme:` block, added `run.commandLineArguments: {"-e2eSimBle": true}`, aligned target `IPHONEOS_DEPLOYMENT_TARGET` to 17.0 (the app already used iOS-17 `contentMargins`), regenerated with xcodegen (verified `argument = "-e2eSimBle"` in the scheme LaunchAction). AppSession init gates `-e2eSimBle`/`-hardwareBleE2E` on `NSClassFromString("XCTestCase") == nil` so hosted unit tests never inherit the sim/hardware E2E mode. SimBleTransport now serves GET/PUT `tpms/config`. SimAcceptanceUITests `testSettingsSubPagesAndTimezonePicker` updated to the new Display/Range/Theme&demo/TPMS pages (was asserting the removed "Gauge" page) and now also asserts root row ORDER and that TPMS BLE link lives only on TPMS; `SettingsAppBleUITests` navigates Display for the `appBle` toggle. | Keep the settings IA byte-for-byte with `apps/PARITY.md` (root order + exact titles; `tpmsBle` only on TPMS; `appBle` kept on Display as the single recorded exception). The scheme run args are `commandLineArguments` (never `launchArguments`), there must be no same-named target `scheme:` block shadowing the top-level scheme, and any `-e2eSimBle`/`-hardwareBleE2E`-style launch-arg flag MUST be ignored under XCTest (hosted unit tests inherit LaunchAction args). SimBleTransport must mirror the real API surface so the Settings root never shows a spurious not-in-range banner. Re-run: 61 unit tests green, full SimAcceptanceUITests green, vision QA on the four Settings screenshots PASS. |
| iOS companion themes-editor polish: expanded options panel aligned to the theme title, full-width Apply button, TPMS row icon (2026-08-26, iOS 26.3 simulator, vision QA PASS) | The expanded theme options (DisclosureGroup content) were visibly off-center: the panel content sat ~20 pt right of the theme title leading (x≈52 vs x≈32), the borderedProminent "Apply … options" button rendered as a content-hugging ~172 pt pill (`.frame(maxWidth: .infinity)` had no effect inside List DisclosureGroup content) centered in the shifted panel (x≈205 vs screen center 195), and "Reset to default colors" was left-aligned on a different axis below it. Separately the Settings TPMS row used a generic `car` glyph. | SwiftUI `List` indents `DisclosureGroup` content ~20 pt below the label, and a `Button` + `.frame(maxWidth: .infinity)` inside that content does NOT expand (the proposal resolves to the ideal width) — the pill only fills if the max-width goes on the button's LABEL. | `themeOptions` content gets `.padding(.leading, -20)` so the panel shares the theme title's leading axis; the Apply button uses `Button { } label: { Text(...).frame(maxWidth: .infinity) }` so the borderedProminent style fills the full panel (measured x 109..281 → 32..357); Reset stays flush-left on the same axis. Settings TPMS row icon changed `car` → `tirepressure`. SimAcceptance themes editor test still green (chevron, color wells, Apply button, no stray layout menu). Vision QA (rounds 1-3 + themes) PASS with zero defects. | Keep disclosure-content styling aligned to the title leading axis and make any full-width button apply `maxWidth: .infinity` to the label (not the button) inside List DisclosureGroup content. TPMS is a tire, not a car. Re-run: themes UI test + unit suite green before committing. |
| Android companion settings and theme preview parity pass (2026-08-26, host/emulator-verified) | Android settings previously combined Gauge controls, placed theme flags on Gauge, called the page TPMS & OBD2, and rendered the theme preview as a square. Clock sync also used a secondary row and descriptive copy. Two follow-ups surfaced during round-3 verification: the first canonical-render pass could land on a 0-size backing canvas (app.js resizes asynchronously), leaving the preview face solid black, and a duplicate inner pod treatment crept into `CanonicalGaugePreview`'s modifier chain, producing a doubled ring. | Android UI structure had not been split to the canonical `apps/PARITY.md` page inventory and the preview WebView had no circular pod treatment; the WebView's first `drawGauge` raced the app.js canvas resize (a later resize clears the 0-size canvas) and the rogue edit added a second pod inside the component modifier. | Android now exposes Connection, Display, Range, Theme & demo, Clock & Timezone, and TPMS in canonical order; theme flags and firmware-backed controls are grouped on their own page; clock sync is one full-width single-line "Sync timezone to gauge" button with an in-button saving spinner (timezone-only, phone zone like iOS); the preview is a padded circular pod (`ThemePreviewPod`: 1 dp dark rim + 8 dp `#0c0e12` ring + hairline rim, transparent corners, no shadow). `CanonicalGaugePreview`'s modifier is plain again (one pod, owned by the screen) and its `onPageFinished` re-runs the render at +400 ms/+1200 ms so the first paint is deterministic at the final backing size. Range field labels are the exact firmware keys (psiMin/psiMax/psiOverboost/zeroAngle); Theme & demo toggles use iOS wording; `appBle` toggle lives on Display (matches iOS; PARITY table omits it — intentional exception). | Keep Android page titles/order, field names, `tpmsBle` ownership, and circular transparent-corner preview aligned exactly with `apps/PARITY.md`; the preview pod ring lives ONLY in the screen composable (`CanonicalGaugePreview` modifier stays plain). Re-run Gradle compile/unit tests and emulator screenshot review after future UI changes. Evidence: `./gradlew compileDebugKotlin testDebugUnitTest assembleDebug` green (43 unit tests incl. `saveThemeFlagsRoundTripsNewFieldsThroughServer`), emulator-5554 simBle screenshots `/tmp/boostgauge-shots/android-round3-{themes,settings-root,display,range,themedemo,clock}.png`, Gemini visual QA PASS on all six after the render fix. |
| The DS3231 never became the clock authority: every read reported "time never set" even after a successful Sync, so the RTC always fell back to NVS (2026-08-17, built + flashed + hardware-verified) | After a clean software reboot (VCC never dropped) with a freshly seeded RTC, the boot log still showed `DS3231 detected at 0x68 (time never set - clock not trusted)` and `clock falls back to NVS/sync`; `/state.epochMs` was minutes stale on every reboot. This was true for the old DS3231 AND a replacement unit - so the chip was exonerated. | `boost_sensors_rtc_write()` wrote only the time registers (0x00-0x06); on the DS3231 writing the time does NOT auto-clear the oscillator-stop flag (status 0x0F bit 7). The seed path is gated on a clean read, so with OSF still set every read returned `ESP_ERR_INVALID_STATE` and the RTC never became trusted - it permanently fell back to the NVS epoch checkpoint. | `boost_sensors_rtc_write()` now clears OSF explicitly after the time burst: read status 0x0F, clear bit 7, write it back, all under the same bus-admin lock. Hardware-verified: after seed + software reboot the log reads `clock seeded from DS3231 (...)`, no OSF, no NVS fallback. (The earlier "battery doesn't hold time" conclusion was confounded by this bug - the RTC was losing its trusted state to a persistent OSF, not necessarily to a dead coin cell.) | A DS3231 write MUST clear the OSF bit explicitly (read-modify-write status 0x0F under the bus-admin lock); unlike some RTCs it is never auto-cleared by a time write, and a write that leaves it set keeps the RTC permanently on the NVS fallback. |
| The dashboard clock flickered 1 hour (17:44 <-> 18:44) while loading; `/state.timezoneOffsetMinutes` flip-flopped between the DST-effective and standard offset (2026-08-17, built + flashed + hardware-verified) | On web load the device clock readout rapidly alternated between an hour-apart pair of times, then settled. Polling `/state` showed `timezoneOffsetMinutes` flickering between the DST-effective value (-180 for a UTC-3 DST zone) and the stored standard (-240). | `s_state.timezone_offset_minutes` was written by four paths with conflicting semantics: `boost_model_refresh_status()` (16 ms loop) wrote the DST-EFFECTIVE value, but `boost_model_publish_sample()` (same 16 ms loop, right before) and the config-load/set_time paths wrote the STANDARD config value. Every tick publish_sample clobbered the effective value with standard and refresh_status overwrote it back, so `/state` GET (which just copies `s_state`) caught either - a sustained 1-hour clock flip in the UI. | `boost_model_publish_sample()` no longer touches `timezone_offset_minutes` (not a per-sample value; refresh_status owns it). `boost_model_set_time()` and the config-load path now write the effective offset via `boost_model_utc_offset_minutes_at(...)` so there is no standard-offset window after a sync or at boot. Hardware-verified: 30 rapid `/state` polls all report the single effective offset (-180), no flapping. | `/state.timezoneOffsetMinutes` is owned by `boost_model_refresh_status()` as the DST-EFFECTIVE value; the 16 ms `boost_model_publish_sample()` and the set_time/config-load paths must never clobber it with the stored standard offset, or the dashboard clock flickers 1 hour across DST. |
| Full-frame GIF push was ~10 ms over the wire floor (2026-08-17, built + flashed) | 466x466 full-frame push measured 21 ms in-loop against a ~13 ms wire floor; the perf push mean was 23.5 ms. Instrumented breakdown showed the byte-swap copy taking 16.2 ms (79% of the push) and DMA only ~4-6 ms. | The fused swap loop loaded/stored every pixel through `gif_u32_alias_t`, a `__aligned__(1)` typedef. Xtensa has no unaligned 32-bit load (`l32i` faults on a non-4-aligned address), so every nominal word access compiled to 4 byte loads + combines: ~10x the instructions of a plain memcpy (16.2 ms vs 5-7 ms for the same 434 KB stream). The `__aligned__(1)` alias is the anti-optimisation: it tells the compiler the pointer may be byte-aligned, so it can never emit word access. | Split the copy from the swap: one `memcpy` per strip (full-width strips collapse to a single contiguous copy; narrower strips keep per-row copies), then a tight 64-bit in-place byte-swap on the internal DMA buffer. The xfer buffers are now allocated with `heap_caps_aligned_alloc(8, ...)` (MALLOC_CAP_DMA alone only guarantees 4-byte alignment, which would make the direct `uint64_t*` access UB). A memcpy-per-8-byte variant of the swap measured ~2x worse (42 ms) from per-word call overhead and must not be reintroduced. Hardware-verified: full-frame push 21 ms -> 15.5 ms in-loop (copy 16.2 -> 7.9 ms, wire DMA ~6 ms), perf push mean 23.5 -> ~17.7 ms, cadence at 30 ms delay ~18.7 -> ~21 FPS. Colors unchanged, no panics, web healthy. | Do not reintroduce a per-pixel/per-word byte-swap through `gif_u32_alias_t` (or any `__aligned__(1)` type): on Xtensa it compiles to byte-wise access and costs ~10x a memcpy. The push strip copy must be memcpy-first then an aligned in-place swap on the internal DMA buffer. |
| GIF playback could run faster than the authored frame delay (2026-08-16, built + flashed) | Asked whether a GIF can play faster than intended: yes. The pipelined path set the timer period to `delay − last_push`, so a frame's on-screen time was `D − last_push + next_push`. A heavy full-frame push (large `last_push`) followed by a tiny delta push (small `next_push`) displayed that full frame for e.g. 13 ms against a 30 ms authored delay (~2.3x faster). A secondary race: `ms_delay_next` was read after `sem_next_decode` was given, so the Core-1 decoder could overwrite it with frame N+2's delay before the read. | The `D − last_push` compensation assumed every push takes the same time; variable push durations (full vs delta frames) made the compensation overshoot. | Deadline pacing: the next push now starts no earlier than `end_of_this_push + D`. Since the timer period is measured from the callback start and the just-completed push took `last_push_us`, the period is `D + last_push` — guaranteeing on-screen ≥ D (never faster; on average one push-duration slower, the accepted tradeoff). The frame delay is captured before waking the decoder. Hardware-verified: bulb.gif plays at its authored 30 ms cadence, 120/120 direct pushes, no panic. | The pacing guard is `period = D + last_push`, never `D − last_push`. Capture `ms_delay_next` before `xSemaphoreGive(sem_next_decode)`. |
| Post-audit fix round for the GIF playback branch (2026-08-16, built; hardware soak pending) | An independent audit of the `gif-playback-fps` diff found: (H1) the `initialize()` re-open teardown kept the double-free + fixed-15 ms decode-race the destructor fix had removed (latent — no caller re-opens a loaded widget); (H2) the `is_full_opaque` canvas-copy skip read the PREVIOUS frame's rect, so a partial/transparent frame after a full-opaque frame composited over a two-cycles-stale buffer; (H3) `sem_next_decode` was given before the push rect was read, so the Core-1 decoder could overwrite `gif->iX/iY/iW/iH` for frame N+2 while Core-0 pushed frame N+1 with a mismatched window; (M4) the LVGL fallback could not blend the RGB565_SWAPPED source (`LV_DRAW_SW_SUPPORT_RGB565_SWAPPED` = 0) so a refused direct push (e.g. regionDBuf toggled off, which frees the scratch strips) rendered a blank GIF; (M5) the fused LZW 8-pixel-wide stores could run up to 7 pixels past the framebuffer on the final string; (M6) an odd canvas origin (centered GIF < 466 px) made `r_fx` negative and the `read_fb` source offset wrap. | (H1) `initialize()` copied the pre-fix teardown; (H2) the skip keyed on stale geometry; (H3) the semaphore ordering race; (M4) the branch pre-swapped the palette to big-endian (RGB565_SWAPPED) but LVGL's sw renderer has no SWAPPED blend path, so the fallback path diverged from main; (M5) unbounded wide stores; (M6) round-down clamp below an odd origin. | (H1) `initialize()` now mirrors the destructor (snapshot fb0/fb1 before free, NULL `pFrameBuffer`, `decode_done` handshake). (H2) the canvas copy is now unconditional. (H3) the decoded rect is snapshotted into `gifobj->last_fx/fy/fw/fh` before `sem_frame_ready` and `invalidate_frame` takes the snapshot. (M4) reverted to a little-endian RGB565 framebuffer: palette loads store LE, the widget uses `LV_COLOR_FORMAT_RGB565`, and the direct push re-added the fused LE→BE byte-swap (restoring main's proven fallback; the swap cost is proportional to the dirty rect, so delta frames keep 60 FPS). (M5) framebuffers now carry a 16-pixel pad (`GIF_FB_PAD_BYTES 32`) while `imgdsc.data_size`/stride stay exact. (M6) the clamp rounds up to the next even >= origin and zero-area rects fall back to LVGL. Clean build. | The decoder must emit little-endian RGB565 (the direct push swaps; the LVGL fallback does not). The push must read the snapshot rect, not live `gif->iX/iY/iW/iH`. The canvas copy before each decode is unconditional. Fused wide stores stay within the padded framebuffer. Odd origins round up to even. Re-open teardown must use the `decode_done` handshake and snapshot-before-free. |
| Deleting the GIF crashed the board: it vanished, came back at max brightness, web down (2026-08-16, flashed + measured) | Clicking Delete in the web UI made the GIF disappear, then the board rebooted, the GIF auto-reloaded at boot brightness (100% during the day), and the web was unreachable during the reset. `DELETE /api/v1/media` panicked with `Guru Meditation` (double free) in `lv_gif_destructor`. | The dual-buffer pipeline sets `gif->pFrameBuffer = gifobj->framebuffers[idx]`, but `lv_gif_destructor` freed and NULLed `framebuffers[0]/[1]` BEFORE the ownership guard `framebuffer != framebuffers[0]` compared against them. With both pointers NULL the aliased `pFrameBuffer` slipped past the guard and was `lv_free`'d a second time -> double free -> panic -> reboot. A secondary race: the decode-task teardown used a fixed 15 ms delay, shorter than a mid-frame ~25 ms decode, so a frame in flight could touch freed framebuffers. | Snapshot `framebuffers[0]/[1]` ownership pointers before freeing them so the alias check stays meaningful, `gif->pFrameBuffer = NULL` before the pipeline frees (separate buffers still freed exactly once), and replace the 15 ms delay with a `decode_done` flag set by the decoder before `vTaskDelete` so the destructor waits out a full frame. Verified: DELETE returns 200 `present:false`, no panic in serial, board holds continuous uptime (200 s+) afterwards. | The destructor must never free an aliased pipeline framebuffer twice; snapshot ownership pointers before NULLing them and wait out any in-flight decode before freeing decoder-owned memory. A delete that reboots the board (GIF auto-reloads at boot brightness) is the failure mode to watch for in any future media-teardown change. |
| BLE disconnected retry loop saturated the radio and stalled the web when the stored peer was absent (2026-08-16, flashed + measured) | With `tpmsBle` on and the FD+ adapter not reachable (bench), the web UI periodically froze for seconds and HTTP latency spiked (p95 191 ms, max 291 ms, occasional timeouts); the physical screen briefly showed white/green streak artifacts during the worst window. Serial showed `connect failed: status=0x000d` then a 3 s discovery scan repeating every ~13 s. | The disconnected retry loop is fixed 10 s backoff + 3 s scan forever when the stored peer never answers, and the connect attempt runs a full 5 s. These periodic BLE bursts saturate the ESP32-S3's single 2.4 GHz radio, which also carries STA + SoftAP. (BLE code is identical to main; the aggression shows whenever the adapter is absent, e.g. bench, not when connected in the car.) | Exponential inter-scan backoff (`OBD_RECONNECT_MS 10000`, `OBD_RECONNECT_MAX_MS 120000`): after each failed scan/connect cycle the delay doubles (10 → 20 → 40 → 80 → 120 s cap), resetting to 10 s on any connect and on a manual re-enable. A dropped *connected* link keeps the fast 10 s retry. Measured with BLE on: p95 191 → 118 ms, max 291 → 169 ms, 0 timeouts. The prior GIF worktree regression (decode task priority starving httpd/ws on Core 1) is separate and fixed in `f548306`. | An unreachable stored peer must back off exponentially (cap ~2 min) so an absent adapter stops hammering the radio; present peers are still found within one scan period and a dropped connected link keeps a fast retry. Do not reintroduce a fixed ~13 s scan loop for the disconnected state without re-measuring web latency. |
| Fused Turbo LZW + direct big-endian RGB565 emission + Core 1 decode pinning (2026-08-16, flashed + measured) | Decode was taking ~25.2 ms due to separate 8-bit LZW decompression into `pTurboBuffer` followed by a second memory pass in `DrawCooked()` (converting 217 KB to 434 KB in PSRAM). Direct push was also taking ~18.5 ms due to scalar byte swapping in `boost_display_push_bitmap()`. | (1) Two sequential PSRAM passes (write indices -> read indices -> write RGB565) incurred unnecessary PSRAM cache line fills. (2) `boost_display_push_bitmap` performed per-pixel byte swapping instead of 32-bit paired transfers. (3) `gif_decode_task` was competing with LVGL on Core 0. | (1) Pre-swapped the 256-entry palette to big-endian RGB565 wire format during palette load. (2) Fused Turbo LZW dictionary emission directly into 16-bit RGB565 framebuffer writes (`LZWCopyBytesFused`) on full-width opaque frames, eliminating the second memory pass. (3) Replaced scalar byte swaps in direct push with 32-bit direct `memcpy` into `s_region_xfer_bufs`. (4) Pinned `gif_decode_task` to Core 1 at priority 5 and preserved the 40,960 B BLE DMA internal RAM pre-init guard. Hardware verified on 466x466 fixture (1,889,384 B, 101 frames): decode mean 24.3 ms (15.5 ms on deltas), push dropped 18.5 ms -> 13.8 ms (at the ~13.5 ms physical QSPI floor), 0 push fallbacks, 0 panics, cadence guard passing (dyno-cell demo 61 FPS). | Fused LZW palette emission applies to contiguous full-width opaque frames; partial/transparent frames retain `DrawCooked()` fallback. Direct panel push requires big-endian wire format RGB565. Keep Turbo LZW table allocations in PSRAM to prevent starving BLE/DMA internal memory pool. |
| Turbo LZW + 32-bit paired stores + dual-core pipelined decode accelerates GIF playback to 30+ FPS (2026-08-16, flashed + measured) | GIF playback on the 466x466 fixture was decode-bound at ~37.3 ms per frame, limiting serial direct-push playback to ~18 FPS regardless of transfer throughput. | (1) Standard LZW decode performed per-pixel reverse stack walks and linked-list traversals across PSRAM memory. (2) `DrawCooked()` used individual 16-bit stores for every pixel. (3) `DecodeLZWTurbo` was previously compiled out because upstream turbo required a `pfnDraw` callback with 2 planes. (4) Decode on Core 1 was serialized with panel DMA transfers. | (1) Enabled `GIF_SUPPORT_TURBO` in `boost_gif_dec.h/.c` adapted to direct-to-framebuffer `DrawCooked()`. (2) Allocated `pTurboSymbols` (16 KB) and `pTurboLengths` (8 KB) from fast internal RAM (`MALLOC_CAP_INTERNAL`) for single-cycle table access. (3) Accelerated `DrawCooked()` with 32-bit paired pixel stores (`uint32_t`) and 8-byte batch reads (`INTELLONG64`). (4) Implemented dual-core pipelining: a background `gif_decode_task` on Core 0 decodes frame N+1 into double-buffered PSRAM canvas (`framebuffers[2]`) while Core 1 transfers frame N to panel via DMA. Measured on hardware: decode dropped 37.3 ms -> 25.2 ms (-32%, and down to 13.1 ms on deltas), push 16 ms, 119 direct pushes per 120 frames, 0 fallbacks. | Turbo LZW symbol/length tables (24 KB) must stay in internal RAM for single-cycle access. Double-buffered framebuffers in PSRAM allow Core 0 decode to overlap Core 1 DMA panel transfers without data hazard. |
| Direct-push delta GIF frames suffered horizontal image shifting and streaking (2026-08-16, flashed + measured) | While full-frame GIF colors were correct, occasional partial/delta frames caused the image to visibly jump horizontally (shift to the left) and leave visual streaking artifacts across the panel. | The CO5300 AMOLED QSPI controller hardware requires CASET (column) and RASET (row) window boundaries to be 2-pixel word aligned (even x1/y1 and odd x2/y2 in inclusive coordinates, or even x0/y0/x1/y1 in exclusive coordinates). In the LVGL render path, `rounder_event_cb()` enforces this on all invalidated areas. The direct-push bypass in `boost_gif.c` passed unrounded delta frame coordinates (`img_area.x1 + fx`, `fw`, etc.) straight to `boost_display_push_bitmap()`. When a delta frame had an odd column or row start, the CO5300 hardware window misaligned with the 32-bit QSPI pixel stream, shifting the pixel data horizontally by 1 pixel. | `main/gif/boost_gif.c` now rounds the dirty rectangle coordinates to even `x1/y1` and odd `x2/y2` (matching `rounder_event_cb` and clamping to canvas bounds), computing `r_fx, r_fy, r_fw, r_fh` so that both the panel window and the `src` offset into `pFrameBuffer` are strictly 2-pixel aligned. Pushed exclusive coordinates `dirty.x1`, `dirty.y1`, `dirty.x2 + 1`, `dirty.y2 + 1` are all guaranteed even. Hardware verified: 119/120 direct pushes, 0 fallbacks, clean playback with zero horizontal shifting or streaking. | Any direct panel push path must strictly obey the CO5300 2-pixel even/odd boundary constraint (`dirty.x1` even, `dirty.x2` odd / exclusive `x1` even). Never send unrounded delta/partial coordinates directly to `esp_lcd_panel_draw_bitmap()`. |
| Direct-push GIF frames arrived color-scrambled with artifacts ("horror edit"); occasional single correct frame per loop (2026-08-16, flashed + measured) | First hardware run of `boost_display_push_bitmap()` showed fully corrupted colors and random flashing on the GIF; once per animation loop one frame looked correct. | The adapter bridge byte-swaps every RGB565 pixel to big-endian before the panel sees it (`lvgl_bridge_v9.c` `display_bridge_v9_flush_default`: `lv_draw_sw_rgb565_swap` for `ESP_LV_ADAPTER_PANEL_IF_OTHER` + RGB565, applied BEFORE the `custom_draw_bitmap` hook). The CO5300 QSPI wire format is big-endian RGB565; the GIF decoder's framebuffer is little-endian (`GIF_PALETTE_RGB565_LE`). The direct push bypassed the bridge entirely and sent little-endian pixels straight to the panel - red/blue channels swapped and the 5-bit green field misaligned. The once-per-loop correct frame was the `force_full_invalidate` LVGL fallback (which goes through the bridge swap). This is also why `region_dbuf_writeback()` must NOT swap: its strips arrive pre-swapped from the hook. | `boost_display_push_bitmap()` now byte-swaps each 20-line scratch strip after the row copy (before `esp_lcd_panel_draw_bitmap`), leaving the source framebuffer untouched little-endian LVGL image data. Hardware-verified: colors correct, 119/120 direct pushes, 0 fallbacks; push mean 18.2-18.7 ms (up from 15.7-17.6 pre-swap; the per-pixel swap costs ~2.6 ms/full frame), decode unchanged ~38 ms. | Any path that feeds `esp_lcd_panel_draw_bitmap()` directly MUST byte-swap RGB565 to big-endian first (or prove the source is already swapped); the LVGL/region-dbuf strips are pre-swapped by the bridge, direct sources are not. When adding a direct panel path, A/B against the bridge's flush (`display_bridge_v9_flush_default`) for format, stride compaction, and swap - the hook receives transformed data, not raw LVGL buffers. | | The 466x466 fixture (`IMG_5325-ezgif.com-optimize.gif`, 1,889,384 B, 101 frames, 98% full-frame dirty rects) played at 14-20 renders/s through the LVGL widget path (baseline, README). The user asked for 30 FPS minimum, 60 if possible. | Per-frame cost was serial on the LVGL task: (1) `GIF_playFrame` decode ~36.4-37.7 ms (LZW + palette LUT + PSRAM framebuffer composition), (2) LVGL render re-blit of the frame rect into internal-DMA strips (~3.16 Mpx/s measured, ~69 ms/217k px full-frame equivalent budget share), (3) QSPI transfer 13.6 ms floor. The re-blit is redundant: the decoder's framebuffer already holds panel-ready RGB565 for exactly the frame rect. | New `boost_display_push_bitmap()` in `main/boost_display.c` (exported in `boost_display.h`): pushes an RGB565 rect straight from the caller's buffer (arbitrary row stride) to the panel in the same 20-line chunks + one `te_wait_for_region_spans()` TE wait as `region_dbuf_writeback()`, reusing the region-dbuf internal DMA scratch strips (no new internal RAM; refuses with `ESP_ERR_NOT_SUPPORTED` when region-dbuf strips are unallocated, rotation != 0, or args are invalid, so the caller falls back to LVGL). `main/gif/boost_gif.c` `invalidate_frame()` now tries the direct push first under the same bounded-placement conditions as the bounded LVGL invalidation (1:1 blit, no rotation/scale); success skips the LVGL invalidation entirely, failure falls back. Timing instrumentation added (`perf:` rate-limited log): decode us and push us means/last per 120-frame window. **Measured on hardware**: 119/120 direct pushes, 0 fallbacks; decode mean 36.4-37.7 ms, push mean 15.7-17.6 ms (vs 13.6 ms pure-transfer floor; TE wait included); ~18.7 FPS on this worst-case 98%-full-frame fixture (vs 14-20 baseline). Upload 1,889,384 B in 9.52 s; delete/resume verified (gauge 61 FPS post-teardown); dyno-cell demo cadence guard min 57 / median 61 PASS; serial clean (no `ESP_ERR_NO_MEM`, no `send color data failed`). | Direct push is valid ONLY under: display lock held (LVGL task context during media), rotation 0, 1:1 bounded placement, region-dbuf scratch strips allocated. Off-by-one contract: x1/y1 end-EXCLUSIVE (a first flash measured 115/120 fallbacks because `+fw+1` sent 467 > 466 and every full-width frame fell back - the perf log caught it). Decode is now the dominant cost; the next levers are pipelining decode against push and turbo LZW, both requiring this instrumentation. The `perf:` line must stay available (BOOST_GIF_LOG_DIRTY_RECT) for any future playback work. |
| Wall clock depended on Wi-Fi; a DS3231 on the sensor bus now makes it battery-backed offline (2026-08-17, OTA via /api/v1 + API-verified on hardware) | The clock only ever came from a browser Sync over Wi-Fi; unreliable connectivity left the device on a frozen NVS clock with the dim schedule disabled. User fitted a DS3231 (0x68) on the sensor I2C bus (GPIO18/17, port 0). | There was no RTC/NTP anywhere: `boost_model_set_time()` (web `POST /api/v1/time`) was the only settimeofday source, and a power cycle froze the NVS epoch because the monotonic checkpoint dies with it. The DS3231 is a third device on the already-owned sensor bus. | DS3231 driver lives in `boost_sensors.c` (same bus, reset, admin lock, 100 kHz): `boost_sensors_rtc_read/write`, probe 0x68 in `detect_sensors()` (idempotent handle teardown before re-detect), OSF/BCD/range validation so a fresh part never seeds `2000-01-01`, 24-hour-mode burst writes. `boost_model_seed_clock_from_rtc()` (new) seeds `settimeofday`, sets `s_clock_trusted = true` and refreshes the NVS epoch checkpoint as a warm fallback; `main.c` runs sensors init + seed BEFORE `boost_model_boot_brightness()`/`boost_display_start()` so a night boot with an RTC comes up dim with no Wi-Fi. `boost_model_set_time()` additionally writes the RTC, making Sync the calibration action. No-RTC/OSF/read-failure falls back to the previous frozen-NVS + untrusted behavior. Web UI: `timezoneOffsetMinutes` (DS3231 keeps UTC) and Sync Time remain; the cockpit numeric offset box is now a fixed-offset Time zone dropdown (39 entries, `tools/embed_web.py` regenerated) that is set once and is no longer overwritten by the browsers live offset on refresh. | The DS3231 (0x68, sensor bus) is the battery-backed clock authority when present; its read must reject OSF/garbage/implausible time and the seed must run before boot brightness is decided. Never move sensors/seed back after `boost_display_start()`, and keep `s_clock_trusted` false for a frozen NVS restore so the no-RTC path still boots bright. Re-verify over `/api/v1` after OTA: `epochMs` current with no sync; `sensors/scan` lists 0x68; a night-boot dims without Wi-Fi; `POST /time` then power-cycle still shows current time (RTC persisted). **Verified 2026-08-17:** OTA boots v0.7.1-65-gb14e8e4; `sensors/scan` lists 0x68; `epochMs` matches the host within a second with no browser sync; the dim schedule engaged (brightness 25%) when the window was temporarily bracketed around now, then restored; `POST /time` then reboot re-seeded from the RTC (delta <1 s) proving the write path. A stale `POST /time` from a browser with a 10-min-slow clock wrote the RTC 611 s off and the next boot seeded that stale value - the RTC only stores what the last Sync wrote, so the dashboard dropdown is the fix for the timezone, and a clock check before Sync is the user side. ADS1115 (0x48) was absent from the bus at this verification while 0x68/0x76 were present - unrelated wiring, noted for the other session. |
| A browser with a 10-min-slow clock wrote the DS3231 ~611 s off and the next boot seeded that stale time; the RTC "trusted whatever wrote it" (2026-08-17, built; OTA/API verification pending) | A browser whose system clock was 10 minutes slow sent `POST /api/v1/time` on a dashboard refresh; the device accepted it, wrote the DS3231, and the next boot seeded the stale epoch, leaving the whole clock 611 s wrong. The RTC is the battery-backed authority, so a wrong client was silently corrupting it. | `boost_model_set_time()` validated only `epoch_ms > 0`; the RTC WRITE path had no plausibility or authority check, while the READ path already rejected OSF/garbage/<2023. Any `POST /time` (refresh auto-sync or manual Sync) could therefore write any epoch to the RTC. | `boost_model_set_time()` now enforces the shared `BOOST_RTC_EPOCH_MIN_MS` floor (>=2023) and, when a valid DS3231 is present and readable, rejects a client epoch more than `BOOST_RTC_SYNC_TOLERANCE_MS` (5 min) from the RTC with `ESP_ERR_INVALID_STATE`, mapped by `time_post` to HTTP 409 `clock_rejected` - evaluated BEFORE settimeofday/NVS/RTC write, so a rejected sync corrupts nothing. OSF/unreadable/absent RTC falls through (first seed / battery change). The DS3231 drifts ~63 s/year, so a >5-min client gap is a wrong client, not a correction; corruption within the window self-heals on the next correct sync, beyond it pull the battery to reset OSF. Web `syncTime` maps `clock_rejected` to a clear message. | The RTC is the WRITE authority once valid: reject any client sync more than 5 min from it (409 `clock_rejected`, before the system clock/NVS/RTC are touched); accept any plausible epoch only when the RTC is OSF/unreadable/absent. Re-verify: wrong epoch -> 409 + RTC unchanged; correct epoch -> 200 + RTC recalibrated; fresh part -> seeds. |
| I2C bus diagnostics: the ADS "dropped off" the scan without hardware changes, and a rapid scan burst wedged httpd (2026-08-17, source; OTA/API verification pending) | `/api/v1/sensors/scan` went `found:[]`, then `["0x48","0x68","0x76"]`, then `["0x68","0x76"]` with no hardware touched; later a burst of rapid scans left the board ping-alive but httpd-dead (not rebooting). | (1) The 4-ACK scan filter is a weak witness on this documented-marginal bus (a real device measured 0-4/32 ACKs, row 98) and the reader hammers the ADS at 62.5 Hz, so the ADS is the systematically most-likely false negative; an intermittent bus sampled 3x reads exactly like this. (2) `i2c_master_bus_reset()` takes no internal lock, and the DS3231 read/write were the only bus users outside the bus-admin mutex, so a recovery reset could FSM-abort a mid-burst RTC transaction. (3) `bus_recover()` ignored the ADS/BMP re-config returns - a failed ADS reconfig silently reads 0 V "successfully" (fresh timestamps, no fault). (4) Presence was a single-probe boot lottery never re-probed, so a device absent at boot stayed absent until reboot. (5) The scan held the bus-admin lock for up to ~22 s on a hung bus (112 x 4 x 50 ms), so queued scans starved the single httpd task. | (1) Scan capped to `SCAN_TIME_BUDGET_US` (5 s) so a hung bus cannot wedge httpd. (2) `boost_sensors_rtc_read/write` now hold the bus-admin mutex (bounded 500 ms `RTC_LOCK_WAIT_MS`), serializing against reset/scan like every other non-reader path. (3) `bus_recover()` logs re-config failures (a silent 0 V false-good is now surfaced) and calls `reprobe_absent()` to re-probe devices that were absent at boot - presence is no longer frozen forever. | Every I2C path outside the reader must hold the bus-admin mutex (the reset takes no lock); the live scan is a weak witness and must be time-capped so it cannot wedge httpd; recovery must honor re-config returns and re-probe absent devices. Re-verify over the API: a long scan on a hung bus returns within ~5 s and httpd stays responsive. |
| A DST-region user must re-pick the offset twice a year because the timezone was a fixed offset; the device now stores a POSIX TZ string and localtime() handles DST (2026-08-17, source; host build; OTA/API verification pending) | The timezone was a single fixed `timezoneOffsetMinutes`; a user in a DST region had to re-pick their zone each season, and the device clock/dim schedule/CSV were 1 h off during DST. | All UTC->local conversion did manual minute arithmetic with one fixed offset, so it could not know DST. The firmware had no timezone concept beyond that integer. | `boost_config_t` gains `timezone_tz[48]` (POSIX TZ string, e.g. `EST5EDT,M3.2.0/2,M11.1.0/2`), migrated in place from the prior layout (`boost_config_v2_t`); `boost_model_apply_timezone()` does `setenv("TZ")+tzset()` at boot and on change. The dim schedule and CSV now use `localtime_r()`, so DST is automatic. Because newlib has no `tm_gmtoff`/`timegm`, the effective offset is derived by comparing localtime vs gmtime via days-from-civil (`boost_model_utc_offset_minutes_at`); `/state` reports it (DST-aware) for the dashboard clock, while `/config` keeps the stored standard `timezoneOffsetMinutes` for the dropdown. The web dropdown carries the POSIX TZ string per option (US/CA/Europe/AU/NZ DST rules verified against GNU date; non-DST zones synthesize `UTC±H`); `/time` and `/config` accept `timezoneTz`. Legacy configs without a TZ string fall back to a synthesized fixed offset. Web assets + mock_server regenerated. | The timezone is a POSIX TZ string applied via `setenv("TZ")+tzset()`; every UTC->local conversion (dim schedule, CSV, effective offset) must go through `localtime()`/`localtime_r()` - never manual offset arithmetic - and the effective offset must be derived without `tm_gmtoff`/`timegm` (compare localtime vs gmtime). Re-verify on hardware: `POST /time` with an Eastern TZ string shows the correct DST-effective `timezoneOffsetMinutes` in `/state` and the right local CSV timestamps. |
| MX-5 ND TPMS DIDs answered but were rejected as `undecoded`; the parser assumed a two-byte value (2026-08-15, flashed + measured) | On the Miata (CAN) the TPMS module answered every `22 2A xx` read with a valid UDS positive response, but no tire data reached the dashboard. Serial showed `DID 2A05: undecoded '622A058C'`. | The module answers these DIDs with a SINGLE data byte (`0x62 DID-hi DID-lo value`, a 4-byte response), while `boost_tpms_protocol_parse_uds_response()` hard-required `length == 5` (two-byte raw value). The `RAW_TO_KPA 1.373` scale (=350/255) is correct for the byte: 0x8C=140 -> 192 kPa ~= 28 psi. | `boost_tpms_protocol_parse_uds_response()` now accepts both `length == 4` (one-byte value, raw = `payload[3]`) and `length == 5` (two-byte value). `tools/test_tpms_protocol.c` gained a 4-byte case and the former 4-byte "wrong length" case became a 3-byte rejection. Verified on the car: `DID 2A05 = 127`, `2A07 = 131`, `2A06 = 143`, `2A08 = 145` (~25-29 psi, plausible for a stationary cold car). | The MX-5 ND TPMS pressure DIDs return a one-byte value; the parser must not hard-require a two-byte raw. Re-verify on the car that all four DIDs decode to plausible kPa/psi. |
| SoftAP starved by the zero-backoff STA reconnect loop; the dashboard was slow/unreachable on AP-only (2026-08-15, flashed + measured) | With a saved SSID out of range, the web UI over the SoftAP was very slow to load; once the STA associated, the AP was fast again. Serial showed `STA disconnected reason=201` every ~2.8 s. | AP and STA share one radio; the disconnect handler called `esp_wifi_connect()` immediately on every `WIFI_EVENT_STA_DISCONNECTED`, so an out-of-range SSID looped `scan -> fail -> reconnect` and repeatedly yanked the radio off the AP channel, starving the AP's beacons. | A one-shot FreeRTOS timer back-off (`WIFI_RECONNECT_DELAY_MS 10000`): the disconnect handler now resets the timer instead of reconnecting directly, and `IP_EVENT_STA_GOT_IP` stops it. The initial boot connect and user-initiated reconnect/config-change stay immediate. Measured: `reason=201` spacing went ~2.8 s -> ~10-15 s. | The STA auto-reconnect must back off (never reconnect immediately on every disconnect) or a persistent out-of-range SSID starves the SoftAP; the timer is the only auto-retry path, user-initiated paths stay immediate. |
| `demoFastSweep` did not survive a reboot; the Settings linear-sweep choice silently reverted to the organic waveform (2026-08-15, host build) | The dashboard demo selector offers Off / Demo / Demo + linear sweep, but the linear-sweep arm was transient: every boot came up on the organic sine sweep regardless of what the user last selected, while every other setting in the same panel persisted. | `s_fast_sweep` lived only in `boost_sim.c` and `boost_sim_init()` explicitly reset it to `false` every boot; nothing in the theme NVS store read or wrote it, and the web PUT only poked the runtime flag (`boost_sim_set_fast_sweep()`) with no `persist()`, so the choice was never saved. | The flag stays in `boost_sim.c` (single source of truth); `boost_theme.c` owns persistence exactly like `demo_mode`. New NVS key `demo_fast_sweep` in the same `boost` namespace, written in `persist()` from `boost_sim_fast_sweep()` and loaded in `boost_theme_init()` (applied via `boost_sim_set_fast_sweep`). `boost_sim_init()` no longer resets the flag, so the boot-time load (main.c runs `boost_theme_init()` at line 101 before `boost_sim_init()` at line 128) survives into ticking. New `boost_theme_set_demo_fast_sweep()` is the single write path (runtime set + persist); the web PUT calls it instead of poking the sim directly, and the GET already reads `boost_sim_fast_sweep()`. Stored and toggled independently of `demo_mode` - it only has an effect while demo mode is on. Comments updated in `boost_sim.h/.c`, `boost_web.c`, `web/settings.html` (hint no longer claims transient) and `tools/bench_fast_motion.py` (cleanup still restores the organic waveform after a run); web assets regenerated. | `demoFastSweep` must persist across reboot exactly like `demo_mode` (NVS `demo_fast_sweep`, loaded by `boost_theme_init` before the sim ticks). Never reintroduce a `s_fast_sweep = false` reset in `boost_sim_init()` - the boot value comes from the theme store load. Keep the two flags separate; a persistence change to one must not couple the other. |
| Mode-01 PIDs read 0 on the K-line Camry mule; header switching applied CAN IDs to ISO 9141-2 (2026-08-14, flashed + measured) | In the 2003 Toyota Camry (ISO 9141-2 K-line, engine running) the FD+ links up and `ATRV` reads ~13.5 V, but rpm/speed/coolant all read 0 in the web UI. Serial (USB-JTAG `/dev/ttyACM0`) showed the ELM init completes, the `0100` prime **succeeds** (`protocol primed: 0100='4100BE1FA811'`), and then every mode-01 PID and TPMS DID returns `NO DATA` forever. | The prime runs on the ELM's auto-detected default header, which is correct for K-line. But the poll loop then unconditionally switches the header to `ATSH 7DF` for mode-01 PIDs (and `ATSH 720` for TPMS DIDs). `7DF`/`720` are ISO 15765 CAN identifiers; issued as `ATSH` on ISO 9141-2 they replace the correct K-line header with garbage, so the ECU never answers and every request returns `NO DATA`. The init-time `ATDP` also read `AUTO` because it was queried before `ATSP0` had locked anything, so the code had no locked-protocol signal to gate on. | The header switch is now **CAN-only**. `boost_obd.c` re-queries `ATDP` once after the `0100` prime (the point where the protocol is actually locked) and sets `proto_is_can = strstr(reply, "CAN") != NULL`. Only when `proto_is_can` does the loop set `ATSH 720`/`ATSH 7DF`; on a legacy K-line/J1850 bus it keeps the auto-detected default header for the mode-01 PIDs (so the Camry reads rpm/speed/coolant) and skips the Mazda TPMS DID phase entirely (no such module on that bus; `pending_mask` never fills, so TPMS correctly ages to STALE/DISCONNECTED). `proto_is_can`/`proto_checked` reset on link drop so a reconnect re-detects. The Miata path (CAN) is byte-for-byte unchanged. | The header-switch guard must key off the LOCKED protocol (an `ATDP` after the prime), never the init-time `AUTO` read; and `ATSH 7DF`/`720` must never be sent on a non-CAN bus. **Verified on the Camry** (built + flashed on a native ESP-IDF 5.5.1 Linux host, USB-JTAG): `ELM protocol locked: AUTO, ISO 9141-2 (CAN=0)` then live decodes — `PID 010C = 667.8..708.5` rpm (idling), `0105 = 85.0` coolant, `010D = 0.0` speed (parked), `010F = 55.0` IAT, `0111 = 15.7` throttle, `0110 = 3.7` MAF; only `010B`/`012F` return `NO DATA`, matching the Camry's `BE 1F A8 11` support bitmask (MAP/fuel genuinely unsupported). Still required before claiming the MX-5 works: re-run on the ND (CAN) to prove the TPMS DIDs still decode with `ATSH 720`. |
| Boot dim schedule trusted a frozen clock; a board synced last night booted dim the next day (2026-08-14, built) | User powered up during daytime and the panel came up dim, outside the dim-schedule hours. | The dim schedule evaluated the wall clock via `epoch_ms_now()`, but across a full power cycle that clock is only a frozen NVS restore: `load_config` advances the saved epoch by the monotonic delta only when `now_mono_ms >= saved_mono_ms`, which a power cycle always fails (the RTC timer resets), so the clock stays pinned at the last Sync. A board last synced at night therefore read as "night" the following afternoon and booted at `brightness_low`. | `s_clock_trusted` (file-static bool) is set true only by `boost_model_set_time()` (a browser Sync) or by a boot restore whose monotonic delta survived (soft reset). `boost_model_schedule_wants_low()` returns false when `!s_clock_trusted`, so an unknown/frozen clock defaults to bright and the schedule engages only after the next Sync (the cockpit refresh auto-syncs, or manual Sync Time). `epoch_ms_now()`, CSV timestamps and `/state.epoch_ms` still report the best-effort restored clock, unchanged. | A dim-schedule decision must never treat a frozen NVS-restored clock as authoritative; the only times the schedule may trust the clock are after a Sync this session or a monotonic-preserving soft reset. Re-verify on hardware: power up during the day after a prior night-time sync -> boots bright; power up at night -> bright until the dashboard syncs, then dims. The night-boot "brief bright until Sync" is the accepted cost of no RTC/NTP, not a regression to patch over. |
| Two-finger hold → AP-join QR; CST9217 two-point touch vendored; panel boots dark then ramps (2026-08-14, flashed; on-glass pending) | User wanted a two-finger tap-and-hold to summon an AP-join QR, distinct from the 1 s hold-to-dim, a fresh boot that obeys the dim schedule without a bright/white flash, and a faster boot. | (1) The first two-finger attempt failed on glass because the read was wrong: the stock `waveshare/esp_lcd_touch_cst9217` driver caps the CST9217 to ONE point and never writes the read ACK, while the chip reports TWO points (the Waveshare demo's own SensorLib `TouchDrvCST92xx` sets `CST92XX_MAX_FINGER_NUM 2`, reads 15 bytes from 0xD000, then writes {0xD0,0x00,0xAB}). (2) The boot flash was the init table hard-coding `0x51 0xFF` (100%) before the schedule applied; the residual white screen was the panel's uninitialized white GRAM being shown at whatever brightness the init set. (3) The display bring-up alone took ~1.4 s because the vendored init table carried two 600 ms delays (0x2B page-address-set and 0x11 sleep-out). | (1) `boost_display.c` swaps the driver's `read_data`/`get_xy` for a vendored two-point read (15-byte read + ACK write, count at byte [5], point N at offset N*5+(N?2:0)), exposing `boost_display_touch_point_count()`; a 100 ms poll timer in `boost_page.c` shows a full-screen `lv_qrcode` overlay (4 s) encoding `WIFI:T:WPA;S:<ap_ssid>;P:boost1234;;` when the count is >= 2, dismissed by any fresh tap; the 1 s hold-to-dim is suppressed while both fingers are down. The corner-hold fallback was removed. `CONFIG_LV_USE_QRCODE=y`; the SSID is read from `boost_network_get_status().ap_ssid` and the password is the shared `BOOST_AP_PASSWORD` in `boost_network.h`. (2) `boost_display_start(int)` boots the panel at 0% (`boost_display_start(0)`), the first frame renders dark, then brightness ramps to `boost_model_boot_brightness()` (dim-schedule night level) after a 100 ms settle — verified: boot logs one `brightness target=25%` request, no flash. (3) Init delays cut: 0x2B 600→0 ms and 0x11 600→120 ms (reset already provides 150 ms of settle), saving ~1.1 s of boot. | Boot brightness and the two-finger QR are hardware-verified; the faster init timing (0x11 at 120 ms) needs a visual check that the first frame is clean on glass. Do not re-add the single-point cap or re-add the corner-hold; the vendored read replaces the driver's function pointers, not `managed_components/`. Any touch change must keep the 0xD000 decode, the ACK write and the mirror_x/mirror_y applied by `esp_lcd_touch_get_data()` in agreement. |
| Dim-schedule re-apply tracks the desired level, not the minute; a manual hold-to-dim survives until the schedule truly transitions (2026-08-13, flashed) | User observed the one-second hold-to-dim reverting after roughly 30-60 s with no schedule change. The old once-a-local-minute guard (`s_last_schedule_minute`) re-applied the schedule every minute edge, so any manual override was clobbered at the next minute tick. | The minute counter conflated "the schedule's desired state is unchanged" with "a minute passed"; a manual brightness override was invisible to it, so the next heartbeat re-asserted the schedule. | `s_last_schedule_low` (-1 = unknown, 0 = high/day, 1 = low/night) replaces the minute counter in `boost_model_apply_schedule()`: it re-applies only when the schedule's own desired level transitions, or when `pending=-2` forces a re-eval after a config change. A manual hold persists until the schedule genuinely flips. | Any future dim-schedule logic must re-apply on a desired-state transition, never on a fixed cadence; a once-a-minute heartbeat re-asserts the schedule and destroys manual overrides. |
| Dyno Cell readout invalidation tightened to per-glyph ink boxes (2026-08-13, flashed + measured) | The dyno readout was five fixed-size LVGL label objects (47x58 each); `lv_label_set_text()` flushed the whole slot box on every digit change, ~2,726 px vs ~1,900 px of actual glyph ink per cell. The user asked for zero wasted pixels on readout invalidation. | LVGL labels cannot invalidate tighter than their object box, and shrinking the box breaks the fixed-cell layout (text_align CENTER re-centres in the new box). The codebase already had the answer: the vault readout and neon cells draw via a styleless container + `LV_EVENT_DRAW_MAIN` and invalidate explicit tight boxes. | The five labels became one `s_arc_readout` container (230x66, covers every cell's ink) with `draw_arc_readout()`. Each glyph's ink box is derived from `lv_font_get_glyph_dsc()` using the exact `lv_draw_label` letter_coords math (lv_draw_label.c:610-613: `x1=pen+ofs_x`, `y1=baseline-box_h-ofs_y`) with the pen centred on the slot by the glyph advance (`pen_x = slot_x - adv_w/2`, which reproduces the old 47-wide CENTER-aligned label placement bit-for-bit). Invalidation is the union of the old and new ink (+1 px AA margin) of only the changed cells; the sign's x move unions both positions; a zone-colour flip repaints every visible cell. Blank (' ') cells have zero ink and contribute nothing. Decimal cell never changes, so it now only repaints on a colour flip. | Sim dyno-cell audit 0 severe / 0 stale (517 compares) AND 4-state screenshot diff vs the pre-change build is **0 differing pixels** (byte-identical rendering); flushed px/cycle 14,677 -> 11,271 (**-23%**). Board flashed: cadence min 55 / median 62, teTimeouts 0. | Any future readout change must keep draw and invalidation sharing the same `arc_readout_ink_box()`/pen math and re-run BOTH the audit and a screenshot diff vs the prior build - the audit alone only proves self-consistency, not that the glyphs still land where the labels put them. |
| Dyno Cell readout enlarged to 60 px Archivo Black; readout + PSI/PEAK/DEMO stack moved down 20 px (2026-08-13, flashed + measured) | User asked for a slightly bigger boost readout moved down a little, keeping the gap to the PSI/PEAK/DEMO stack underneath (push it down by the same amount); the web mirror takes the same moves except it keeps its readout text size. | The 56 px readout sat at slot centre y=-4 (ink ~-36..+4) with PSI at +65 / PEAK +93 / DEMO +121. Simply enlarging the font without repitching would let adjacent digits nearly touch (56 px digit advance 37, widest box 36 -> 60 px advance 40, widest box 38). | Readout font -> `archivo_black_60.c` (lv_font_conv `--size 60`, same `32,0x2D-0x2E,0x30-0x39` range; `archivo_black_56.c` left in tree, no longer referenced). Integer pitch widened 37 -> 40 (tens -62 -> -65); fractional gap kept 33 (ones -25, decimal 8 = the 1/4-of-gap rule, tenths 41); slot 40x64 -> 44x68 so the 38 px widest glyph stays inside its own invalidation; sign offsets re-hug the digits (-53/-90 -> -55/-95). Readout moved down 20 px via shared `VALUE_READOUT_Y` 16 (was -4, used by the slot build AND the sign re-align in `update_arc`). PSI unit mark +65 -> +85 (background canvas), PEAK +93 -> +113, DEMO +121 -> +141, so the readout->PSI/PEAK/DEMO spacing is preserved. Web `drawArcGauge`: readout baseline cy-16 -> cy+4, PSI/PEAK/DEMO +20, readout font stays 56*scale (unresized per request). | Host sim dyno-cell audit 0 severe / 0 stale (517 compares, sweep crosses both thresholds incl. the sign path); screenshot measurement confirms readout ink y 216-257 (center 236 = +4, 42 px tall), PSI ink mid 318, PEAK ~346. Firmware built + flashed; board on dyno-cell/demo at 60+ fps, teTimeouts 0. | Any future readout font/size change must re-derive pitch from the generated advance (60 px: digits 32-38 box / 40 advance; decimal sits at 1/4 of the ones->decimal gap from centre) and re-run the dyno-cell audit. `archivo_black_56.c` (and its CMake entries) can be deleted next font pass. |
| Dyno Cell readout grown to 75 px Archivo Black, then settled on 65 px; zone word bumped to Montserrat 24 then back to 20 (2026-08-13, flashed) | Follow-ups to the 60 px readout row: the user asked to try 75 px on the physical display, then pulled it back to 65 px; the VAC/ATMO/BOOST zone word was made larger (Montserrat 24) then reduced again to 20. The readout keeps the stack relationship from the 60 px row (PSI/PEAK/DEMO at +85/+113/+141). | Font metrics scale nonlinearly; each size needs its own slot/pitch re-derivation from the generated glyph descriptors. | 65 px font `archivo_black_65.c` (lv_font_conv `--size 65`; digit advance ~43 px, widest box 41 px, line_height 47). Geometry: slot 47x58, integer pitch 43 (tens -70), fractional pitch 36 (ones -27, decimal 9 = 1/4 rule, tenths 45), sign gap 32 (SIGN_ONE -59 / SIGN_TWO -102). `VALUE_READOUT_Y` stays 6. Zone word `lv_font_montserrat_20` at y=-88. Web mirror: zone font 20*scale, readout baseline stays cy-6, PSI/PEAK/DEMO unchanged; assets regenerated. `archivo_black_75.c` removed from CMake but left untracked/regenerable. | Host sim audit 0 severe / 0 stale (517 compares). Sim measurement: readout bright band y 211-256 (center 233), PSI band y 312-324 (center 318) — the readout->stack gap is preserved. Firmware built + flashed; board clean boot, dyno-cell/demo cadence min 57 / median 60, teTimeouts 0. | Keep `archivo_black_60.c`/`archivo_black_65.c` and the 56/75 experiments until the next font cleanup; the live reference is 65 px. Any future size change re-derives pitch from the generated advance and re-runs the dyno-cell audit. |
| Background log ring extended from ~2 minutes to ~1 hour (2026-08-13, source + docs; not yet built/flashed) | The RAM log ring held 1,800 samples at 12.5 Hz = **2 minutes 24 seconds**, too short to record a drive or bench session for later CSV review. | The retention window was the ratio of two coupled constants: `BOOST_LOG_CAPACITY 1800` and a hard-coded "every fifth 16 ms sample" divider (`s_log_divider >= 5`). | `BOOST_LOG_INTERVAL_MS 200` (5 Hz) with a time-based gate (`uptime_ms - s_log_last_ms >= INTERVAL`) replaces the sample-count divider, and `BOOST_LOG_CAPACITY 18000` (= 3600 s x 5 Hz) gives a one-hour window. Ring grows 43,200 -> 432,000 B, still `MALLOC_CAP_SPIRAM` (external PSRAM, ~6.4 MB free), never internal DRAM. Export path unchanged (`boost_web.c` keys off the macro); CSV is ~1.1 MB generated on the fly from the ring and streamed, never persisted. `s_log_last_ms` resets in `clear_logs`. | Keep the rate and the capacity documented together (capacity / interval = 3600 s). Verify on hardware that the CSV export returns 18,000 rows after the ring wraps (strictly increasing `uptime_ms` at a 200 ms median, `badTimestampCount 0`) and that the PSRAM ring allocates without pushing anything into internal DRAM. |
| Slowing the BLE connection interval (and coex-prefer-WiFi) made the web mirror WORSE, not better (2026-08-13, flashed + measured) | User reported the web boost-gauge mirror "much more laggy" after the OBD2 BLE central went live. Research to validate the shared-radio claim and test two candidate levers: a slower BLE connection interval, and `esp_coex_preference_set(ESP_COEX_PREFER_WIFI)`. | The lag is real WiFi/BLE coexistence — the FD+ negotiates a **7.5-15 ms** connection interval (via the **L2CAP** connection-param-update path, `BLE_GAP_EVENT_L2CAP_UPDATE_REQ`, NOT the LL `CONN_UPDATE_REQ` event — so a handler on the latter never fires and NimBLE auto-accepts). The 2026-07-26 spike flagged "active connection" as its biggest untested case; this is that test. **Both candidate levers failed and were reverted.** (1) Slowing the interval (30-50 ms connect request + rejecting the FD+'s 7.5-15 ms L2CAP update): the FD+ bunches its ELM traffic into longer, less-frequent bursts, so each BLE event blocks the radio longer — measured WS frames 939→~700/15 s and HTTP p50 27→~95-115 ms. (2) `esp_coex_preference_set(ESP_COEX_PREFER_WIFI)` is **deprecated** (header says use `esp_coex_status_bit_set`) and also made WiFi worse. | No code change shipped — the baseline (20-40 ms connect request, FD+ L2CAP-updates to 7.5-15 ms, BALANCE coexistence) is the best measured state. The physical gauge is unaffected by all of it (renderFps 56-62, on the display path, not the radio). The `esp_coex` REQUIRES/`#include` and the interval constants/handlers were all reverted. | Do not re-attempt "slower BLE interval" or `esp_coex_preference_set(ESP_COEX_PREFER_WIFI)` to fix web-mirror lag: both were hardware-measured as net-negative (the slow interval makes the FD+'s bursts longer; the coex API is deprecated). The lag is the inherent cost of a chatty BLE central on the ESP32-S3's single 2.4 GHz radio; it does not touch the physical gauge and does not apply in the car (no LAN). If it ever must be revisited, the levers are (a) reducing ELM chatter (the bench `SEARCHING`/`NO DATA` spam is a worst case — a real car answers instantly), (b) `BT_CTRL_RUN_IN_FLASH_ONLY=n` which does not fit, or (c) accept it. |
| OBD freshness tracked decode-success instead of link liveness; readouts blanked every ~15 s on the bench (2026-08-12, flashed + measured) | rpm/speed/coolant went blank then `0` every ~15 s in the web UI. | `obd.valid` was driven by `s_last_ok_ms`, set only when a query *decoded* a value. On the bench (no car) only `ATRV` (battery) decodes; mode-01 PIDs and TPMS DIDs return `NO DATA`, and the FD+ spends ~1 s+ "searching" on the dead bus before answering, so the DID/PID reads (800 ms timeout) timed out, left their `NO DATA` reply as a stray that polluted the next request (the battery's `strtof` then failed), and the full rotation took ~13-15 s — right at the 15 s stale window, so `ageMs` crossed the limit and blanked the readouts once per rotation. | Track link liveness instead of decode success: `boost_obd_elm_last_reply_ms()` records when any complete ELM reply (`>` prompt) arrives, and `obd.valid`/`ageMs` use that timestamp. Raised DID/PID/battery timeouts 800 -> 2000 ms so slow `NO DATA` replies arrive cleanly instead of as strays. Verified on hardware: `valid=True` continuously across a 30 s trace (ageMs steady ~2 s), battery 12.0 V, rpm=0 on the bench. | `obd.valid` means "the ELM is answering", not "a value decoded" — `NO DATA` is a valid reply. Keep DID/PID timeouts >= the adapter's worst-case search delay so replies are never strays that corrupt the next request. The bench blanking does not reproduce in the car (PIDs answer instantly), but the liveness semantics are also what make a dropped link blank correctly. |
| BLE OBD2 central: GATT discovery + reconnect bugs fixed, link verified on hardware (2026-08-12, flashed + measured) | After the RAM fixes, the FD+ connected but the link dropped during GATT discovery (`lastError` reported 3 = HCI "Hardware Failure"/EINVAL). Serial — the only place the real fault is visible — showed the chain. | Four bugs. (1) `ble_gattc_disc_all_chrs(conn,1,0xFFFF)` walked the whole handle space; the FD+ doesn't terminate the "Read By Type" walk, so `prev_handle+1` overflowed to 0 and `ble_att_clt_tx_read_type` returned EINVAL. (2) `ble_gattc_disc_all_dscs()` starts at `start_handle+1`, so passing `rx+1` (already the CCCD handle) skipped it and made start>end → EINVAL. (3) The CCCD walk's normal EDONE completion was misread as "no CCCD" — the subscribe write had already succeeded, then the callback tore the link. (4) On reconnect after an adapter power-cycle, `init_idx` was never reset, so the ELM init (ATZ..ATSP0) was skipped and the re-powered adapter kept default ELM settings → no fresh reads (`ageMs` climbing, `valid=false`). | (1) Discover services first (`ble_gattc_disc_all_svcs`), then chars within the chosen service's bounded range (FD+ = 0x0009..0x000e). (2) Pass the RX char's VALUE handle (not `rx+1`) to `disc_all_dscs`. (3) Track `s_cccd_found`; only report "no CCCD" if the walk completed without seeing one. (4) Reset `init_idx=0` + `boost_obd_elm_reset()` on link drop so init re-runs on reconnect. Also exposed `obd.lastError` in `/state` (NimBLE status of the last failed step) and gated the battery readout on `obd.valid` (it showed a stale 12 V while disconnected). **Verified on hardware:** FD+ link up (write 0x000e / notify 0x000b), `ELM init complete`, `ATRV` returns the bench 12.0 V, link stable 74 s+ (`obd.state=3`, `valid=true`). | The serial NimBLE log is the primary GATT bring-up diagnostic; `obd.state`/`lastError` narrow it but the ATT walk's exact fault only shows on serial. On the bench (no car) mode-01 PIDs and TPMS DIDs correctly return `NO DATA` — only `ATRV` succeeds, so `obd.valid` tracks the battery read alone; a blank readout on the bench is not a code bug. Reconnect MUST re-run ELM init (power-cycled adapters lose ATE0/ATS0/etc.). |
| BLE OBD2 central: RAM collision with the display, boot-loop on failure, and the fixes (2026-08-12, flashed + measured) | Enabling the OBD2 BLE link on hardware first showed `obd.state` stuck at "Off"/"Disconnected" and never connected. Serial showed `nimble_port_init failed: ESP_ERR_NO_MEM` with `internal_free=17103 largest_block=8704`. Moving the NimBLE host pools to PSRAM (`BT_NIMBLE_MEM_ALLOC_MODE_EXTERNAL`) made it fail *further* (controller printed its MAC, then `BLE_INIT: Malloc failed` + `LoadProhibited` panic) and **boot-loop**, because `tpmsBle` is persisted ON so every reboot re-ran the failing init. | Two stacking causes. (1) The BT controller allocates its buffer pool from DMA-capable internal RAM (`MALLOC_CAP_8BIT|DMA|INTERNAL`), the same pool the display double-buffer (37,280 B) and the region-dbuf scratch strips (4×18,640=74,560 B) had already consumed — the 2026-07-26 coexistence spike predates region-dbuf and never ran BLE alongside it. (2) `esp_bt_controller_enable()` does not fail gracefully on a bad alloc; it panics (LoadProhibited), which is the same unrecoverable-boot-loop class the ledger already warns about. | (a) `CONFIG_BT_NIMBLE_MEM_ALLOC_MODE_EXTERNAL=y` (host msys/ACL pools → PSRAM), `CONFIG_ESP_WIFI_IRAM_OPT=n` + `CONFIG_ESP_WIFI_RX_IRAM_OPT=n` (Wi-Fi hot code out of DIRAM), `CONFIG_BT_CTRL_BLE_MAX_ACT=3` (scan + connect instances coexist). (b) region-dbuf scratch reduced 4→2 buffers (`BOOST_REGION_DBUF_QUEUE_DEPTH 2`) — pixel-identical, freed 37,280 B DMA-internal; transfers are functionally blocking so the four were never pipelining. (c) A `OBD_BLE_MIN_DMA_BLOCK` (40,960 B) pre-init guard in `boost_obd_ble_init()` refuses to call `nimble_port_init()` below the largest-block floor, so a RAM-starved board fails gracefully (logged, link off, mock TPMS continues) instead of panicking/boot-looping. `boost_obd_ble_start()` bails when the host never came up. Result on hardware: `heap before BLE: internal_free=75631 largest_block=63488 dma_free=67843`, `NimBLE host up`, then a 15 s-on/3 s-off scan loop. | BLE and region-dbuf now coexist, but they draw from one DMA-internal pool; any future display-path change that grows internal DMA (more scratch strips, larger draw buffers) must re-check BLE init (`heap before BLE` log, `obd.state` reaching 1/3) AND run the cadence guard together. The pre-init guard must never be lowered past the controller's real need (~26.6 kB was observed to fail; 40,960 B is the floor). Cadence re-verified after the scratch reduction: dyno-cell + demo, min 59 / median 62 FPS, framesOverBudget 0 — pass. |
| BLE OBD2 central for the TPMS page (2026-08-12, firmware implemented + built; hardware link pending) | The TPMS page only ever showed mock data. Real tire pressure needs a BLE ELM327 adapter (the user's "vLinker FS+" is actually an **FD+** — the FS family is Classic BT, which the BLE-only ESP32-S3 cannot reach) talking UDS to the Mazda MX-5 ND TPMS module (header `0x720`, DIDs `0x2A05`-`0x2A08`). AGENTS.md gated TPMS BLE behind a verified adapter profile. | No BLE central existed on main. The research doc's NimBLE-Arduino API sketch is C++, and the ESP-IDF NimBLE in 5.5 **removed `ble_gattc_subscribe`** (subscription is a CCCD write now) and changed several structs (mbuf-based notify, new `ble_gap_disc_params`, the descriptor callback carries `chr_val_handle`). main's CMakeLists also runs a component-discovery pass **before Kconfig is populated**, so a `CONFIG_`-gated `bt` REQUIRES evaluated empty in that pass and stranded the NimBLE includes. | New `main/boost_obd_ble.c/.h` (NimBLE central: scan by name `VLINK`/`OBD`/`ELM` or 16-bit service UUID, unauthenticated connect, char discovery with known-UUID preference + first-writable/first-notify fallback, CCCD-write subscription, NVS-persisted peer for fast reconnect), `main/boost_obd_elm.c/.h` (`>`-paced ELM327 request/reply, timeout, trim), `main/boost_obd.c/.h` (poll task: `ATZ`..`ATSP0` init, TPMS DID reads via `ATSH 720` + `22 2A xx` alternating with mode-01 PIDs + `ATRV`, web state). Runtime toggle `tpmsBle` (theme store, NVS, default **OFF**) wired through `/themes` + `/themes/config`; flipping it starts/stops the BLE central live. Kconfig `BOOST_TPMS_BLE_ENABLED` (default y) gates the source files; a stub keeps the API when off. `sdkconfig.defaults` gains `CONFIG_BT_ENABLED`/`BT_NIMBLE_ENABLED`/`BT_CTRL_RUN_IN_FLASH_ONLY`/`BT_CTRL_BLE_MASTER`. OBD state (rpm/speed/coolant/map/iat/throttle/maf/fuel/battery + link state + peer) published to `/state.obd` and shown on the cockpit; Settings gains the toggle + link readout. The `bt` REQUIRES is **unconditional** (contributes nothing with `BT_ENABLED=n`) because of the discovery-pass gotcha. | Both ESP-IDF builds pass (BLE on and the stub-off path), host sim builds, `mock_server.py` round-trips `tpmsBle` and fakes a live link. **Hardware still required:** bench the FD+ link (service/UUID discovery log, `ATZ`/`ATI`/`ATRV` self-tests on a 12 V bench supply) and then tune the MS-CAN UDS sequence in-car (`ATSH 720` + `22 2A xx` is the documented FORScan mechanism but the exact protocol/switch needs the real vehicle). Do not claim real TPMS until the board shows OBD link READY and four fresh DID values. The `tpmsBle` default-off runtime toggle preserves the safety gate: a fresh boot never touches the radio. |
| Boost↔overboost crossing pinned at the hardware floor; dyno-cell flip invalidation tightened (2026-08-12, flashed + measured) | The user's report: all three faces stutter at the boost↔overboost crossing. Measured on the board with `tools/bench_fast_motion.py crossings` (linear sweep, teScanline/regionDBuf ON): crossing-window `worstRenderUs` median **dyno 52 ms / tube 48 ms / segments 40 ms**, 3-5 frames over budget each. The flip repaints the ENTIRE lit run in one frame because every run pixel changes zone colour. | The ~85k-px dirty region is the rect-invalidation floor for a ~135° run (30° chunks are the measured knee; 90°/15°/6° chunks and per-segment tight boxes all land 85-106k). The run raster is the wall: the S3's masked-blend/arc-mask rate (~0.5-0.75 Mpx/s) makes a ~30k-px recolor inherently ~40 ms; opaque RGB565 copies (3.16 Mpx/s) are impossible for curved shapes (an opaque tile paints its empty bbox corners over the face). The tube's A8 wedge tiles are PARKED (`else if (0 && ...)` in `build_neon` - three bake designs failed the stale-pixel audit), so the tube uses the radial-gradient arc; segments use the A8 blits; dyno the solid rounded arc. | The dyno value-arc invalidation used 90° chunks + `rounded=true` bboxes (every box inflated by the cap reach); tightened to 30° flat bboxes with end-chunk cap pads and interior AA margin (mirrors the neon knee, `invalidate_value_arc`). Measured on board: dyno crossing worst **52 → 41.5 ms median** (renderGapMax 52.7 → 42.3 ms), framesOverBudget median 4 (min 2). Dyno sweep guard holds: min 58 / median 60, teTimeouts 0, demand coverage 1.0. Segments A8 sprites verified still in place (135 tiles, 156,312 B, blitted with recolor). | Re-verify the crossing with `tools/bench_fast_motion.py crossings` after any renderer/invalidation change. Sub-20 ms ("no frames over budget") is NOT reachable for a single-frame full-run recolor on this hardware - it requires spreading the recolor across frames (a visible transition, rejected 2026-08-10). Proposals, not shipped. |
| The sim audit's dyno-cell sweep never crossed the overboost threshold (2026-08-12) | The audit's span was 19.0 for non-neon themes, capping psi at ~6.25, so the dyno-cell flip path (the full-run recolor) was never exercised by the stale-pixel audit - the ~23k "flip cycles" it reported were just the largest fast-motion frames, not zone flips. | The span condition only raised the peak for `neon`. | `sim/main.c` now uses span 22.0 for `dyno-cell` too, so the audit crosses 8.0 and stale-pixel-validates the dyno full-run recolor (and the tightened flip invalidation). | The host audit must cross every face's zone thresholds, not just neon's. |
| TE-scanline write-ahead (2026-08-11): the wide-region flip can skip the wait even when the scan is mid-band | The `teWaitForRegion` EARLY/LATE proof treats the scan being inside `[y0,y1)` as "unsafe, must wait for the next V-blank". For the wide neon flip bands that is up to a full ~16.75 ms period. But the burst writes faster than the scan (measured 31.4-31.6 us/row incl. CASET/RASET intercepts vs the scan's ~35.95 us/row), so a write started mid-band can finish the span before the scan reaches it - which has the exact one-frame-old semantics LATE already accepts. | The write's projected position at the scan's current time (rows_before + scan_row_now) sits at/beyond the span bottom + margin, so the scan reads old data for the whole span this pass. `C = (S*ts - y0*tw)/(ts - tw)` is the collision row; integer division truncates conservatively. | A WRITE-AHEAD middle case in `te_wait_for_region_spans()`: when EARLY/LATE both fail, `rows_before == 0` (first span only, because the EARLY projection is pessimistically rounded) and the panel measures faster than the write (`ts > tw`), accept the span if the projected collision row clears the bottom + margin. No new toggle (rides `regionDBuf`). One 121.6 us/row outlier was seen right after boot during settle, so the margin is NOT unconditional - hence the pending visual tear check. | Re-verified constant-slew tube/segments sweeps on the flashed build (`teTimeouts 0`, demand coverage 1.0). The visual tear check on glass remains outstanding for the whole flip-window set (deferral + write-ahead); do not claim tear-free until the user's eyes confirm it. |
| Neon flip deferral (word-first, arc-next-frame): the flip-window worst cycle shrinks, at the cost of exactly one frame of old-colour ring (2026-08-11) | The boost↔overboost zone flip recolors the whole lit run in one frame — the widest dirty region on the tube/segments faces (measured flip-frame flush 105,041 px tube / 125,192 px segments, host audit). The word, readout and peak all flip instantly; only the run is expensive. The prior banded-sweep attempt was rejected by the user as a visible multi-frame transition, so the recolor must stay a single-frame all-at-once repaint. | Deferring the run repaint to the NEXT sample moves the full-run recolor out of the flip frame without spreading it across frames: the flip frame carries only the cheap word/readout/peak repaints, and the next frame repaints the union of both full runs in the new zone colour. One 16 ms frame of old-colour ring at each crossing is the whole visual cost — a single-frame transition, not a sweep, so it does not repeat the rejected banded trade. | `g_neon_flip_pending` + `s_neon_flip_lo/hi` (non-static global so the sim can see it): the color_flip branch stores the full-run span instead of invalidating it; the top of `update_neon` consumes the pending span before the live logic so it unions with the new sample's own delta. Word/readout/peak/bar/bulb recolors are untouched and still flip immediately. **Sim audit is deferral-aware, not weakened:** it reads `g_neon_flip_pending` after each update and exempts mismatches ONLY inside the ring band (tube r 172-231, segments 177-231) ONLY on the frame where the flip was deferred; everything outside the band and every other frame must still be byte-clean. The guard was self-tested by deliberately breaking the consume — the audit caught the stale ring across 212 frames / 620,874 px, exit 4. | Host audits: tube/segments/marquee (incl. spin-on) 0 stale / 0 severe, dyno/night-city/big-digit clean, vault at its documented baseline (5 isolated 1-step AA seams), parity + geom green. Hardware constant-slew sweeps (`tools/bench_fast_motion.py sweep`, fresh boot per arm): tube **min 54 / med 58** (baseline 45/56), segments **min 56 / med 60** (baseline 29/45), marquee spin-off 55/59 (baseline 56/59, unaffected as designed), all arms `teTimeouts 0` and demand coverage 1.0. The first two marquee arms read low (40/53, 45/53) because `neonMarqueeSpin: True` was persisted on the board — that matches the spin-on baseline; re-measure spin-off with spin forced off. A fresh visual tear check on the physical panel is still required (the deferral changes ring timing at the crossing, and the pre-existing TE-scanline write-ahead also touches it). |
| Banded flip sweep for the neon tube was built, measured, then REVERTED on the user's visual review (2026-08-10) | The tube's boost↔overboost zone flip repaints the whole lit run in one frame, measured as a ~90-103 ms flip-window worst cycle (regionDBuf + TE-wait bound, not raster bound). A banded flip sweep (spread the recolor over N frames, the draw painting the run split at a sweep edge so the byte-exact audit stays clean) cut the flip-window worst to ~52 ms (4 bands) / ~69 ms (2 bands). But on glass it read badly: a visible ~70-130 ms orange sweep up the ring at every crossing (2 bands: ~32 ms), the inner/darker halo band appearing to lag the middle band during motion, and the VACUUM↔BOOST flip at the notch racing a tiny boundary across. The user judged it "worst of both worlds" and asked to revert. | The structural flip cost (flush + TE wait of the ~108k px merged region span) cannot be removed by raster work, and any recolor spread is visibly a two-tone transition at the crossing. The 4-band sweep's boundary persisted through fast motion (the tip kept growing while the edge advanced one band per frame), and sweeping a ~1 deg run at the VAC↔BOOST notch read as a colour race. | **Reverted entirely.** The tube keeps the pre-sweep single-gradient-arc full-run recolor (the measured ~90-103 ms flip worst is the accepted stutter). The audit waveform change that made the neon audit CROSS the overboost threshold was KEPT (it now stale-pixel-validates the full-run recolor path that the old peak-at-+5 psi waveform never exercised; 0 severe / 0 stale). TEMP gradient instrumentation globals were removed with the revert. | Do not re-attempt a banded/split recolor without a concrete reason the transition will not read as a two-tone sweep; the user has already rejected that trade. The known-good state is: gradient arc + A8 segment tiles + teScanline, flip-worst ~90-103 ms. A fresh visual tear check on glass for teScanline ON remains outstanding. |
| Contract amendment (2026-08-10): organic cadence is demand-aware; constant-slew remains direct | The 2026-08-09 contract required raw median `renderFps` ≥60 on both waveforms. Quantized faces legitimately report 23-30 FPS during organic dwell windows when no visible state changed, so that criterion confused absent demand with missed work. | Firmware now publishes `gaugeDemandPerSecond`: one count for each 16 ms gauge update that introduced at least one LVGL dirty area, coalescing multiple invalidations without creating any. `tools/bench_theme_matrix.py` gates organic runs on median `min(1, renderFps / demand)` ≥95% in demanded windows and reports all-idle runs as `NO DEMAND`; legacy firmware retains the old median-60 fallback. | The constant-slew sweep remains an unchanged direct median `renderFps` ≥60 capacity gate. Historic organic measurements remain valid observations, but statements that raw organic median below 60 is itself a contract failure are superseded. Always name the waveform and demand basis when interpreting `renderFps`; never reduce demand by throttling the 16 ms gauge path. |
| Neon Segments symmetric-difference invalidation and A8 band sprites improve the tail; combined scanline candidate reaches the sweep target but organic remains below 60 (2026-08-10) | Segments repainted too much in two independent ways. Same-side/same-colour movement invalidated the angular endpoint delta, which also reflushed the whole segment containing the old endpoint even when that segment's painted state did not change. Every dirty live segment then paid three `lv_draw_arc` rasterizations (halo/body/cap), and a zone recolour could re-rasterize roughly 18 x 3 bands in one cycle. Full-size Tube/Segments readout invalidation also retained the conservative label-box Y range despite immutable glyph sprites having exact ink bounds. | Added `boost_neon_seg_diff()`, derived from the same `boost_neon_lit_span()` contract as the draw, excluding the baked zero marker and returning the minimal inclusive segment ranges whose painted state changed. Baked all 54 x 3 lit bands once through the same `lv_draw_arc` geometry into 162 colour-independent A8 coverage tiles (149,840 B PSRAM), then recolour/blit them at runtime; persistent descriptors and pixel storage outlive asynchronous draw tasks, teardown drains draw units first, and allocation failure keeps the original live-arc renderer. Tube/Segments glyph Y invalidation now uses actual immutable-sprite bounds with a clamped 1 px AA margin; fallback and marquee retain conservative boxes. | Host: geom/unit and web parity green; 25 s Tube, Segments, Marquee, and Marquee-spin audits each **517 comparisons / 0 stale / 0 severe**. Segments used zero live ring arcs, cache build ~20 ms, and host p50/p90/max recorded 0.48/1.06/4.61 -> 0.40/0.77/2.37 ms at the same 17,644 px/cycle. Controlled firmware: 2,231,184 B, SHA-256 `D0F153F70204A641B78F6E08D9D27F8AEC448B50A09B099D1E77EA6E79810ADD`; serial proved `neon segment band sprites: 162 tiles, 149840 B`, with no alloc failure, panic, stack overflow, send-colour error, or TE timeout. A8 alone, two fresh-boot 30 s constant-slew runs: **55/59 and 53/59 min/median** versus the comparable committed pre-change 28/44. Same-firmware matched scanline A/B: OFF **55/59**, ON **56/61 and 55/61**; median worst cycle 34.6 ms OFF versus 23.9/24.4 ms ON, zero TE timeouts. This meets the constant-slew median target only as the combined candidate. Organic remains below contract: 90 s ON run slow quartile **23/26**, fast quartile **29/53**; full 30 s-per-arm matrix Segments **23/30**, Dyno reference **60/62 PASS**. Do not claim completion: fresh physical-glass tear/appearance inspection is required before accepting scanline ON, and organic median >=60 remains unmet. The intermediate XOR-only arm is not reproducible and must not be used as the release baseline. |
| TE-scanline writeback implemented; Vault PEAK object shrunk | The wide-band stutter (neon segments boost→overboost flip recolours ~18 segments x 3 arc bands, measured **29/45 min/median FPS** under the constant-slew sweep) is a "second-frame tax": when the scan is inside the dirty band, `te_wait_for_region_spans()`'s fallback waits for the next V-blank - up to a full ~16.75 ms period no matter how tall the band is. The CO5300 `set_tear_scanline` (0x44) lever was stubbed (`BOOST_LCD_TE_SCANLINE`) but never actually used. Separately the Vault PEAK tell-tale's LVGL object was 34x34 although its triangle ink needs at most ~24x24, flushing ~1156 px whenever the marker moves. | Waiting for V-blank is the only safe fallback when the scan is mid-band, but its cost is the whole remaining frame, not the band's height; the scan-position estimate also assumed every edge fired at row 0, which a scanline would break. | **Dynamic scanline writeback** (runtime toggle `teScanline`, persisted, default OFF like teSync/regionDBuf; applied at boot via `main.c` and via `PUT /api/v1/themes/config`): when EARLY/LATE cannot be proved, program 0x44 to just past the region's bottom edge (`y1` exclusive + `BOOST_LCD_TE_ROW_MARGIN`) so the next TE edge arrives as soon as the scan clears the band (~0.7-4.5 ms for a ~103-row band), then burst LATE-safe (same one-frame-old-band semantics as the existing LATE skip). The scan-position estimate anchors at the programmed line (`s_te_scanline_row`, -1 = V-blank), and both fresh-window shortcuts are guarded on that anchor. Only an edge after the applicable cutoff starts the burst: unchanged targets preserve an edge racing the wait; changed targets require an edge after successful 0x44 completion so an old-line edge cannot establish the new anchor. New `teScanlineWaits` metric on `/api/v1/state`; `tools/bench_fast_motion.py sweep` gained `--te-scanline true/false`; `crossings` captures both threshold directions; `tools/mock_server.py` round-trips the field. **Vault PEAK object**: 34x34 -> `VAULT_PEAK_MARK_SIZE` 26 with the ink-extent math documented; `LV_ALIGN_CENTER` keeps mx/my fixed so the rendered pixels are byte-identical. | Host: vault audit **0 severe / 0 stale** (414 compares, 4 px = the documented isolated 1-step AA seams; flushed px/cycle mean 9879 vs 9862 pre-shrink baseline), neon geom green, sim + ESP-IDF builds clean. First hardware crossing A/B (2 events/direction; one-second telemetry windows, ~0.3-0.7 s attribution latency) showed the path active but **not a locked-60 fix**: Segments OFF 27 vs ON 34.5 median FPS (`teScanlineWaits` 0→12.5/s), Tube 47 vs 48.5 (0→19/s), zero TE timeouts throughout. Larger interleaved runs and the dyno-cell guard remain required for release evidence. A fresh **visual tear check on glass** is also still required; do not leave the toggle ON until confirmed by eye. Since both layouts remain below 60, next profile full-ring recolour and dirty-region work without visual compromise. |
| Neon: "reset to default colors" set the colours to Violet but left the preset selector where it was, so the two disagreed until the selector was cycled away and back; separately, selecting any non-Violet preset immediately reported the theme as `customized` without the user editing anything | Both `boost_theme_reset_colors()` and `boost_theme_is_customized()` compared/restored against `s_defaults[]`, which holds Violet because one palette has to be the compiled-in initial one. Neither knew about `neonPreset`. The false `customized` flag is what offers the reset, so the two bugs fed each other. | For `neon`, both now treat the SELECTED preset as the baseline: reset re-applies `apply_neon_preset()`, and `is_customized` compares against `s_neon_palettes[preset]`. | `tools/test_neon_geom.c` covers the full cycle (select a preset -> not customized; edit -> customized; reset -> back to THAT preset's colours with the preset unmoved). Verified end-to-end over HTTP for two presets. Any theme that gains a "variant" setting needs the same treatment - a table default is not the same thing as the user's current baseline. |
| The dashboard's colour picker closed by itself a second or two into typing a value or holding a slider | `renderThemes()` rebuilds the theme list with `replaceChildren()`, destroying every `<input type="color">` in it - and the picker's own edits schedule that rebuild: `input` fires, `queueThemeConfig` debounces 250 ms, the PUT resolves, and the response handler calls `renderThemes()`. Destroying a focused colour input closes its native dialog. | Defer the rebuild while a colour input is focused (`trackColorEditing`), and run the pending one when it closes. The gauge canvas still repaints from the `input` handler, so the live preview is unaffected. | Any poll- or response-driven `replaceChildren()` over a container holding focused, stateful controls (colour inputs, open selects, text fields mid-edit) will fight the user. Guard the rebuild, do not shorten the debounce. |
| Simulator screenshots were validating the wrong colour table, silently, for an entire session | `boost_theme_find()` reads `s_themes` directly and `ensure_loaded()` only memcpys `s_defaults` into it; `apply_neon_preset()` runs from `boost_theme_init()`, which `sim/main.c` never called. So every sim render showed the compiled-in palette regardless of `neonPreset`, and a preset's colours could not be checked there at all. It stayed invisible because `s_defaults`' neon entry and the Violet preset were being edited together - the moment one changed without the other, a screenshot disagreed with the device. | `sim/main.c` calls `boost_theme_init()` before option parsing and gained `--neon-preset 0..3`; `s_defaults`' neon entry is realigned with the Violet preset and carries a comment that it must mirror it. | The sim is the primary verification loop, so it has to run the same init the firmware does. When a host harness and the device disagree, suspect the harness's initialisation before the rendering code - and be suspicious of any "default" duplicated in two tables that are edited by hand. |
| Neon readout: minus sign glow read as a solid slab, decimal halo cut off square at top and sides, and cell pitch kept having to grow to stop digits clipping each other | One cause: the baked glyph sprites were OPAQUE RGB565, so every tile painted its own black margin, and at the readout's pitch neighbouring tiles always overlap. The later blit erased the earlier glyph's glow and, for the widest digit pairs, columns of its ink. Each previous fix pulled the same lever - widen the cells until the margins stop colliding - which is what made the readout too wide and forced the decimal's glow margin to zero (cropping, not removing, the blurred halo). | Store one 8-bit A8 coverage plane per glyph and blit with `recolor`; LVGL blends an untransformed A8 image as solid-colour-through-mask, so zero coverage contributes nothing and overlapping glows composite. Decimal regains a full margin; cells pack to ink, not to margins; coverage is colour-independent so the zone dimension disappears (874 KB -> 149 KB at 118 px) and ink becomes a per-blit recolor tracking the live accent. The minus mark moves into the same pipeline (`neon_bake_sign_sprite`) - it was two sheared bars whose "glow" was the same bars inflated 5 px, which at a 6 px bar height on an 8 px pitch overlapped them and flooded the 2 px gap. | Never reintroduce opaque tiles for overlapping art. `neon_sign_x_span()` must bound the sign by its BAKED footprint, not by width-plus-pad: raising the pad to the blur's reach pushed the readout's dirty rect into the ring band, costing flushed pixels every readout update and leaving an AA seam where the arc got clipped (audit caught it as 1 severe px at r=199.6). |
| Neon tube: the white zero marker looked skinny, and appeared to jump sideways when crossing from vacuum to boost | The marker is baked into the static background, but the live lit run starts exactly at `a_zero` and sweeps outward at the marker's own radius and width, so it painted over whichever half lay on the value's side. Only 2 of the baked 4 degrees ever survived, and the buried half swaps sides at the crossing. Widening the bake alone could never help. The segments layout never had this because its loop skips the zero segment and lets the bake show through; the tube run is one continuous arc with no such seam. | Redraw the marker live after the run (`NEON_TUBE_ZERO_DEG`, +-3 deg), keeping the bake so it still shows with nothing lit. Costs one arc per frame, tube only. | Any face element drawn UNDER a live sweep at the same radius and width must be repainted after it, or verified to sit outside the sweep. Measured constant 6 deg at 233-239 deg in both vacuum and boost. |
| Neon ring's two-tone gradient disappeared on the panel - three bands read as one flat colour - while the web mirror still showed distinct zones but with all three zone colours converged | Two defects sharing a root. On the panel, `neon_lit()` had been changed to clamp overflow PROPORTIONALLY (divide by 255/peak) to fix an earlier zone-convergence bug; for a saturated entry that factor is ~0.46, so the "bloomed" body came out DARKER than the raw palette drawn behind it as the halo. Measured over four palettes the band ordering was inverted in 11 of 12 zones - the gradient ran backwards, not merely low-contrast. In the mirror, `neonLitColor()` still clamped PER CHANNEL, the original convergence bug, never ported; the parity test could not catch it because its own reference implementation encoded per-channel clamping too, so mirror and test agreed with each other while both drifted from the firmware. | `NEON_HALO_DIM` 0.55 - the ring's inner band is a DIMMED zone colour, not the raw palette entry, which fixes ordering at its source and costs nothing in zone separation (worst halo/body contrast 4 -> 125). `NEON_WHITE_LIFT` 0.35 - overflow desaturates toward white instead of being clipped (hue shifts, zones converge) or scaled away (hue kept, all gain lost). Net: 0/12 inverted, worst zone separation 158. Web reference now derives from `NEON_BLOOM`/`NEON_SAT`/`NEON_WHITE_LIFT` read out of `boost_gauge.c`. | A parity test whose reference restates the behaviour under test cannot detect drift - derive it from the firmware source. `tools/test_neon_web_parity.js` now also asserts the band-ordering property directly over all ten palette colours, so a bloom change that inverts the bands fails rather than merely looking wrong. |
| Entering the neon theme took ~350 ms against 45-100 ms for every other theme | The 466x466 background canvas was repainted and all 13 glyph tiles rebaked on every scene build. The device had never reported its own build time because the only timing log was gated behind `BOOST_NEON_DRAW_STATS`, a host-sim flag - so the cost had never been split or measured on hardware. | Log unconditionally (one line per scene build, split bg vs bake: it showed bg 223 ms + bake 214 ms). Memoize both across scene switches as `s_vault_bg_buf` already did. The glyph cache key is JUST the layout, which is only possible because the tiles are A8 coverage and carry no colour - no palette edit, preset change or zone flip can invalidate them. Background keys on `neon_bg_key_t` (layout, track, zero, and where zero lands on the sweep - one `psi_to_sweep()` call rather than psiMin/psiMax/zeroAngle separately, taken from the same call the paint makes so it cannot disagree). | Verified on hardware in both directions via serial: re-entry 2 ms (both cached), preset change with a different `track` 225 ms (bg repaints, bake cached), same preset again 2 ms, layout change 439 ms (both rebuild). A cache whose invalidation is only reasoned about is not verified - exercise the paths that MUST rebuild, not only the fast path. |
| Three consecutive commits of neon web-mirror work were built and flashed with none of it live on the device; symptom presented as a firmware rendering bug (zones converged in the browser but correct on the glass) | `main/generated_web_assets.c` is regenerated by hand and is NOT part of the ESP-IDF build (AGENTS.md already required the step; it was simply not run). Compounding it, the assets are served gzipped, so grepping the raw HTTP response for a newly added token finds nothing whether the asset is current or stale - which produced a confident wrong diagnosis before the right one. | Ran `tools/embed_web.py`, reflashed, and verified by DECOMPRESSING what the device serves. | Treat "the panel and the mirror disagree" as a stale-asset hypothesis first, before a rendering one. Verify served assets by decompressing, never by grepping the raw response. See the Web assets section for the one-liner. |
| Earlier | AMOLED became half-white/half-green with `ESP_ERR_NO_MEM` and `send color data failed`. | Stock BSP placed LVGL buffers in PSRAM and the bounce-buffer path failed under partial refresh. **Corrected 2026-07-28:** this row previously read "ESP32-S3 SPI GDMA could not stream them", which overstates the mechanism. `SOC_PSRAM_DMA_CAPABLE=1` on the S3 and other GDMA peripherals on the same chip DMA from PSRAM routinely (i80 LCD, RGB LCD, UHCI, parlio, camera DVP). The real constraint is narrower: the general-purpose SPI master driver hard-codes `access_ext_mem = false` on its GDMA channel (`esp_driver_spi/src/gpspi/spi_common.c:257-263`, directly above `// TODO: add support to allow SPI transfer PSRAM buffer`), so PSRAM sources get bounce-copied per transaction. A driver configuration choice with an open upstream TODO, not a hardware incapability. | Dedicated `boost_display_start()` with internal DMA buffers, bounded strips, and the existing partial-refresh/rounder path. | Hardware 30-second soak, no serial display errors, and median physical cadence ≥60 FPS. Do not cite this row as evidence that S3 DMA-from-PSRAM is impossible. |
| Earlier | Large media writes reached approximately 172 s; a tuned SPIFFS run measured 7.37 s but remained fragile. | SPIFFS garbage collection/large-file staging was the bottleneck and was not a robust atomic media store. | Raw `media` partition with inactive-slot streaming, payload CRC, newest-valid-generation scan, and committed-header-last publication. | Complete 1,379,129-byte hardware upload in 7.504 s; verify reboot selection and preservation on abort. |
| Subsequent | Upload replacement and Delete must not race, and a canceled transfer must not destroy the old GIF. | Publication and request ordering must be serialized; an incomplete inactive payload is never a committed media slot. | Browser aborts XHR and waits for settlement before DELETE; firmware serializes operations and returns 409 for overlap; abort preserves the old slot. | Exercise cancellation, overlap rejection, and two repeated deletes on hardware. |
| Current architecture | Physical, network, browser, fallback, and sparkline rates can be mistaken for one cadence. | Different producers and renderers have different budgets. | Explicit 16 ms/~60 Hz physical path; fixed 3-client WebSocket pool with one heap-owned in-flight frame per client, 750 ms application heartbeat, and 62.5 Hz notification-driven broadcast; rAF/35 ms EMA smoothing with ordered `uptimeMs` targets; 4 Hz HTTP/sparkline paths; DPR cap 2 and GIF preview disabled. | Keep rate-specific metrics and verify physical cadence separately; the badge must identify WebSocket versus HTTP fallback. |
| Current architecture | Concurrent or stale dashboards evicted each other, causing transport churn and out-of-order target jitter. | Single-owner WebSocket server forcibly closed the old file descriptor whenever a new dashboard connected. | Fixed pool of 3 WebSocket clients; each client has one in-flight heap-owned frame, bounded 62.5 Hz broadcast, and a 750 ms browser heartbeat consumed by the server. | Three clients must remain WebSocket OPEN while a fourth uses HTTP fallback; browser rejects non-newer targets and resets smoothing timing after gaps over 1 s. |
| Current architecture | Local CSV timestamps carried a misleading timezone suffix and time behavior was unclear across reboot. | Timestamp formatting conflated local text with offset metadata; dashboard open was mistaken for synchronization. | `timestamp_local` uses `%Y-%m-%dT%H:%M:%S` without suffix; `utc_offset_minutes` stays separate. Sync Time POST supplies `Date.now()` and configured offset; firmware calls `settimeofday`, saves epoch + monotonic checkpoint/config to NVS, and restores/advances by monotonic delta when applicable. | Hardware CSV: 1,800 rows, `badTimestampCount 0`, offset `-300`; no RTC/NTP resync in this path, so only the Sync Time control synchronizes. |
| Current architecture | A fourth dashboard appeared to fail completely or churned `Disconnected` while HTTP fallback was healthy. | The three-client pool rejects only the newcomer, but browser fallback lost its 250 ms constant and reconnect attempts overwrote healthy fallback status. | Restore `POLL_FRAME_MS = 250`; keep `Live` after successful state polls; do not downgrade status merely because a retry starts. | Hold clients 1–3 open, open client 4, verify clients 1–3 remain open while client 4 polls at 4 Hz and retries every 1 s; only total transport failure may show `Disconnected`. |
| Current architecture | GIF playback ownership was unclear and could be described as a project-written decoder. | The pipeline mixes custom storage/UI/display integration with locally patched third-party LVGL and AnimatedGIF decode layers. | Document the boundary: custom dual-slot mmap and widget lifecycle; LVGL timer/wrapper; AnimatedGIF parsing/LZW/composition; zeroed full canvas and standard non-turbo path for delta/disposal correctness. | Verify `GIF_openRAM`/`GIF_playFrame`, keep mapping alive through widget destruction, test delta/disposal GIFs, and keep the internal-DMA CO5300 flush separate from decode changes. |
| Current architecture | Reflashing while a committed GIF existed caused a repeatable `main` task stack overflow before networking started. | Boot-time payload validation put a 4,096-byte CRC scratch buffer on the 3,584-byte ESP-IDF main-task stack. | Validate the committed payload through a temporary read-only `esp_partition_mmap` and CRC it directly, then unmap; no full sector lives on the stack. | Reboot with committed media present and require `HTTP API ready` with no stack overflow, panic, or reset loop. |
| Persisted Neon boot loop (2026-08-20) | The AMOLED stayed black and the board never reached networking, although serial showed `panel up`, `display ready`, and successful region-dbuf allocation. Every boot then reported `A stack overflow in task main has been detected` immediately after the Neon glyph-sprite bake log. | `app_main()` synchronously creates the persisted scene under the display lock before it returns; the ESP-IDF default main-task stack was only 3,584 bytes. The panel intentionally remains at 0% until scene creation completes, so the crash made a healthy panel look dead. | Set `CONFIG_ESP_MAIN_TASK_STACK_SIZE=8192` in `sdkconfig.defaults`; log the main-task high-water mark after scene creation; keep bake storage in PSRAM and do not weaken the boot-dark sequence. | Persist Neon, cold reboot, and require the sprite bakes, positive main-stack headroom, brightness application, network/`HTTP API ready`, and no stack overflow/reset loop. Verify generated `sdkconfig` contains 8192 and measure internal-memory headroom because the extra stack is internal DRAM. |
| Doto Neon signed-readout spacing (2026-08-20, host-verified; v0.8.1 tagged hardware acceptance 2026-08-20) | The custom three-dot minus was positioned against a leading `1`, so its zero-clearance assertion did not prove spacing beside Doto's widest adjacent digit; the negative digit block also needed to sit farther right while the sign moved left. | Doto is tabular, so use its measured 600/13-per-mille advance/bearing for every digit. Shift signed digit cells 16 px right and increase the ink-edge sign gap to 20 px, moving the sign centre 4 px left overall while preserving ring clearance. Mirror the same arithmetic in the dashboard. | Native geometry test uses `-99.9` and derives a 20 px ink-edge gap; web parity derives the same gap from drawn dots/digit position. Tube, Segments, Marquee, and Marquee-spin 25 s Doto audits each passed 517 comparisons with 0 severe and 0 stale pixels. Clean tagged v0.8.1 hardware constant-slew sweeps: Tube median 60 FPS, Segments 61, Marquee spin-off 60; each reported demand coverage 100% and `teTimeouts=0`. Dyno reference soak min 56 / median 62 FPS. | Keep draw and invalidation on the shared `boost_neon_layout_readout()` result. Test the widest adjacent digit, not a convenient `1`, and regenerate embedded web assets after any mirror change. |
| Marquee outer-ring top bulb stayed lit for several chase cycles (2026-08-20, host-reproduced) | Both grouped invalidation paths mishandled a pair crossing the circular boundary. Spin wrapped only the residue before adding `k*6`; zone-flip invalidation did not wrap `base+1` at all. At outer-ring phase base 5, both miss bulb 0 at 12 o'clock (the zone path reads index 72, outside the populated 0..71 table), so its old accent survives until another dirty region reaches it. | Wrap every complete absolute bulb index by `NEON_BULB_N(z)` in both the spin-step three-bulb union and zone-flip pair paths. | A 180 s Doto marquee-spin audit reproduced the bug at `(233,5)`, bearing -90 degrees: 507 stale comparisons / 34,983 severe pixels, 69 px worst. The same audit after both fixes is the regression gate. | Any circular grouped invalidation must carry across group and ring boundaries; modulo the absolute index, never only a residue or an unbounded `base+1`. |
| Doto readout halo removed after three-layout visual review (2026-08-20) | Doto's modular dots read cleaner without the blurred spill, while SF Alien still benefits from its established neon halo. A global glow toggle would unnecessarily alter both faces and the zone words. | At glyph/sign coverage publication, use raw core coverage for Doto and the existing `max(core, glow*gain)` for SF Alien. Keep the established 14 px aligned crop for both fonts: a zero-margin Doto crop made the marquee pre-scale publish unaligned descriptors. Zone-word glow is unchanged. | Review all three Doto layouts, run their stale-pixel audits, then flash and inspect on glass. | Keep this keyed by font, not layout or a global compile flag; sign, decimal, full-size and pre-scaled marquee sprites must all follow the same selected-font coverage. |
| Current architecture | Refreshing the cockpit could replace a healthy WebSocket badge with HTTP, while in-page settings hid cockpit controls and range changes moved the zero notch. | Shared browser bootstrap treated all controls as co-located, refresh always labeled its HTTP samples as active transport, and dial geometry used one linear range. | Cockpit and `/settings.html` share guarded bootstrap; refresh preserves an open WebSocket label; the gear navigates to settings; a fixed 236.25° zero has independently scaled vacuum and boost sides. | Host mock: cockpit and settings boot with no visible error, settings saves −12 / 15 / 11, cockpit reports `Live · HTTP 4 Hz` without WebSocket; review the mapping so `psiToAngle(0) = 236.25°` for every valid range. |
| Current architecture | Raising max PSI to 15 produced the automatic 7.5 PSI midpoint beside an 8 PSI overboost marker. | The fixed five-label set always emitted `psiMax / 2` and `psiOverboost` without checking rendered separation. | `zeroAngle` is persisted/configurable from 180–315° (default 236.25°); min, zero, overboost, and max remain mandatory, while the boost-half label is hidden when its projected label center is too close to overboost. Legacy NVS range blobs are migrated to retain user settings. | Set max 15 / overboost 8: only the 8 overboost label remains on both hardware and browser. Change zero angle and reboot: API and notch retain the selected value. |
| Theme system (multi-style faces) | A "theme" was only a palette swap over one arc face. Wanted four visually distinct, selectable, persistent gauge designs. | Rendering was hard-coded to a single arc layout; the theme carried colours only. | `boost_theme_t` gained a `style` (`arc`/`vault`/`hud`/`bigdigit`), emitted in `/themes`. `boost_gauge.c` became a scene dispatcher: `build_scene`/`destroy_scene` per style, `boost_gauge_update` dispatching to `update_*`. Theme change **rebuilds** the scene rather than recolouring. `psi_to_sweep()` projects the arc zero-referenced scaling into each face own sweep so every style honours `zeroAngle`. Web mirrors all four in `web/app.js`; `sim/` renders them headless. | Keep the `arc` face geometry and wedge invalidation byte-for-byte: it is the path the 60 FPS guard was set against. After any style change re-run the cadence guard **per style** and compare `pixelsPerSecond`, not just `renderFps`. |
| Theme picker did not reach the panel | Selecting a theme in the dashboard only took effect after a reboot. | `PUT /themes/active` persisted the id but never called `boost_gauge_apply_theme()`; only the `/config` path did. | `theme_active_put` applies the theme under `boost_display_lock`. | Switch themes from the dashboard: the panel must change immediately and survive a power cycle. |
| Stale-pixel smearing on moving elements | Trails/artifacts behind the needle and HUD fill, clearing only seconds later. | Elements were **drawn from the live sample** but **invalidated on a threshold**, so skipped frames repainted at a new position without clearing the vacated region. The needle repainted only on angle change, so an overboost colour flip at a static angle left the old colour on screen. | Every moving element draws from a committed value advanced only when it invalidates (`s_vault_needle_deg`/`s_vault_needle_over`, `s_hud_fill_deg`/`s_hud_fill_psi`). Needle invalidation padding must cover the hub **plus its border**. | Sweep through zero and through overboost both directions: no trails, no leftover colour at the hub. |
| Full-face repaints are inherently a hitch | The `bigdigit` colour sweep visibly stutters at each step. | Recolouring the whole panel is ~217k px. Measured worst render cycle for one unbanded recolour: **45 ms**. Nothing tunable removes the work. | Quantize the sweep (`BIG_STEPS`), never recolour the ground per frame, and **spread** the repaint that remains: `BIG_BANDS` full-width bands take the new colour on successive ticks. Measured worst cycle: 1 band 45.1 ms (no wipe), 2 bands 33.3 ms (selected), 4 bands 25.8 ms (visible top-to-bottom sweep). Caching does not apply here — a flat fill is already the cheapest primitive, and 24 cached grounds would want 10 MB. | A/B any change to `BIG_BANDS` on `worstRenderUs`, not `renderFps`: banding conserves total work and so barely moves FPS. The QSPI clock is not the lever — 14.5 ms of that 45 ms is the link at 60 MHz, so 80 MHz buys 8% and 40 MHz costs 16%. |
| Static face art re-rasterised every frame | Rich faces (vignette, scanlines, dense ticks) were unaffordable; the needle felt clunky and Vault fell to 37 FPS (min 4). | Every dirty region re-ran the full vector program for the static art. The ESP32-S3 has no 2D accelerator, and the bottleneck is CPU rasterisation, not the QSPI link (measured: 6% bus utilisation at 60 MHz; GIF blits sustain 3.16 Mpx/s vs the gauge's 0.9). | Paint the static face **once** into a PSRAM `lv_canvas` at scene build and blit thereafter (`paint_vault_background`). Moving parts stay separate objects above it. Vault went to median 61 / min 54 **with** vignette and scanlines added. | Keep the completed Vault canvas across theme switches as specified by the newer cache-key ledger row; other face caches are freed in `destroy_scene()`. Never put moving elements in the cache. Raising the QSPI clock is not a fix — the bus is ~6% utilised. |
| `render_fps` misread as a smoothness metric | Static-content faces reported 28-40 FPS and looked like a regression. | It counts `LV_EVENT_RENDER_READY`, i.e. render cycles actually performed, and LVGL only renders when something is invalidated. Fewer content changes means fewer renders, i.e. *less* work. | Compare `pixelsPerSecond`: `vault` sustains ~0.9 Mpx/s at 60 FPS while `bigdigit` uses ~0.48 Mpx/s at ~30. | Do not optimise a face whose throughput is well under the demonstrated ceiling; confirm perceived stutter visually first. |
| No metric for perceived choppiness | `renderFps` and `pixelsPerSecond` both looked healthy on faces that visibly lurched. | Neither captures **latency**. A face can average well and still block the pipeline for 45 ms once a second. The first attempt measured the *gap* between `RENDER_READY` events, which is worthless: an idle screen shows huge gaps and no stall. | `worstRenderUs` times `LV_EVENT_RENDER_START` → `LV_EVENT_RENDER_READY`, the duration of the cycle itself, reset per one-second window and exposed on `/state`. | Measured worst cycle: `arc` 43 ms, `vault` 18 ms, `hud` 37 ms, `bigdigit` 26 ms. `arc` is now the worst offender and still has an uncached ground. |
| OTA could not be completed remotely | `POST /ota` wrote and validated the image, set the boot partition, and returned `restartRequired: true` - with no endpoint able to restart. The only way to finish an update was to power-cycle the panel by hand, which for a car install means pulling the dash. | The feature was built as upload-only; nothing ever exercised the whole path. | `POST /api/v1/restart` fires `esp_restart()` from a 400 ms one-shot timer so the HTTP response is delivered first. `uploadOta()` now calls it and treats a dropped connection as success, because a device that reboots on cue cannot answer. | Verify OTA by checking the boot log for `Loaded app from partition at offset 0x420000` (ota_1). A device that still boots 0x20000 is running the serial-flashed image and proves nothing. |
| NVS-backed settings saved but vanished on reboot | Theme colour overrides applied instantly, persisted, read back correctly - and were gone after a restart. | `boost_theme_init()` ran before `boost_model_init()`, which is where `nvs_flash_init()` lived. `nvs_open()` on an unmounted NVS just fails, so the boot-time read was skipped silently; later writes worked because NVS was up by then. Failure is invisible until a power cycle. | `boost_theme_init()` mounts NVS itself (idempotent, with the same erase-on-corrupt handling), so it no longer depends on call order. | Never let a module's persistence depend on another module having initialised NVS. Test persistence with an actual reboot - a set/get round trip in one boot cannot catch this. |
| Allocator tuning aimed at the wrong allocator | `heap_caps_malloc_extmem_enable(64 KB)` around GIF widget creation was expected to move the decoder's ~24 KB of LZW tables into internal RAM. Internal free moved by 112 B: nothing happened. | `CONFIG_LV_USE_CLIB_MALLOC=y` is set, but `lv_conf_internal.h` reads **`CONFIG_LV_USE_STDLIB_MALLOC`**, which is never defined - so `LV_USE_STDLIB_MALLOC` falls back to `LV_STDLIB_BUILTIN` and LVGL allocates from its own pool, never `malloc`. The extmem threshold only affects `malloc`. | Allocate the `GIFIMAGE` separately inside the widget rather than embedding it in `lv_gif_t`, so its placement is under our control. | A Kconfig symbol existing is not evidence it is the one being read. Confirm placement empirically (`esp_ptr_external_ram()` plus free-heap deltas) before crediting an allocator change. |
| Internal RAM taken for speed starved the radio | Moving the 24.5 KB GIF decoder state into internal RAM boot-looped the device: `Guru Meditation LoadProhibited` with a backtrace through `wifi_softap_start` / `ieee80211_hostap_attach`. | The GIF loads at ~3 s, before SoftAP attach. Taking 24.5 KB left ~49 KB internal, and the Wi-Fi driver faulted on a failed allocation rather than failing gracefully. Because the crash precedes the HTTP server, OTA cannot recover it - the fix must go over serial. | Reverted to the pooled allocation. The `GIFIMAGE` pointer indirection was kept, so a future attempt can place only the hottest few KB. | Internal DRAM is shared with Wi-Fi and display DMA. Measure free internal RAM at *peak* Wi-Fi usage, not at the moment of allocation, and keep a hard reserve. Anything that can brick the boot path needs a serial recovery plan before it is flashed. |
| Needle judder blamed on the wrong thing, twice | The needle looks uneven - "slower, then speeds up to catch up". First suspect was the 0.35 deg invalidation gate; second was LVGL's swdraw threads sitting at priority 3, below the sample task and round-robin with the telemetry task. | Both falsified. The gate is a deadband accumulator, so position lag is bounded by the threshold itself: max 0.35 deg = **1.03 px** at the tip - and the arc face has no angular gate at all yet shows the same symptom. Raising `CONFIG_LV_DRAW_THREAD_PRIO` 3 -> 4 and dropping `boost_ws` to 2 was flashed and A/B'd: frames-over-budget per second went 3 -> 4, i.e. no change. | Added `renderGapP50Us` / `renderGapMaxUs` / `framesOverBudget` (START-to-START) to `/api/v1/state`. They show median gap a clean 16.0 ms with **2-4 gaps per second over 20 ms**, present even with zero clients connected. The cause is renders occasionally exceeding the 16 ms refresh period, so a cycle is skipped and the gap doubles to 32 ms. | Judder is a *pacing* problem and needs a *pacing* metric; `renderFps` and `worstRenderUs` both looked fine throughout. Reduce peak per-render cost on the vault face before touching schedulers again. |
| Tearing on the needle, and why TE is not a quick fix | Occasional horizontal break across the needle. | The panel *is* driving its tearing-effect line - the vendored init sends `0x35 0x00` (`boost_display.c`) - but the ESP never listens: `tear_avoid_mode = NONE`, `te_sync = TE_SYNC_DISABLED()`. The needle's dirty band is 205 of 466 rows, so the scan crosses it in ~7.3 ms while a render takes ~12.7 ms wall clock; unsynchronised, a partial write lands mid-scan essentially every frame. | Not fixed. The BSP defines no TE GPIO and nothing in the tree names one - **whether the pad is even routed needs the Waveshare schematic**. And the adapter's stock TE path waits per *flush*, which at 20-line strips means 2-3 waits per needle update (20-30 Hz) and 400 ms for a full-screen repaint: strictly worse than tearing. | If TE is ever wired, gate once per render cycle via the adapter's `custom_draw_bitmap` hook (honoured even in `TEAR_AVOID_MODE_NONE`), not per flush. Note the 0.35 deg gate is a tearing *amplifier*: fewer, larger steps make each tear more visible. |
| A settle gate that never opened | Pixel shift was meant to wait for a steady reading so its full-screen repaint lands where nothing is moving. | `PXSHIFT_SETTLE_PSI` was 0.25 psi over 1.5 s, but the signal's own flutter is `0.18 sin(17.3t) + 0.08 sin(31.1t)` - up to 0.52 psi peak-to-peak. Longest window inside +/-0.25 psi is 0.69 s, so the gate passed **0.0000%** of the time and every shift fell through to the 6-minute deadline, mid-sweep: precisely the case it existed to avoid. | Raised to 0.60 psi, above the noise floor. | Any "wait until quiet" test must be checked against the noise amplitude of the signal it watches, or it silently degrades to its own timeout. A real MAP sensor will be noisier than the simulator. |
| TE **is** routed - GPIO13 | Tearing was written off as possibly unfixable because the BSP names no tearing-effect pin and nothing in the repo referenced one. | The BSP simply does not expose it. Decoding the netlist out of the board schematic: `PIU1017 NLGPIO12 NLLCD0CS` and `PIU1018 NLGPIO13 NLLCD0TE`. The GPIO12/LCD_CS pair matches `BSP_LCD_CS` exactly, which validates the decode - so **LCD_TE is on GPIO13**, carried on the J3 display FPC, and GPIO13 carries no other net. | Not yet implemented. | Do not conclude a signal is unrouted from the BSP alone; a vendor BSP exposes what its own demo used, not what the board has. |
| Dropped frames are per-face, and the arc face proves the pacing is achievable | Judder assumed to be a global property of the display stack. | Measured with the new gap metric, zero telemetry clients, 14 s per face: **dyno-cell 0 gaps/s over 20 ms**, vault-tec 3, night-city 10, big-digit 14. The arc face holds a 16.0 ms median with a 16.6 ms maximum - textbook pacing. Drops scale with per-render cost, not with anything global. | Reduce peak per-render cost on the offending faces. | `worstRenderUs` right after a theme switch reports the scene *build* (50 ms), not steady state - discard the first samples after a PUT. |
| Alpha-composited logo art seamed at overlaps | The Vault-Tec mark's ring, hub and bars were each stroked at LV_OPA_50; wherever two overlapped the alpha composited twice and left a visibly darker seam. | Per-shape transparency composites per shape, not per figure. | Pre-blend the colour once (`lerp_rgb(face, text, 0.5)`) and draw every element at LV_OPA_COVER. One flat tone regardless of overlap, and cheaper. | Any multi-part figure that wants uniform translucency must be pre-blended, drawn into its own layer, or built from non-overlapping pieces. |
| Linear vignette ramp left visible rings even when dithered | Faint rings survived the 8x8 Bayer dither, plus a dark-light-dark band near the rim. | A linear ramp has a slope corner where it starts and where it clamps. On a face whose green sits at level 4 of 63 those corners are among the few real transitions there are, so dithering could not hide them - the panel's own radial profile showed a step at exactly r=120, the ramp start. | Smoothstep (`t*t*(3-2t)`), which has zero slope at both ends so the ramp fades in and out. | On a near-black face, curve shape matters more than dither quality. Measure the radial profile off a panel snapshot rather than judging by eye. |
| TE sync engages but does not stop the needle tearing | With teSync on, `teWaits` runs at ~57/s and `teTimeouts` at 0 - the gate is genuinely waiting on the vblank edge every render cycle - yet the tearing is unchanged. | Not polarity and not a broken toggle. The pipeline renders partial: each 20-line strip is rasterised (~4 ms) then flushed, interleaved. Waiting for vblank only syncs the FIRST strip; the scan advances ~35.8 us/line while rasterisation of later strips takes milliseconds, so the scan outruns the writes and later strips still land mid-scan. TE-at-vblank fixes the phase of the start, not of every strip. | None that is cheap. A real fix needs the whole dirty region rendered to an off-screen buffer first, then DMA'd back-to-back inside one vblank - i.e. region double-buffering, a larger change. Left as a runtime toggle (off by default) since it is harmless and marginally changes pacing. | TE sync only eliminates tearing when the transfer, not the rasterisation, is the thing racing the scan. On a CPU-rasterised partial pipeline it cannot. Confirm with `teWaits`/`teTimeouts` before assuming the control is broken. |
| Toggle unchecks itself but the effect sticks | The arc/hud gradient checkbox cleared ~250 ms after being ticked, though the gauge kept the gradient. | `queueThemeConfig`'s response handler resynced only the two big-digit booleans from the payload, then re-rendered the editor, which read the still-false `state.arcGradient`. The device had saved it; the UI mirror had not. | Resync every toggle field the endpoint can return, not a hand-picked subset. | A debounced write that re-renders from local state must fold the whole response back into that state first, or the render races the save. |
| Documented a setting that was never in effect | The repo described an "active 60 MHz QSPI trial"; performance analysis was built on that number for months. | There was no override anywhere. The clock lives in `CO5300_PANEL_IO_QSPI_CONFIG` inside a managed component, `bsp_display_new()` takes its 40 MHz default with no hook, and edits under `managed_components/` are reverted by any dependency refresh. Every measurement predating this was at 40 MHz. | Vendor the bring-up: `panel_new()` in `boost_display.c` is `bsp_display_new()` plus the 14-entry init table, with `pclk_hz = BOOST_LCD_PCLK_HZ` (80 MHz). Boot logs `panel up at N MHz QSPI` so the active value is observable, not asserted. | Never configure hardware from `managed_components/`. If a doc claims a hardware setting, there must be a line of our code to point at and a boot log line to confirm it. |
| Vendoring bring-up silently broke brightness | `bsp_display_brightness_set(90) failed: ESP_ERR_INVALID_STATE` on every boot after `panel_new()` replaced `bsp_display_new()`. | The BSP setter writes through a **file-static** `panel_handle` assigned only inside `bsp_display_new()`. Taking over panel creation leaves that static NULL forever. | `boost_display_set_brightness()` issues the same single 0x51 command through our own `s_panel_io`. | When replacing a BSP entry point, grep the BSP for file-statics it assigned; anything else in that component reading them is now broken and will only show up in the boot log. |
| QSPI clock treated as a general performance lever | Expected a faster link to lift every face. | Only full-frame pushes are link-bound. Measured 40 -> 80 MHz: `bigdigit` full-screen recolour 45.1 -> 37.6 ms (-17%), but `arc` 43.2 -> 41.7 and `hud` 36.8 -> 37.3, i.e. nothing. Partial-update faces are CPU-rasterisation-bound with dirty regions far too small for the link to matter. | Keep 80 MHz for the one operation it helps; do not cite it as a fix for partial-update cadence. | Before reaching for the clock, check whether the operation in question actually pushes a full frame. |
| Smooth gradient banded into rings on the panel | The Vault vignette showed four hard rings even after the arc approximation was replaced by an exact per-pixel radial ramp. | Not the gradient maths — the **destination format**. The face is `#02100a`, whose green is level **4 of 63** in RGB565, so darkening toward black has only four values to land on. The web mirror is smooth only because canvas is 8-bit (green 16 -> 6). | Ordered dithering: an serpentine Floyd-Steinberg-style error diffusion added before truncation in `paint_vault_background`, trading spatial noise for tonal resolution. Baked into the cache, so it never shimmers. | Before treating a banding report as a maths bug, compute the source channel's 565 level. Any smooth ramp over a near-black colour needs dithering on this panel. |
| Vignette/scanlines diverged from the web mirror | The physical Vault face looked wrong next to `drawVaultGauge`, and earlier scanline attempts tore per-region. | The vignette was nine concentric arcs (visible banding, and it started at r=165 instead of the web's r=120); the scanlines were baked *under* the art and ran edge-to-edge over the square instead of being chord-clipped to the face. | Port the web's method, not just its numbers. The vignette is a **per-pixel pass over the canvas buffer** (`lv_canvas_get_draw_buf`, RGB565 via `lv_color16_t`) after the vectors are drawn — free once, and exact. The scanlines are **not** baked: `draw_vault_crt` is the topmost child so they cross the needle and digits, with phase from **absolute screen y** so regions cannot disagree, chord-clipped per row and re-clipped to the dirty area. Cost ~1 FPS. | Any overlay that must sit above moving art has to derive its pattern from absolute screen coordinates, never from the region being drawn. |
| Widget-sized invalidation on a small change | Night City sat at 32 FPS median with the permanent glitch. | The ghost pass invalidated a fixed 310x100 box on every value change, though usually only the tenths digit moved. | Track which slots changed and bound the dirty box to those, grown by `HUD_GLITCH_DX + 1`. Sign resolution moved above the invalidation so a sign flip can widen the box. With the cached face this took the style to 42 median / 31 min. | Share the offset constant between the draw and the invalidation; a hard-coded literal in one of them silently leaves ghost pixels behind. |
| Wi-Fi dropped after a network scan | Scanning from the dashboard knocked the gauge off the LAN for seconds. | `boost_network_scan()` unconditionally re-applied the STA config afterwards; `esp_wifi_set_config()` on a live association forces a disconnect, and the follow-up reconnect was skipped because `s_sta_got_ip` was still true (the disconnect event had not fired yet). | Only change mode / re-apply config when the radio was not already in a scan-capable mode. | Scan while joined to the LAN and confirm the association is never dropped. |
| Escaped UTF-8 mangled through tooling | Arrow/hazard glyphs rendered as one missing-glyph box per byte; a NUL ended up embedded in the source. | Escape sequences were interpreted a layer early, so the source held the literal a-circumflex bytes instead of the intended codepoint. LVGL and the font were both correct. | Draw such marks as **shapes**, not glyphs. When scripting edits use raw strings and assert every replacement. | Grep for non-ASCII bytes outside comments and for NUL bytes before building. |
| Empty sensor bus reports changing phantom addresses | With both sensors and the level shifter removed, an RX/TX bus carrying only 4.7 kOhm pull-ups returned different one-off addresses on every full sweep. | The manual control at unused `0x55` measured 0/64 ACKs with both idle-low counters zero, repeated driver probes at the same address returned 64/64 `ESP_ERR_NOT_FOUND`, and the onboard CST9217 control returned 8/8 ACKs. This strongly implicates the changing-address `i2c_master_probe()` sequence but does not rule out every GPIO/peripheral or data-pattern-dependent electrical mechanism without waveform capture or an alternate implementation. | Keep device transactions at 100 kHz, expose the three boot controls in `/api/v1/sensors/scan`, preserve bus/device handles during recovery with `i2c_master_bus_reset()`, serialize reset against HTTP scans, and require four consecutive probe ACKs before reporting an address. | On hardware, 20/20 empty-bus scans must return no devices while boot controls remain manual 0/64 with idle-low counters zero, fixed-driver 0/64 successes, and onboard 8/8. This validates the scanner only; reconnect one sensor at a time and require sustained valid reads to diagnose the original lockup. |
| Direct BMP control still has no reliable ACK | A GY-BME/P280 module wired directly at 3.3 V on GPIO17/18 remained absent even though the original ADS/MAP installation had once produced real pressure-responsive readings before failing. | Six live fixed-address tests gave `0x76` only 0-4 successes per 32 probes, statistically indistinguishable from the absent `0x48` control at 0-2/32; every four-ACK sweep stayed empty and `bmpPresent` stayed false. Voltage-high readings alone do not prove continuity because both the MCU side and module have pull-ups. | `/api/v1/sensors/scan` exposes 32-attempt `fixed48`/`fixed76` counters serialized against bus reset. Treat 32/32 as address presence only; identity and sustained reads remain separate gates. | Before another firmware theory, power off and continuity-test endpoint-to-endpoint VCC, GND, SCL, and SDA; require near-zero ohms on intended conductors and no SCL/SDA short to ground. |
| Sensor bus restored; the diagnostic scaffolding was retired | Both devices came back on the **original** GPIO18/17 pins at 100 kHz: `found:["0x48","0x76"]`, `fixed48`/`fixed76` 32/32, `fault:false`. | The bus was restored by replacing the ADS1115 assembly. GPIO17/18 were never damaged, the RX/TX remap (GPIO43/44) was never needed, and the 400 kHz to 100 kHz reduction was **not** the fix. 100 kHz is retained on its own merits: a MOSFET level shifter with 4.7 kOhm pull-ups does not comfortably support 400 kHz in a vehicle. | Deleted the diagnosis-only paths: the manual `0x55` GPIO bit-bang probe, the fixed `0x48`/`0x76` counters, the onboard `0x5A` control and its BSP dependency, and the `bootDiagnostic` JSON. `/sensors/scan` is back to `{busUp,recoveries,found}`. Kept the durable fixes: in-place `i2c_master_bus_reset()`, the bus-admin mutex, four-ACK filtering, and the recoveries counter. | Do not reintroduce per-request fixed probes: the removed version fired 64 fixed probes plus a 448-probe sweep while holding the bus-admin lock. Keep the bench history in `docs/troubleshooting/i2c-sensor-bus.md`, not the README. |
| A wrong transfer function read +9.6 PSI of boost on a bench | The gauge showed `psi 9.63` sitting at atmosphere with both sensors healthy: `mapVolts 1.5735` converted to `mapAbsKpa 165.00` against `ambientKpa 98.58`. | The placeholder GM 3-bar approximation `(V - 0.6) / 0.0059` was never validated against the datasheet. It is not close: it overstates a real atmospheric reading by ~69 kPa. The sensors being *present and reading correctly* is what made it dangerous — every diagnostic looked healthy. | Two-point GM 12223861 fit at the curve's defined 5.00 V supply (0.619 V → 40 kPa, 4.818 V → 304 kPa), with ratiometric normalization for the actual supply, plus a manual one-point atmospheric offset against the BMP280. `boost_sensors_nominal_kpa()` is the only site the arithmetic lives. | `tools/test_map_conversion.py` asserts both datasheet endpoints, ratiometric normalization, and that recalibration replaces rather than accumulates. A sensor path that reads plausibly is not a sensor path that reads *correctly* — check a known pressure, and atmosphere is the one always available. |
| Presence flags outlived the sensors they described | `adsPresent` and `bmpPresent` both reported `true` throughout a total bus outage. | They record what answered once during `boost_sensors_init()`. Nothing downgraded them when every subsequent read failed, so any consumer gating on them was reading a boot-time fact as a live one. | `boost_sample_t` carries explicit freshness: `ads_age_ms`, `bmp_age_ms`, `bmp_updates`, and `ambient_is_fallback`. Timestamps are stamped **only on a successful read**, so age grows monotonically while a sensor is silent. Calibration and the Night City ATM readout gate on freshness, never on the presence flags. | Never let a boot-time probe result stand in for liveness. `UINT32_MAX` means never-read and must render as unavailable, not as a number. |
| The cadence guard cannot pass on real sensor data | `tools/check_display_cadence.py` demands a median of at least 60 FPS; a healthy board on the real sensor reports `renderFps 4` with `renderGapP50Us 495900`. | Correct behaviour, not a regression. LVGL renders only what is invalidated, and a real MAP sensor sitting at constant atmosphere invalidates nothing. The guard had only ever been run in demo mode, whose synthetic sweep changes the value every tick. | Run the cadence guard **in demo mode**, then switch back to the real sensor. The guard measures the display pipeline, which is what it was written to protect; the sample source is irrelevant to it. | Any acceptance criterion phrased in terms of `renderFps` must state the sample source. Written against real sensors it sends the next agent hunting a display regression that does not exist. |
| Every dashboard error flashed for a quarter of a second | Wi-Fi connect/scan failures and gauge-range validation messages appeared in the shared `#errorBox` and were gone before they could be read. The MAP calibration panel had already worked around it with a panel-local `#calStatus` line. | `pollState()` called `showError("")` on **every successful** `/state` sample. On HTTP fallback that is `POLL_FRAME_MS` = 250 ms, so the poll loop retracted errors it never raised. Measured on the host mock against the pre-fix `HEAD`: an identical validation error survived **223 ms**. | Every write to the box carries its source. `showError(msg, source)` / `clearError(source)` take `ERR_LIVE` (unattended telemetry: `pollState`, WebSocket frames) or `ERR_USER` (a gesture's outcome), and a producer clears only what it raised. `ERR_USER` outranks `ERR_LIVE` in both directions, so a poll can neither overwrite nor erase a message being read; `showOk()` or a click on the box dismisses it. Boot's unattended `refreshAll(ERR_LIVE)` stays retractable so a device that is dead at boot does not leave a stale banner once it returns. `updateConnection` and `POLL_FRAME_MS` are untouched. | One convention only: do not add panel-local status elements to dodge the shared box, and do not make all errors sticky. Host mock, both pages: a user error must survive tens of seconds of 4 Hz polling (measured **14.9 s** and **24.4 s**, **0** hidden samples across 106 successful polls), a `pollState`-raised error must clear on recovery (measured appear 47.3 s, clear 50.3 s, in lockstep with the badge), and the badge must read `Live · HTTP 4 Hz` throughout with **0** `Disconnected` samples across 267 samples and 8 WebSocket retry attempts. `tools/mock_server.py` carries `scanFail`/`stateFail` fault injection for exactly this. |
| Vault two-segment invalidation looked cleaner in the host audit but felt worse on the panel | The consolidated 146x34 Vault readout was kept and the needle segmentation was tested independently at 2 and 3 segments. Host RGB565 audit favored 2 segments for isolated seams (12,858 px/cycle, 0 severe / 1 total mismatch) over 3 (11,460 px/cycle, 3 severe / 8 total), but the dirty regions were larger. | A matched hardware fast-sweep run favored 3 segments: 60/60 min/median FPS, 17.162 ms median / 20.194 ms max render, 1 over-budget frame, versus 2 segments at 58/60 FPS, 18.222/33.558 ms and 9 over-budget. A later 3-segment run was noisy at 55/59 FPS, 19.564/33.623 ms and 28 over-budget, so the spread is retained rather than hidden or called a regression. | Production keeps `VAULT_NEEDLE_SEGS=3`, the hardware-proven two-triangle raster, and the bounded consolidated six-slot object. Host mismatch counts are correctness evidence, not cadence evidence; rerun both simulator stale-pixel audit and interleaved hardware tails before changing either factor. |
| Vault counterweight-tail trial | The selected three-segment, two-triangle, bounded-readout renderer still draws a 26 px wedge behind the pivot. `VAULT_NEEDLE_TAIL` now defaults to 0 for a reversible visual/performance trial; `-DVAULT_NEEDLE_TAIL=26` restores the measured baseline. | The parameter is shared by wedge geometry, large-jump fan endpoints, and segmented `r_lo`, so draw and partial-refresh invalidation cannot drift. LEN=168, HUB_R=15, all AA/hub padding, CRT, cache, peak marker, and 146x34 readout remain unchanged; the web mirror also starts at the pivot. | Treat tail=0 as a candidate, not a proven optimization. Require separate baseline/candidate RGB565 audits and interleaved hardware fast-sweep rounds, plus no visible pivot gap, residual tail, hub corruption, or trails before keeping it. |
| Docs said 20 Hz, the code had moved to 62.5 Hz | The connection badge read `Live . WebSocket 60 Hz` while the cadence contract and six other places said 20 Hz. Reading the docs first, the badge looked like it was lying about the transport rate. | The badge was right and the documentation was stale. Telemetry stopped being a free-running timer when the push loop became notification-driven: `STATE_WS_PUSH_DECIMATION 1` emits one frame per 16 ms sample, i.e. 62.5 Hz. `STATE_WS_FRAME_MS 50` survives only as the idle *fallback* timeout for a stalled producer, and reads exactly like a 20 Hz period if skimmed. Six doc sites were never updated with the code. | Corrected every rate reference in `AGENTS.md`, `README.md`, `boost_web.c` and `web/app.js` to 62.5 Hz, and named `STATE_WS_FRAME_MS` as a fallback rather than a period wherever it is cited. | The code is the authority on what the hardware does; a documented rate is a claim to verify, not evidence. Before 'fixing' any value to match a doc, read the producer - and treat a timeout passed to `ulTaskNotifyTake` as a ceiling, never a period. Same failure class as the phantom 60 MHz QSPI trial row above. |
| 82 KB of internal DRAM went to an LVGL IRAM option nobody had priced | A BLE spike ran out of internal RAM, and `main` itself was measured at only **13,611 bytes** free internal at peak with a 7,680 B largest block - far tighter than anyone had assumed. | `CONFIG_LV_ATTRIBUTE_FAST_MEM_USE_IRAM=y` costs **82,812 bytes of DIRAM**. That is 2.3x NimBLE's entire runtime cost (36,320 B) and 6x its static footprint, spent on an LVGL speed option whose benefit had never been measured against its price. It also explains the earlier GIF-decoder boot loop: the headroom to absorb 24.5 KB simply was not there. | Not yet changed on `main`. Measured with the option off: internal free goes 13,611 -> 114,023 bytes, and the cadence guard was unchanged (min 57 / median 60 against a min 58 / median 60 baseline) - but only the `arc` face was tested. | Before turning it off, run the cadence guard **per face** in demo mode and compare `worstRenderUs` and `pixelsPerSecond`, not just `renderFps`. Before adding anything to internal DRAM, measure free internal at *peak* - boot-time figures hide the problem entirely. |
| The leaked WebSocket slot, fixed | Row 149's leak: a disconnect could permanently remove a slot from the 3-client pool, so throughput fell 187.5 -> 125 -> 62.5 -> 0 f/s and later clients landed on 4 Hz HTTP fallback until reboot. | `state_ws_get()` released a slot by setting `fd = -1` only. `state_ws_send_done()` clears `inflight` under `client->fd == ctx->fd`, which can never match again once `fd` is `-1`, and allocation needs `fd < 0 && !inflight`. The `payload == ctx` guard could not be dropped either - it is what rejects a stale completion. | One `state_ws_release_locked()` clears `fd`/`payload`/`inflight` together and bumps a per-slot `gen`; `gen` is carried in the send ctx and checked **before** `fd` in the completion, and in every re-check in `state_ws_push`. The close path frees nothing: once `httpd_ws_send_data_async()` returns ESP_OK, `httpd_ws_send_cb` always runs the completion exactly once, so the completion keeps sole ownership of `ctx`/`ctx->payload` and there is no double free. Bumping `gen` is also what makes the slot reusable *immediately*, before an in-flight send completes. | The leak is **probabilistic**, not per-disconnect: it needs the CLOSE to be handled between the telemetry task marking a frame in flight and the completion running. 90 graceful reconnects and 1,200 rapid ones on the broken build leaked nothing; it only reproduces under httpd load. Measured on the broken build with 2 concurrent `/state` pollers: leaked at **96, 104 and 394** churn disconnects, pool showing `fd:-1, inflight:1`. Fixed build, identical load: **0 leaks in 1,320 + 1,200 disconnects**, and 5 consecutive 3-client disconnect/reconnect cycles at **187.7-188.0 f/s** with generations incrementing once per cycle per slot. Test against the pool's own state, not the aggregate rate - see the confound below. |
| The largest single consumer of internal DRAM was a log buffer | Row 147 measured only 13,611 bytes free internal at peak with a 7,680 B largest block. The biggest single item in that pressure was not LVGL, Wi-Fi or NimBLE. | `s_logs[BOOST_LOG_CAPACITY]` was static `.bss`: `.bss.s_logs 0xa8c0` = **43,200 bytes** of internal DRAM, larger than NimBLE's entire runtime cost and larger than the free internal RAM the firmware had. It is written at 12.5 Hz and read on demand for CSV export - no DMA, no ISR, no latency requirement. | `heap_caps_calloc(BOOST_LOG_CAPACITY, ..., MALLOC_CAP_SPIRAM)` once in `boost_model_init()`. NULL disables logging with a warning instead of failing boot; `boost_model_publish_sample()` and `boost_model_copy_logs()` are guarded, and all access stays under `s_lock`. Ring semantics, capacity, head/count and the read path are unchanged. | Measured on hardware: `.bss.s_logs` **43,200 -> 4 bytes**; internal free at peak **13,611 -> 56,727**, largest block **7,680 -> 43,008**, minimum-ever-free **9,535 -> 52,659**. CSV export **after the ring wrapped**: 1,800 rows spanning 143.9 s, strictly increasing `uptime_ms` at an 80 ms median (12.5 Hz), `badTimestampCount 0`. Cadence guard unchanged at min 57 / median 60 (demo mode, `dyno-cell`). Verify after a wrap, not before - a ring that works only until it wraps is the classic failure here. |
| The user's LAN dashboards are part of the pool under test | Every WebSocket throughput series decayed 187 -> 125 -> 62 whether the firmware was fixed or broken. | Two dashboards were open on the LAN. They hold slots indefinitely and re-race within ~1 s of a reboot, so any run that leaves a slot free for more than a few milliseconds loses it - which reads exactly like a leak in the aggregate rate. A separate artifact inflated rates the other way: httpd runs `max_open_sockets=7` with `lru_purge_enable`, so an aggressive reconnect loop evicts the very sockets being measured, and a socket left undrained buffers frames that then land inside the measurement window (a 2-client stage read 94 f/s per client instead of 62.5). | Measure the firmware's own slot state, and distinguish `fd == -1 && inflight == 1` (leak) from `fd >= 0` held by a foreign client (confound). Hold every slot continuously and roll one socket at a time; race all three at once after a restart; flush buffered frames before timing. | Never infer pool health from aggregate frames/s alone. Per-client is **62.5 Hz**; the pool total is **187.5 f/s** and each lost slot costs exactly 62.5 (measured 187.9 / 125.3 / 62.6 for 3 / 2 / 1 clients). |
| The 82 KB IRAM option buys nothing measurable | `CONFIG_LV_ATTRIBUTE_FAST_MEM_USE_IRAM=y` held **82,812 bytes** of DIRAM to keep LVGL's rasteriser in IRAM. Nobody had ever measured what that bought. | Set in the very first commit with no rationale; every later analysis priced the *cost* and assumed the benefit. | Measured on hardware, all four faces, demo mode, 3 verified WebSocket clients, three 30 s runs per face per build (six for `night-city`), each from a **fresh boot**: nothing moves outside run-to-run spread. `renderFps`, `worstRenderUs` and `pixelsPerSecond` flat on every face, including the `big-digit` full-screen recolour (56.0 ms vs 56.9 ms against a 2.1 ms spread) where it should have helped most. Only signal: `night-city` `framesOverBudget` 15 -> 16/s. Turned off in `sdkconfig.defaults`. | Two corrections to the record. (1) The BLE spike's "114,023 B with the option off" **also had both Wi-Fi IRAM options off**; this option alone gives a figure re-measured after rebase, below. (2) Its "WS frames/s 133.1 vs 200.1" is **not** memory pressure - both builds sit at the 187.4 f/s contract ceiling (62.5 Hz x 3). 133 was two live clients, not three, caused by the slot leak fixed two rows above. Withdraw the telemetry-throughput argument. |
| A leaked WebSocket slot made every back-to-back measurement non-comparable (found independently, already fixed above by the time this branch reached `main`) | First 3-client connection after boot works; every later attempt has the third client accept the HTTP 101 then close, with `W httpd_uri: httpd_uri: uri handler execution failed` on serial. Aggregate telemetry sticks at ~125 f/s instead of ~187.5. | `state_ws_get()` handles CLOSE/recv-error by setting `fd = -1` without clearing `inflight`; `state_ws_send_done()` only clears `inflight` when `client->fd == ctx->fd`, which can never match again. Slot allocation needs `fd < 0 && !inflight`, so the slot is dead until reboot. | Found and characterised during the IRAM A/B on this branch's original base (`c18339c`), before the fix above landed on `main`; every run in that A/B rebooted between measurements to sidestep it rather than fix it, so the A/B numbers are unaffected. | **Reboot between WebSocket measurements and verify how many clients are actually receiving**, or you are comparing different client counts. The pool is also shared with any dashboard open on the LAN, which reconnects within ~1 s of a reboot and races for the last slot - so verify, do not assume. Reading COM3 resets the board unless DTR/RTS are driven low *before* opening the port. |
| Kconfig symbols that do not exist are accepted in silence | `CONFIG_BT_LE_*` entries were added to `sdkconfig.defaults` during the BLE spike and had no effect whatsoever. | Those symbols do not exist on ESP32-S3. The build system accepts unknown symbols in a defaults file without warning, so the config read exactly as intended and did nothing. Separately, `CONFIG_BT_CTRL_BLE_MASTER` is not the central-role switch its name suggests - its help text is "Enable BLE connection feature", and with it off you get an unconnectable peripheral advertising `CONNECT:0`. | Verify every new Kconfig symbol appears in the generated `sdkconfig` after a build, not just in `sdkconfig.defaults`. | Same failure class as the phantom 60 MHz QSPI trial: a config line is not evidence of a config taking effect. Grep the generated `sdkconfig`, and confirm the behaviour on hardware. |
| The LVGL IRAM option landed on `main`, with a real (small) cost found on rebase | Merging `spike/lvgl-iram-benefit` needed three gaps closed against today's `main`: the RAM headline predated the PSRAM log-ring move, `big-digit`'s clean-network re-run was n=2 and LAN-contaminated, and GIF playback had never been tested with the option off. | The branch's own `96,611 B` free-at-peak figure was measured before the log ring left internal `.bss`, so it no longer described `main`. The `big-digit` gap and the GIF gap were both explicitly named as open risk in the branch's own research doc rather than glossed over. | Rebased onto `09e0369` (clean, both sides' ledger rows kept). Re-measured RAM the same way as the original A/B: minimum-ever-free **52,659 -> 135,607 B** (delta 82,948 B, matching the option's previously-isolated 82,812 B cost). Re-ran `big-digit` clean, n=6/build, interleaved across two rounds to rule out time drift: **53.7 ms vs 57.4 ms median `worstRenderUs`, ranges non-overlapping (52.6-55.4 vs 56.1-59.7)** - a real ~3.7 ms/7% cost, reported honestly, but not gating because it doesn't touch the `dyno-cell`/arc cadence guard and `big-digit` was already 3x over its render budget on both builds. Uploaded a synthetic 128,150 B animated GIF and verified upload/commit/playback/reboot-survival/delete on both builds: clean, no `ESP_ERR_NO_MEM` or `send color data failed`, and IRAM=n showed *more* internal headroom at GIF alloc time (194,055 B vs 111,111 B at the same boot stage), not less - no regression. | See `docs/research/2026-07-26-lvgl-iram-benefit.md` update section for full numbers. A "no measurable benefit" verdict from one A/B round is not the same as "no cost anywhere" - the clean re-run found a real effect the original n=3/contaminated-LAN run could not resolve. Judge a finding against the project's actual gated invariants (here, the `dyno-cell` cadence guard), not against every metric that moved. |
| Region double-buffering spike: feasible, built, real but modest cost | The row above ("TE sync engages but does not stop the needle tearing") left the fix as "region double-buffering, a larger change" with no numbers behind it. Needed a go/no-go before building: rasterise the whole dirty region off-screen, then DMA it back-to-back inside one vblank, so transfer - not rasterisation - races the scan. | GDMA still cannot stream from PSRAM (row 1), so a memcpy into internal DMA-capable memory per strip is mandatory. Measured on hardware (`spike/region-double-buffer`, before writing any feature code): per-strip DMA transfer at 80 MHz QSPI averaged **999.0 us** (200 back-to-back transfers, 18,640 B, min 997/max 999 us) against a ~0.47 ms theoretical figure; PSRAM->internal memcpy for the same block averaged **50.9 us** (~349 MB/s). For the needle's 205-row (~191 KB) band, rounded to 11 strips: 11 x (999.0 + 50.9) = **11,548.9 us** against a measured `tePeriodUs` of **16,753 us** - **31% margin**. Rasterisation alone (measured by making the flush hook skip the real write and reading `worstRenderUs` with teSync off, 30 s window) had a **13.6 ms median**, also under the period. Verdict: GO. | Built behind a new runtime toggle `regionDBuf` (persisted, default **off**, same shape as `teSync`), wired through the adapter's `custom_draw_bitmap` hook (`boost_display.c`): each strip is copied into a PSRAM staging canvas and the real transfer deferred to `LV_EVENT_RENDER_READY`, which pushes the accumulated region back-to-back after one TE wait. First version tracked a single min/max y union and, on hardware, that dragged every untouched row between disjoint dirty areas along with it (the vault needle and a digit-slot label can invalidate in the same tick at unrelated y): `pixelsPerSecond` inflated ~7.5x (437,764 -> 3,269,456 median) and the cadence guard fell to min 30/median 53-54 on `vault-tec`. Fixed by tracking up to 8 disjoint (x,y) spans per cycle instead of one union, narrowing both the row range and the column width per span. After the fix: `dyno-cell` cadence guard **unchanged**, min 57/median 60 across 3 fresh boots with the feature ON (matches the min 57/median 60 reference exactly). `vault-tec` (the target face) costs a real but modest amount: min 49/median 57 -> min 42-43/median 56 across 3 fresh boots; `worstRenderUs` median 23,056 -> ~20-21k us (no worse, sometimes better); `framesOverBudget` median 5 -> 4-5 (flat); `teWaits` continues to track `renderFps` 1:1 with `teTimeouts` 0 throughout. No `ESP_ERR_NO_MEM` or `send color data failed` on any boot, toggle, or theme switch across the whole session. | Two caveats, found during measurement/verification, not assumed away: (1) the measured write rate (999.0 us / 20 lines = 49.95 us/row) is **slower** than the panel's own measured scan rate (16,753 us / 466 rows = 35.95 us/row), so a single wait-then-blast burst only has unconditional margin over the scan when the region's top row is roughly row 86 of 466 or lower - a region starting nearer the top does not have a proven guarantee from this mechanism alone (the CO5300's `set_tear_scanline`, already stubbed as `BOOST_LCD_TE_SCANLINE`, is the next lever if that turns out to matter in practice). (2) Panel snapshots come from the framebuffer, not the glass, and cannot contain a tear by construction; nothing in this session photographed the physical panel, so "the race that caused tearing is removed by construction" is the honest claim from the measured numbers, not "tearing is visually confirmed fixed." Any reviewer relying on this feature for a real tearing complaint should watch the glass, not `/api/v1/state`. **RETRACTED, see the row immediately below: the 999.0 us / "write is slower than scan" figures in this row do not reproduce and are superseded by 575.9 us / write-is-faster-than-scan.** |
| A measurement nobody can re-run is not evidence | The README's QSPI figure was corrected **three times** and was wrong every time. Revisions 1-2 quoted arithmetic as measurement (the phantom 60 MHz clock, then 80 MHz). Revision 3 over-corrected in the opposite direction: it reported a genuinely-taken **999.0 µs per 18,640 B strip / 18.7 MB/s / 23.3 ms per frame** and concluded "the hardware does not deliver the arithmetic". That figure does not reproduce - this is the same 999.0 us figure the region-dbuf feasibility row above relied on. | The 999 µs measurement was never committed as inspectable code — only described in a commit message — so its methodology could not be replicated and the cause of the discrepancy is still unknown. A model was then built on top of it (fixed overhead ≈533 µs/transfer) which fit three independent numbers to within 0.3 ms and was **entirely spurious**, because its inputs were wrong. A good fit is not evidence when the measurement feeding it is unverified. | Re-measured with a committed harness: size sweep 932 B → 37,280 B × 3 clocks × 40 reps, completion-to-completion deltas. Link rate is **39.4 MB/s at 80 MHz (98.5% of theory)**; fixed overhead is **106 µs/transfer, clock-independent**; a full frame is **13.6 ms (≈74 FPS)**. Clock confirmed at the requested rate by `spi_device_get_actual_freq()` *and* by throughput tracking theory across 80/40/20 MHz. Reproducible at quiet boot and under full Wi-Fi+LVGL+HTTP load (575.9 vs 578.1 µs). | **Commit the harness before quoting its numbers.** The correct lesson from the earlier rows is not "measure instead of calculating" — a measurement that cannot be re-run is worse than arithmetic, because it carries unearned authority. Also: `esp_lcd` `draw_bitmap()` is *functionally blocking* here — `tx_param()` drains all in-flight transactions before its own transmit, and CASET fires every strip, so `trans_queue_depth=4` never exceeds depth 1. Do not assume transfers pipeline. |
| The panel is clocked 60% over its documented maximum | `BOOST_LCD_PCLK_HZ` is 80 MHz (`main/boost_display.c:45`). The CO5300 datasheet §6.4 p.107 specifies write-cycle `TSCYC` MIN = 20 ns — a documented ceiling of **50 MHz**. The vendor driver's own default macro is 40 MHz. | This repo overrode the vendor default without reference to the AC timing table. It has been reliable across extensive bench testing, and throughput tracks theory at 80 MHz, so the silicon evidently tolerates it. | No change made — the risk is latent, not observed, and lowering the clock would cost real full-frame time. Recorded so the decision is explicit rather than accidental. | **Do not raise the clock above 80 MHz; there is no documented headroom and none of the measured evidence supports the bus being a constraint anyway.** Note the deployment is an automotive dashboard: out-of-spec timing margins shrink at temperature extremes, and bench stability at ~22 °C does not establish stability at −20 °C or heat-soaked. Only SPI-transaction success and throughput were verified — no optical/pixel-level check has ever been done at 80 MHz vs a spec-legal clock. |
| Region-dbuf's 32 ms worst case was a missed-vblank tax, and eliminating LVGL's own strip copy is architecturally blocked | Branch `fix/region-dbuf-worst-case`, off `spike/region-double-buffer`. Two hypotheses to test: (1) can LVGL rasterise straight into the PSRAM canvas, removing the LVGL-strip→canvas memcpy ("copy 1")? (2) is the ~32 ms `worstRenderUs` tail (≈2x the 16.7 ms TE period) a missed-vblank artefact of `region_dbuf_writeback()`'s single unconditional wait? | (1) `display_manager_validate_tearing_mode()` (`managed_components/espressif__esp_lvgl_adapter/src/display/display_manager.c:1814-1864`) only accepts `tear_avoid_mode` NONE/TE_SYNC for `ESP_LV_ADAPTER_PANEL_IF_OTHER` (this QSPI panel); `DOUBLE_DIRECT`, the only path to `LV_DISPLAY_RENDER_MODE_DIRECT` (`display_manager_pick_render_mode()`, same file:1869-1881), is rejected outright — `esp_lv_adapter_register_display()` returns `NULL` (`display_manager.c:219-221`) and `boost_display_start()` fails. A hard block confirmed by reading the vendored source; no hardware needed to know it fails, and none was spent finding out. (2) `region_dbuf_writeback()` waited via `te_wait_for_vblank()`, whose only "go now" test was a fixed 2 ms freshness window designed for the OLD per-flush path (write starts at row 0, right after `RENDER_START`). Region-dbuf's burst starts wherever the dirty region's top row is, and only after ~13.6 ms of rasterisation — so the 2 ms window is stale almost every cycle, forcing a wait for the *next* edge, up to a full ~16.75 ms period on top of the raster time. | (1) Not built — genuine blocker, falls back to optimising copy 1 per the task's own instruction rather than a behind-the-adapter's-back hack (rejected for the same reason the phantom-60-MHz and `bsp_display_brightness_set` rows above were burned: editing a vendored component's behaviour without its own bookkeeping knowing about it). `te_draw_bitmap_cb` now collapses the per-row memcpy loop into one `memcpy` when the strip is full panel width (source and destination both contiguous in that case) — real but modest, not measured in isolation on hardware (the adapter block makes the original idea moot regardless). (2) `te_wait_for_region(top_row, bottom_row)` replaces the single fixed-window check with two provably-safe conditions derived from the corrected write-vs-scan numbers (write ~31.3 us/row incl. memcpy vs scan 35.95 us/row, i.e. **faster**, not slower as the retracted 999 us figure implied): skip the wait if the estimated scan position is **before** the burst's top row (write starts ahead and a faster writer never falls behind) **or already past its bottom row** (scan won't re-enter the dirty rows until its next pass, so the burst's new data lands cleanly on that next pass). The genuinely unsafe middle case — scan currently inside the dirty range — still falls back to waiting for the next edge, i.e. never worse than before. Scan position is estimated from elapsed time since the last TE edge and the panel's own measured period (`s_te_row_time_ns`), with a conservative 20-row margin. New `teSkips` counter (`/api/v1/state`) makes the skip rate directly observable rather than inferred. | **Measured on hardware** (`tools/bench_region_dbuf.py`, committed before quoting these numbers, 3 interleaved OFF/ON rounds, reboot between every run, `vault-tec`, demo mode, pixelShift controlled off to remove an unrelated confound, 14 s settle + 20 s sample per run): `teSkips`/`teWaits` **537-566 / 1016-1054 (≈52-54%)** of cycles now provably skip the wait entirely (0 by construction when `regionDBuf` is off). `worstRenderUs` median **20.4-28.3 ms ON vs 23.2-23.9 ms OFF** (mixed — lower in 2 of 3 rounds, higher in one), max **33.0-35.2 ms ON vs 30.3-33.8 ms OFF** — the worst-case gap over OFF narrowed (a first cut with only the "early" skip condition measured max 33.0-35.4 ms at a lower 41-42% skip rate) but did **not** close: cycles whose dirty region sits near the top of the panel can still land in the unsafe middle for the whole raster+wait duration, and the true worst case is not eliminated, only reduced in frequency. `teTimeouts` stayed **0** throughout every run in this session (TE hardware itself never faulted). `dyno-cell`/arc guard, 3 fresh boots each: OFF **min 57/median 60** (matches the historical reference exactly); ON **min 56 in 3 of 4 fresh-boot trials, 57 once, median 60 in all** — a small, reproducible-but-not-absolute 1 FPS dip specifically with `regionDBuf` ON that was not present in the pre-fix `spike/region-double-buffer` baseline (min 57/median 60). Root cause not isolated (would need bisecting Fix 1's copy-1 change from Fix 2's wait logic and was not done this session); flagged rather than smoothed over. No `ESP_ERR_NO_MEM` or `send color data failed` across ~15 reboots this session. |
| Fast-motion cadence isolated: real but not fixed this session, and the `dyno-cell` min-56 dip does not reproduce | Two asks, branch `spike/fast-motion-cadence` off `fix/region-dbuf-worst-case`. (1) The user visually confirmed `regionDBuf` ON removes tearing (non-negotiable, not to be traded away) but then noticed the needle *looks* low-frame-rate during fast motion — the aggregate `dyno-cell`/demo cadence guard (which mixes the demo sweep's fast and slow segments) cannot see this. (2) The row below left the `dyno-cell` min-56-in-3-of-4 dip flagged, not root-caused. | (1) Two independent isolation methods, both committed in `tools/bench_fast_motion.py` before quoting numbers: a controlled constant-slew triangle sweep (`demoFastSweep`, new transient/unpersisted toggle in `boost_sim.c`, off by default, no effect unless `demoMode` is also on) sustained at **9.789 psi/s**, the organic demo's own measured peak *trend* `|dpsi/dt|` (noise terms excluded) — not an invented faster case; and an empirical cross-check that polls the unmodified organic waveform and buckets the once-a-second `display.*` telemetry by the `|dpsi/dt|` actually observed in that same wall-clock second (smoothed over 0.35 s to reject the sim's own ~2.75/4.95 Hz flutter terms). (2) Reproduction attempt: 8 fresh-boot `dyno-cell`/demo trials on the current build (a7b01c6 + this session's unrelated `boost_sim.c` changes only — no display-path edits), 4 with `pixelShift` off and 4 with it on (matching the board's persisted default), each the standard 30 s `check_display_cadence.py` soak. | (1) **Controlled sweep**, `regionDBuf` ON vs OFF (OFF is reference-only — it tears, per the user's own confirmed observation, and is never left on): `renderFps` median 59 (min 52) vs 60 (min 58); `renderGapP50Us` median 16,900 vs 16,000 us; `worstRenderUs` median **31,684 vs 21,322 us** — regionDBuf's own mechanism costs roughly a doubled TE period on top of the OFF baseline specifically under sustained fast motion; `teSkips`/`teWaits` 395/1,105 (36%) vs 0/1,130 skip-not-possible baseline. **Organic cross-check** (pixelShift forced off — a 90 s-scale run reliably straddles the 90 s `pixelShiftSec` full-repaint otherwise, the exact confound this ledger already warns about): fastest quartile of seconds (mean 8.05 psi/s) shows `renderFps` median **41.5 (min 35)**, `framesOverBudget` median **21.5/s**, vs the slowest quartile (mean 0.75 psi/s) at median 55.0 (min 33), 6.5/s — materially worse than the controlled sweep at a similar instantaneous rate, most likely because the organic waveform's high-frequency flutter (`0.18·sin(17.3t)+0.08·sin(31.1t)`, omitted from the clean sweep on purpose) adds direction-reversal invalidation events on top of the trend motion that the clean triangle never produces. Both methods agree in direction (fast much worse than slow) but not in magnitude; reported as found, not smoothed over. Root cause, read from the code, not just inferred from the numbers: `te_wait_for_region()`'s early/late skip test uses the **union** of `top_row`/`bottom_row` across every span in the cycle (`region_dbuf_writeback()`'s loop just before calling it), not each span's own range. The vault needle and the six digit-slot labels sit far apart on screen and both invalidate on almost every tick once psi is moving at all (the needle's own 0.35° gate is crossed within one 16 ms tick at any of the organic waveform's observed speeds), so during fast motion the combined row range is wide on nearly every cycle — which is exactly when the early/late proof is least likely to hold, forcing a real wait. A wait landing after the ~13.6 ms raster floor has already elapsed pushes the cycle to roughly a second TE period (~33.5 ms), which reads as a stutter rather than a rate drop, matching the user's report. **Not fixed**: the fix (score the proof against actual per-span transfer time, `Σ span_height_i × row_time`, instead of the naive `bottom_row − top_row` union — provably *at least* as safe, since it only makes the model of how fast the write finishes more accurate, never assumes it finishes faster than it will) touches the exact safety proof the user's own eyes verified tear-free, and re-verifying that after a change needs a fresh visual check this session had no way to obtain. Also investigated and not shipped for the same reason: the RAMWRC (`0x3C`) per-chunk command reduction named in this task's own brief — real (~70 µs/chunk, ~3.5% of the 16.75 ms budget across a typical ~8-chunk cycle) but requires bypassing the vendor CO5300 driver's own `esp_lcd_panel_draw_bitmap()` with hand-rolled `s_panel_io` transactions, and a wrong coordinate/opcode there would show up as on-glass pixel corruption that the framebuffer-based debug snapshot **cannot** catch (it never touches the wire path being changed) — same "needs the user's eyes, not a snapshot" gate as (1) above, and smaller expected payoff than the wait-conservatism fix regardless. (2) **`dyno-cell` min-56 dip: did not reproduce.** All 8 trials read **min 57-58, median 60-61** — at or above the historical min 57/median 60 reference, both with `pixelShift` on and off. The leading confound hypothesis (`pixelShift`'s 90 s full-repaint landing inside the measurement window) is ruled out directly: uptime at guard-start was consistently ~4.7 s and at guard-end ~40.6 s across all trials, so the 30 s window never reaches the 90 s `pixelShiftSec` boundary regardless of pixelShift state. Conclusion: the original min-56-in-3-of-4 result was itself reported as "not absolute" (57 once), and 8 further trials finding zero repeats of it is stronger evidence for **sampling noise in a minimum-of-~25-buckets statistic** (a single unlucky one-second bucket is enough to move a minimum by 1, and this session could not force one back into existence) than for a systematic regression. Judged acceptable; not fixed, because there was nothing reproducible to fix. | Both isolation methods and the reproduction attempt are hardware-measured and committed (`tools/bench_fast_motion.py`); re-run them rather than trusting these numbers. The two identified next levers (per-span TE-wait timing; RAMWRC) are real candidates for a future session **that has the user's eyes on the physical panel available**, not for one that does not — this session declined to ship either rather than claim a display-path fix it could not verify. `regionDBuf` was left ON, matching the non-negotiable tearing fix; nothing in this session traded cadence for it. Board restored to `vault-tec`/demo/teSync/regionDBuf/pixelShift all ON, `demoFastSweep` OFF, matching the state found at session start. |
| The per-span TE-wait fix shipped and flashed for the user to verify by eye, but does not move the fast-motion numbers | Coordinator asked for the previously-identified per-span fix (row above) to actually be built and put in front of the user at the bench, since "needs the user's eyes" is resolved by giving them a build to look at, not by declining to ship anything. Branch `spike/fast-motion-cadence`. RAMWRC explicitly excluded from this round (kept to one variable). | `te_wait_for_region_spans()` replaces `te_wait_for_region()`: same early/late proof, scored per span (using each span's own y0/y1) instead of once against the whole cycle's `[top_row, bottom_row]` union - see the block comment on the function for the full argument, including where it is and is not a strict superset of the old union proof. First cut converted an earlier span's row count directly 1:1 into "scan rows" for the EARLY projection - equivalent to assuming the WRITE moves at the SCAN's slower ~35.95 µs/row rate instead of its own measured ~31.3 µs/row. Hardware A/B caught this immediately: fast-sweep `renderFps` median fell from 59 (old union) to 54-57 across repeated runs of the first cut, and `teSkips` went DOWN (368 vs 395), the opposite of what the fix was supposed to do - an ordinary tall single span (the vault needle near vertical is ~150-200 rows) alone was enough to inflate the projected scan position past what the union check needed. Fixed by introducing `BOOST_REGION_DBUF_WRITE_ROW_TIME_NS` (32 µs/row, rounded up from the measured ~31.3 µs/row) for the elapsed-time estimate, converted to scan-row units for the actual comparison; both the row-count and chunk-overhead terms now round UP (ceiling division), since under-estimating elapsed time is the unsafe direction for an EARLY proof. | **Corrected fix vs. the union baseline, interleaved hardware A/B** (rebuild + reflash between every arm - PowerShell `idf.py -p COM3 build flash` directly, not wrapped through Bash's `powershell.exe`, which corrupts the IDF Python-environment detection and fails the build outright; `tools/bench_fast_motion.py sweep`, 3 rounds, `demoFastSweep` at 9.789 psi/s, pixelShift controlled off): union **59/59/55** vs per-span **59/59/55** median `renderFps` per round (paired, essentially identical run-for-run - the fast-sweep's own fixed 4.92 s period aligning differently with a fixed-delay sample window each reboot is itself a real source of ±4-5 FPS median swing between *identical* builds, confirmed by measuring the union build against itself twice), `worstRenderUs` median 30,979/32,387/29,408 vs 29,340/31,635/30,217 (paired, no consistent direction). Averaged `teSkips` across the 3 rounds: union 360, per-span 381 (**+5.8%**) - a real, if modest, increase in the mechanism doing what it was built to do. `framesOverBudget` summed: union 153, per-span 148 (**-3%**). **Organic cross-check, fastest quartile**: `renderFps` median 42.0 (min 30) vs the pre-fix baseline's 41.5 (min 35), `framesOverBudget` median 19.0 vs 21.5 - again no clear win outside noise. `dyno-cell`/arc guard unaffected: 3 fresh boots, min 56-58/median 60, matching the noise band already characterised in the row above (not a new regression). No `ESP_ERR_NO_MEM`, `send color data failed`, or `teTimeouts` across the whole session. **Conclusion, reported as found rather than chased further**: the per-span fix is a real, verified, hardware-measured improvement to the underlying skip-rate mechanism, and is not a regression (unlike its first cut) - but it does not deliver a measurable improvement in the fast-motion cadence numbers that motivated it, in either isolation method. The likely reason: both the controlled sweep (a full-range triangle, which spends much of its time with the needle alone spanning a large single tall region) and typical organic fast motion are apparently dominated by single-span or adjacent-span cycles, where this fix is mathematically identical to the union version it replaces (`rows_before` is 0 for the first span); the specific "needle and a far-away digit label both invalidate at once, with a wide gap between them" scenario this fix targets is real (it is what `region_span_add`'s own disjoint-span tracking exists for) but is not, on this evidence, the dominant cost of fast-motion stutter. The binding constraint identified in the row above - rasterisation at ~13.6 ms against a 16.75 ms budget, worsened by whatever *does* force a real per-cycle wait - stands. | Flashed and left running on `vault-tec`/demo/teSync/regionDBuf/pixelShift all ON, `demoFastSweep` OFF (transient, does not survive reboot even if left on - confirmed off here regardless). **What needs the user's eyes now, framed as two separate questions**: (a) is the panel still tear-free with this build, exactly as it was before - this change touches the same safety proof the earlier tear-free confirmation was made against, so that confirmation should be treated as needing a fresh look, not assumed to still hold; (b) does fast motion look smoother than before, or unchanged - the telemetry here says "unchanged, and safely so," and if the user's eyes agree, that is the honest answer to report, not evidence to explain away. The Settings UI `regionDBuf` checkbox (`web/settings.html`/`web/app.js`, already on this branch via `6c99426`) lets them toggle it live to compare against OFF, keeping in mind OFF is known to tear and is for A/B contrast only, not a state to leave the board in. |
| Vault needle raster cost, not TE wait, was the dominant fast-motion bottleneck | The corrected per-span TE proof changed skip statistics but not cadence. Temporary phase telemetry then isolated `RENDER_START`→`RENDER_READY`: baseline raster p50 was 9.12/9.43 ms; suppressing only the needle draw while preserving its invalidation/transfer geometry reduced it to 5.58/6.18 ms and reached 60 FPS. Component arms showed the tapered wedge was primary (hub-only arm 6.84 ms/60 FPS) and the hub secondary (wedge-only arm 8.07 ms/59 FPS). Source inspection found `draw_vault_needle()` submitted three opaque triangles although the first two already tile the convex A-B-C-D trapezoid; the third A-B-D triangle added no geometry but still paid LVGL's mask/raster/blend path. | Removed only the redundant third triangle. Same-firmware interleaved runtime A/B, identical firmware and dirty geometry: two triangles median FPS **60/59**, raster p50 **8.25/9.58 ms**, over-budget totals **7/17**; legacy three triangles **56/55**, **9.50/10.84 ms**, **104/116**. Temporary profiling modes/metrics were removed before ship after review found they added API/memory/reproducibility surface. Final production build: controlled sweep min/median **58/60**, `worstRenderUs` median **17,949 us**, 8 over-budget frames; organic fastest quartile median **55 FPS**, 6 over-budget vs historical 41.5/21.5, with a single min-21/max-118.9 ms outlier retained rather than hidden. A fixed-hundredths-0 arm cut pixels/s about 10% but did not improve cadence, since tenths still changes every fast frame; not shipped. | Preserve the exact two-triangle split and tight three-segment invalidation. Do not reintroduce overlap "to hide a seam" without same-firmware A/B: static RGB565 snapshot and image inspection found no seam, pinhole, gap, malformed tip/base, or hub corruption. Direct RGB565 writes from `LV_EVENT_DRAW_MAIN` are prohibited: two async LVGL software draw units can race callback writes; any future fast raster path belongs inside draw-unit task execution. Final flashed state: `vault-tec`, demo/TE/regionDBuf on, fast sweep off; serial showed no stack overflow, Guru Meditation, `ESP_ERR_NO_MEM`, send-color failures, or TE timeouts. |
| `dyno-cell` was the last face still re-rasterising its static art every frame | Row 126 already showed `dyno-cell` at 0 dropped-frame gaps/s (best-paced face) yet row 117/599 still named `arc` the worst `worstRenderUs` offender once vault/hud were cached - its unfilled 270deg track, zero notch and five scale numerals were live `lv_arc`/`lv_line`/`lv_label` objects, so any wedge-invalidated rectangle that overlapped their bounding boxes forced a full re-stroke of the ring. | Same class of bug as the vault/hud row above: static furniture was drawn from vector primitives inside the live invalidation path instead of once. | `paint_arc_background()` bakes the ring, zero notch, numerals and the never-changing "PSI" mark into a PSRAM `lv_canvas` at scene build, reproducing each live object's exact `lv_draw_arc`/`lv_draw_line`/`lv_draw_label` call (same radii, same `lv_text_get_size` measurement) so the wedge invalidation and arc geometry are byte-for-byte unchanged. `boost_gauge_apply_config()` dropped arc's incremental `refresh_zero_notch()`/`refresh_tick_labels()` fast path (those objects no longer exist) and now takes the same `destroy_scene()`/`build_scene()` rebuild vault/hud/bigdigit already used, which is what repaints the cache when range/zero-angle change. A failed PSRAM allocation warns and skips the cached art, matching vault's degrade path rather than adding a second convention. | Host audit (`--theme dyno-cell --seconds 25`) unchanged before/after: flushed px/cycle mean 10519 max 36488, 0 severe mismatches - confirms geometry/invalidation untouched. Hardware, demo mode, 3 fresh boots, 30 s `/api/v1/state` polling windows: `worstRenderUs` max 58.4-63.7k / mean ~24-25k us before -> max 43.8-51.3k / mean ~22.7-23.1k us after; cadence guard min 56-57 -> 58-59, median 60 unchanged both sides. Runtime range change (`PUT /api/v1/config`) verified live via `/api/v1/debug/snapshot`: numerals and zero notch position updated with no reboot. One caveat: `lv_draw_label` queues tasks and only rasterises them in `lv_canvas_finish_layer()`, so a loop-local text buffer needs `dsc.text_local = 1` (copy) rather than a raw pointer - the first attempt silently rendered no numerals at all because the stack buffers were long reused by the time the canvas dispatched. |
| Dyno Cell zero notch disappeared behind the moving value arc | The arc background-cache change above baked the zero notch into the background canvas, then created the live value arc above that canvas. The geometry remained correct, but the object order inverted the original visual contract whenever the colored wedge reached zero. | Caching changed draw order even though it preserved coordinates. | Keep the expensive track and labels cached, but restore the tiny zero notch as a live `lv_line` created after `s_arc_value_canvas`. | On glass and in a debug snapshot, the zero notch must remain fully visible over both vacuum and boost wedges; rerun the Dyno Cell cadence guard because the live overlay intersects the moving arc. |
| Night City showed only a moving arc blob when selected during vacuum | Scene rebuild could render before the first HUD sample. That sample committed its negative endpoint without invalidating the complete zero-to-value span, so subsequent endpoint-only invalidations clipped the full arc draw until a zero crossing forced both spans dirty. | On the first HUD sample, invalidate the complete zero-to-current span after committing the fill state. Angle mapping was already correct. | Host audit switched from an already-negative reading, pumped the rebuild before the first HUD sample, and reported 104 comparisons / 0 stale pixels. Keep that ordering in the audit. |
| Night City gradient fill is measurably slower, but is not the whole 40 FPS bottleneck | The user observed that Night City did not look like 60 FPS, especially with gradient fill enabled. A reproducible three-round fresh-boot hardware A/B (`night-city`, demo mode, pixel shift off, 10 s settle + 20 s sample per arm) measured gradient OFF at min/median **30/40 FPS** in every round and ON at **29/39, 29/39, 29/38**. Across-round medians: `worstRenderUs` **31.8 vs 32.0 ms**, `framesOverBudget` **11 vs 13/s**, `pixelsPerSecond` **0.688 vs 0.735 Mpx/s**. No TE timeouts. | `update_hud()` detects changes between 24 RGB565-quantized endpoint colours. At each crossing it correctly invalidates both complete old and new zero-to-value spans because `draw_hud_fill()` paints the entire fill one solid endpoint-derived colour. That adds work, but gradient OFF still reaches only 40 FPS, so disabling it cannot solve the larger Night City cost. | Added `tools/bench_hud_gradient.py`, which reboots each arm, asserts Night City/demo/gradient state, controls pixel shift off, records pacing/work metrics, and restores the initial board configuration. No renderer change yet: fewer steps trade cadence for more visible colour jumps, while a true fixed spatial gradient changes the visual semantics and needs its own stale-pixel-safe design and hardware A/B. | Do not describe `hudGradient` as a free or per-pixel gradient: it is a quantized whole-fill recolour. Optimize against `worstRenderUs`, `framesOverBudget`, and `pixelsPerSecond`, not FPS alone; preserve the first-sample full-span invalidation and committed draw/invalidate state. |
| Night City's chromatic ghost alpha blends were the largest isolated live-render cost | Compile-time diagnostic arms suppressed one operation while preserving update state and invalidation geometry. Gradient-on baseline was **39 FPS / 30.6 ms** median `worstRenderUs`; no ghost **45 / 19.1**, no primary digits **44.5 / 28.8**, no fill arc **43 / 27.6**, no cached background **41 / 28.0**, and all four suppressed **46 / 16.7**. The individual deltas are not additive because two draw units, clipping and TE waits interact, but the ghost result is unambiguous. | `draw_hud_glitch()` submitted two 96 px labels at `LV_OPA_70`. Their shifted edges sit mostly over the static face, so software alpha blending paid destination reads and per-pixel blends twice. | Pre-blend each ghost colour against `theme->face` with `lv_color_mix(..., LV_OPA_70)` and submit both labels at `LV_OPA_COVER`; offsets, font, text, draw order and dirty bounds are unchanged. This is deliberately an approximation, not framebuffer-identical where the ghosts overlap each other or other art. Removed the temporary profiling masks before shipping. Production hardware after the change: gradient ON min/median **27/44 FPS**, OFF **32/46**, no TE timeouts; the low gradient-on min came from one retained outlier rather than being hidden. | The approximation assumes the face is the dominant backdrop. If future art or another live object is placed behind those shifted glyph edges, reassess on glass or pre-render the complete intended stack. The face still misses 60 FPS; next wins are more invasive glyph/arc caching, not another scheduler or QSPI tweak. |
| Tenths cache was incomplete and its lifecycle was unsafe | `lv_font_get_glyph_bitmap()` returns an `lv_draw_buf_t *`, not raw pixels, and mutable PSRAM-backed A8 sources could be retained by asynchronous draw units after publication or teardown. | Completed one immutable **34,786 B** PSRAM readout cache for digits 0-9, decimal, minus, all main labels, and the ghost pass. Stable descriptors are published once; `lv_draw_wait_for_finish()` drains draw units before scene/cache teardown. Allocation failure keeps the source-font fallback. | Simulator Night City audit: **517 comparisons / 0 mismatches**. Hardware: 60 rapid four-theme cycles plus a 60 s Night City soak, no freeze, panic, `ESP_ERR_NO_MEM`, send-color error, or TE timeout. Full-cache hardware benchmark: 3 interleaved rounds, 6 arms, 336 samples; gradient-off aggregate median **42.0 FPS**, `worstRenderUs` **19,378.25 us**, `pixelsPerSecond` **741,639**, zero TE timeouts. Prior tenths-only data was one round (2 arms, 112 samples): **40.75 FPS**, **28,440 us**, **728,238 pixels/s**. This is directional only, not a matched causal A/B. | Cache storage must remain immutable and alive through all callbacks; drain draw units before deleting scene objects or freeing it. Do not use mutable per-frame `lv_image_set_src()` publication. |
| Web mirrors drifted from the completed renderer contract | Night City's chromatic split had become visually negligible at **0.4 alpha / 3 px**. Big Digit ignored `bigDigitStaticBg`, `staticColor`, `colorText`, and `textColor`. | Mirror Night City at **0.7 alpha / 6 px** and make Big Digit consume all four settings. | Host and physical readout verification remained clean; the full-cache hardware result above is the relevant 3-round evidence, while the prior tenths-only comparison is explicitly one round. | Keep web and firmware renderer settings named and behaviorally covered; do not reduce the chromatic split below its visible 0.7/6 px contract or drop any Big Digit setting from the renderer. |
| Night City could not turn unused AMOLED pixels fully off, and its arc looked too light | The face colour was structurally fixed at `#080A08`, and the HUD track/fill width was 10 px in both renderers. | Add persisted `hudTrueBlack` to the themes API and Night City colour menu; use it for the screen, cached face, ghost pre-blend, and web mirror. Increase only the HUD track/fill to **15 px (1.5x)** and use the same width for invalidation. | Host Night City audit: 517 comparisons / 0 stale mismatches. Firmware built/flashed on COM3; true-black PUT survived restart. Browser mirror/control verified live. Dyno Cell hardware cadence guard remained min 58 / median 61 over 103 samples; Night City reported 44 FPS / 20,191 us worst render with zero TE timeouts after restart. | Keep the default dark face available when unchecked. Any later width change must update static track, live fill, physical dirty bounds, and web mirror together. |
| Night City's immutable readout cache appeared to save little, and its smaller-looking arc still ran slower than Dyno Cell | The source 96 px font is already uncompressed 4-bpp data, so expanding 12 glyphs into A8 PSRAM removes lookup/format work but not the dominant three-pass coverage raster, dirty-box reconstruction, or clipped PSRAM background blit. LVGL charges clipped rectangle area rather than lit-pixel count; Night City also has two ghost passes and a larger 96 px readout, while Dyno Cell has one smaller readout and narrow endpoint work. | Validate every cached descriptor/bound and retain `BOOST_HUD_READOUT_CACHE=0` for matched source-font A/B. Consolidate ghosts/sign/slots into one styleless draw callback with changed-slot invalidation and outer-ring clip rejection. Animate only committed arc geometry through a non-overshooting 40 ms latest-target linear interpolator; raw values still drive numbers, model/API, peaks, colours, and thresholds. | Host 30 s audits: Night City 620/0 stale and 7,297 px/cycle versus 11,254 before; Dyno 620/0. COM3 three-round Night City: gradient-off worstRenderUs 17.06-17.12 ms and 0.47-0.50 Mpx/s versus baseline 18.94-19.08 ms and 0.75-0.78 Mpx/s; median renderFps still 41-42. Dyno guard min 58/median 61 over 103 samples. Region-DBUF-off and TE-off trials did not close the remaining budget; reject the RGB565 tile prototype because host work rose to 21,175 px/cycle. | Do not describe `renderFps` as panel refresh. Optimize `worstRenderUs`, render gaps, over-budget frames, and pixels/s together. Never animate the authoritative numeric/model value or delay overboost colour. Keep draw and invalidation on the same committed visual geometry. |
| Final TPMS/Vault/gradient follow-up | The final branch needed one persisted Vault geometry option, tighter gradient invalidation, and a physical hold that matched the intended feel without weakening the 16 ms gauge path. | Compile-time geometry and repeated same-side full-span invalidation made retained trials hard to reason about; browser Big Digit also used continuous colors while firmware used buckets. | `vaultNeedleTail` defaults off and is persisted through the theme store/API/web editor; draw and all Vault invalidation paths share its 0/26 px runtime extent. Arc/HUD recolor same-side unions once, Big Digit/web share the 24-positive-bucket ramp, and RGB565-equal custom-palette buckets skip needless setters. Hold-to-dim is one second and commits brightness only after a successful panel command. The final 25 s Vault audit measured 10,786 mean px/cycle, zero severe mismatches, and six isolated one-step AA seams over 517 comparisons; simulator and ESP-IDF builds passed and COM3 flashed successfully. | Geometry, invalidation, API persistence, browser parity, and generated assets are one change. Document isolated RGB565 AA seams separately from broad stale trails; never call a strict nonzero audit exit a severe rendering failure when `severe mismatches` is zero. |
| Night City's ring left unused space at the panel edge | The 15 px arc remained at radius 206 and its 16 px ticks ended at radius 214, leaving roughly 17 px beyond their stroke. | Move track/fill radius to 225 and translate unchanged ticks from 198-214 to 217-233; move the zero notch and update physical invalidation plus the web mirror in lockstep. | Host audit: 517 comparisons / 0 stale mismatches. Hardware, one 60 s arm each: gradient off min/median 30/41 FPS, `worstRenderUs` median 19,187.5 us, 0 TE timeouts; gradient on 29/39, 19,889.5 us, 0 timeouts. Dyno Cell gate min 58 / median 60 over 104 samples. | Outer tick strokes deliberately clip at the circular panel boundary. Keep tick length 16 px and all track/fill/invalidation/mirror radii synchronized. |
| Vault-Tec took roughly a second longer than other themes to select | Every scene switch freed its 434 KB static canvas. Returning to Vault synchronously repeated the serial 217k-pixel error-diffusion vignette, including one `sqrtf` and dependent three-channel diffusion per pixel; both swipe and web selection block in the same scene rebuild. | Retain the completed Vault canvas across theme switches and repaint it only when its static-art cache key changes (range, zero angle, palette, face, or vignette). | Hardware web PUT timing after flash: first Vault build 1077 ms; cached returns 64, 101 and 101 ms (other intervening themes 69-170 ms). Host Vault audit: 62 comparisons / 0 stale pixels. Dyno Cell cadence after 3 s settle: min 58 / median 61 over 104 samples. Keep the extra persistent PSRAM allocation in mind when checking allocation failures. |
| Vault-Tec needle briefly appeared at zero after a theme switch | `build_vault()` reset the newly-created needle object to the zero-angle position even though `s_display_psi` retained the latest sample across scene rebuilds. The next 16 ms update corrected it, making the needle visibly jump. | Seed `s_vault_needle_deg` and `s_vault_needle_over` from `s_display_psi` while building the scene. | Simulator audit holds +8.0 PSI, rebuilds into Vault-Tec, pumps LVGL without another sample, and requires the next sample to move the needle by 0.000 degrees before the normal sweep audit. |
| Marquee's single 72-bulb accent border became three zone rings | The user wanted the static dot border to carry the zone mapping: innermost vacuum, middle boost, outermost overboost - and, after a first render, asked for the rings spread wider apart, the centre shrunk to the tube/segments readout (one sprite set, not two), and the old two-tone look (dim neutral track + vibrant accents) restored instead of all-vibrant rings. The old design had 24 live "accent" bulbs restyling on every zone flip; a live-restyling version of three full 72-bulb rings would need 36+ invalidation boxes per flip (a full ring's bounding box is the whole face), overflowing LVGL's 32-slot invalidation buffer and forcing a full-screen repaint on every flip - several times per second near zero crossing. | Bake all three rings statically in the two-tone language: dead bulbs stay `track`, every sixth pair blooms in THAT RING'S zone colour through `neon_bulb_accent()`. No live pass, no flip invalidation; the border only changes with the palette. `neon_bg_key_t` gained `vacuum`/`boost`/`overboost` (marquee only; ring layouts keep them zero) because zone colours are user-editable and are now baked. Rings at centreline 192/208/224 (`NEON_BULB_RING_STEP` 16 = 9 px bulb + 7 px dark gap); outer silhouette unchanged (tips at 228). Marquee's oversized 130 px readout, its marquee-twin cell metrics, its `NEON_MARQUEE_READOUT_TOP`/`STACK_DY` offsets and the `neon_huge` font/sprite set were all deleted - every layout now shares `NEON_BIG`/`NEON_FONT_PX` metrics, one sprite set, one zone-word Y (-95), one lower-stack rhythm; `main/` and `sim/` CMakeLists dropped `neon_huge.c`. The bulb draw stat (`g_neon_bulbs`) was removed with the live pass. | Sim marquee audit: 517 compares / 0 stale / 0 severe, throughput 1.099 Mpx/s - CHEAPER than v1's 1.279 because the smaller shared readout flushes less. Tube and segments audits unchanged at 310/0/0. Parity test re-derives the bulb colour reference from `boost_gauge.c` (dim-then-bloom, matching `scale_rgb` rounding) and asserts the two-tone pattern and the three radii; `node tools/test_neon_web_parity.js` green. Violet and Miami preset renders confirm rings follow the preset's zone colours. | The innermost ring's inner edge is now 188, and the clearance argument is the SAME one the ring layouts already rely on (widest readout ink ~170 vs the ring's 186 inner glow edge) - marquee's bar/PEAK stack sits at the shared rhythm, PEAK corner radius ~185, inside 188. A restyle-on-flip ring on this face is a cadence trap: price the invalidation boxes against LVGL's inv buffer before building one. |
| Marquee rings spread again, centre shrunk to the shared readout, and lighting became a live stage ladder - then a rotating chase | The static all-baked rings read as "too close together" even at step 16; the user asked for ~1.5-2x spread, staggered (not radially aligned) accents, accents that only light once that stage of boost is reached, and confirmed the old two-tone (dim track + vibrant accent) is the look. The outer ring cannot move (tips at 228 vs panel ~233), so spreading moves the inner rings INWARD, which collides with the full-size 118 px readout composition (~184 px half-width incl glow), the bar corners (~172), and the PEAK stack corner (~183) - so the whole marquee centre must shrink, not just accept a tighter ring. | Step 24 (1.5x): rings at 176/200/224, inner edge 172. The centre draws the SAME shared `NEON_BIG` 118 px A8 sprite set scaled to 0.91 (then 0.87) at blit time via `lv_draw_image` scale_x/scale_y (transform_a8 + transform_and_recolor path), with `neon_mq()` scaling every centre geometry constant (readout metrics, bar half/y/h, stack label Ys, invalidation spans) so draw and dirty-boxes agree. `NEON_MARQUEE_CENTER_SCALE` 0.87 + `NEON_MARQUEE_READOUT_LIFT` 12 (extra up-lift because scaling pulls the readout down) shared by draw and invalidation via `neon_readout_top_off()`. Bar shortened 300->264 (`NEON_BAR_HALF` 150->132), lower stack lifted 8 px (unit/rule/peak 128/138/158). Accent pattern staggered per ring `NEON_BULB_IS_ACCENT(i,z) = ((i + 2z) % 6) < 2`; lighting is a CUMULATIVE stage ladder (ring z lit iff `neon_zone_id(psi) >= z`: vacuum lights only the inner ring, boost adds the middle, overboost all three). All 216 bulbs bake in `track`; each reached ring's 24 accents are LIVE-drawn in that ring's zone colour via `neon_bulb_accent()` - a zone flip invalidates only the changed rings' 12 PAIR-boxes each (single-step flip = 12, two-zone jump = 24, inside LVGL's 32-slot buffer). Zone colours were removed from `neon_bg_key_t` again (the bake no longer uses them). Web mirror mirrors the scale, the ladder, and the stagger; parity test re-derives the bulb colour from firmware constants and asserts the ladder at overboost (all three rings lit). | Sim marquee audit: 0 severe, isolated AA seams only (2,577 px / worst 25 px, the known scaled-sprite transform artefact - tube/segments are 0/0), throughput 1.018 Mpx/s at 62.5 Hz. Parity test green including a second render at psi 8.5 to prove all three rings light and the stagger. | **Rotating mode (`neonMarqueeSpin`, persisted per-theme like `hudTrueBlack`):** accent pattern becomes `((i + 2z + phase_z) % 6) < 2` with `phase_z` a 0-5 index, one ring advancing per `NEON_MARQUEE_SPIN_MS`=90 ms tick round-robin (ring z steps when tick%3==z, so a full 6-phase rotation takes 1.62 s), inner/outer clockwise (-1) and middle counterclockwise (+1) on the y-down screen. Phases live in `s_neon_spin_phase[]`, reset to 0 on scene build; unreached rings advance silently (nothing lit to repaint). A spin step changes 2 bulbs per 6-group, so it invalidates 12 three-bulb boxes for the advancing ring - and is SKIPPED on samples that already do a zone flip so flip+spin never stack past the 32-slot buffer. **Bug caught by the spin-on sim audit:** the first version invalidated `base-1,base,base+1` around the POST-advance base, which is correct only for dir=-1; for dir=+1 the accent pair slides the other way and the newly-darkened bulb was left stale (245,772 px severe). Fixed by capturing `base_old` before the advance and starting the 3-residue union at `base_old` for dir=-1 but `base_new` for dir=+1 - spin-on audit then matched the spin-off baseline (0 severe, 2,577 px isolated seams). `--neon-spin` and `--neon-chase DIR` sim flags render the chase for previews; mock server round-trips the toggle; parity test asserts the mirror's `NEON_MARQUEE_SPIN_MS` and direction table equal firmware's and that accent positions follow the round-robin phase formula at explicit tick counts. |
| Marquee dot spacing made uniform across the three rings | The three rings each had 72 bulbs, so the CHORD spacing (2*pi*r/N) scaled with radius: inner 15.4 px, middle 17.4 px, outer 19.5 px - the inner ring was 21% tighter than the outer, which read as cramped. | Per-ring bulb counts chosen so chord spacing is uniform: inner 54 (20.48 px), middle 66 (19.04 px), outer 72 (19.55 px) - within a pixel of the outer's spacing, vs the old 4 px spread. All three stay divisible by 6 so the 2-lit/4-dark accent pattern wraps seamlessly and the invalidation groups of 6 stay whole (`NEON_BULB_N(z)` macro over `NEON_BULB_N_INNER/MID/OUTER`; the spin and zone-flip loops use `NEON_BULB_N(z)/6`, so box counts per ring are 9/11/12). Web mirror (`ringN`), parity test (reads the three defines, ladder + spin + radius blocks all offset-index per ring), mock unchanged. | Parity green (ladder, spin at 6 tick counts, radii); sim marquee spin-on audit 0 severe / 2,578 px isolated AA seams, 1.126 Mpx/s; hardware flash clean boot, toggle survived NVS reboot. Hardware 30 s cadence: median 55-56 renderFps with pixelsPerSecond ~1.1 Mpx/s - the change strictly reduces work (216 -> 192 bulbs, fewer invalidation boxes) and the FPS spread vs the earlier capture is the demo-sweep phase confound, not a regression. | Never assume equal bulb counts give equal visual spacing on concentric rings - the chord scales with radius. Keep the count divisible by the accent period so the pattern and the invalidation groups stay whole. |
| Marquee readout repaints paid LVGL's per-frame transform; pre-scaled sprites fix it | The marquee draws the shared 118 px A8 sprite set at NEON_MARQUEE_CENTER_SCALE (0.87) through `lv_draw_image` scale_x/scale_y, routing every readout cell repaint through the SW transform path (inverse map + bilinear). Host A/B on identical dirty regions isolated the transform at ~35-40% of readout-repaint time: plain blit p50 0.09 ms / max 0.45 ms vs transform p50 0.14 ms / max 2.15 ms, and the per-frame transform's pixel rounding was the cause of the marquee's known "isolated AA seam" stale-pixel class (2,577-2,610 px, never severe). | `neon_bake_scaled_sprites()` bakes a second 0.87-size A8 set ONCE per marquee scene build: each glyph crop is re-rendered through the SAME `lv_draw_image` transform into a scratch RGB565 canvas (so the pixels are identical to what the per-frame draw painted), the exact transformed area is copied out using LVGL's own integer corner math (`bw/2 + ((±bw/2 * scale) >> 8)`), and each slot's `bbox_s` is the tile's dest offset from the blit anchor. Live blits become plain stride-copy blends (scale=1); allocation failure falls back to the per-frame transform. ~100 KB extra PSRAM while the marquee sprite layout is active; first marquee build ~513 ms (scaled bake adds ~66 ms over the plain glyph bake), cached returns ~172 ms. | Host: parity green, geom green, marquee audits spin-off AND spin-on now **0 severe AND 0 stale px** (the pre-scaled blits eliminated the readout AA-seam class), p50 cycle 0.09 ms / max 0.56 ms, big-cycle repaints 0.30-0.44 ms; tube/segments audits unchanged (0/0, 1.258 Mpx/s). Hardware A/B, fresh boot each arm, spin + demo on, pixel shift off, 30 s (bench committed as `tools/bench_neon_readout.py`): BEFORE (per-frame transform) renderFps median 55 / min 41, framesOverBudget/s 33.2, worstRenderUs median 43.0k / max 63.0k us; AFTER (pre-scaled) median 57-58 / min 44-47, over-budget/s **21.6 (−35%)**, worstRenderUs median 42.0k / max 55.7k us. | The median worst stays ~42 ms on both arms: the worst cycles are TE-wait + merged full-region raster bound, not sprite bound - the win shows as fewer over-budget frames and a better tail, not a lower median worst. Any future readout change must keep the scaled-set path pixel-identical to the per-frame transform (same lv_draw_image call at bake) or re-verify the look on glass; never reintroduce per-frame sprite scaling without re-running the host A/B. |
| Marquee accent anchor shifted again; spin-vs-min-FPS measured on the board | The user's static-pattern review of 419d04d found the OUTER ring's accent pair still straddled the bottom axis while the inner ring's pairs flanked it (off-axis), i.e. the two read differently at 6 o'clock. Separately, the pre-scaled-readout A/B (row above) left "why is min renderFps still in the 40s" open: worst seconds had 10-13 over-budget cycles/s with 50-61 ms worst cycles, but the correlation was not isolated. | `NEON_BULB_ACCENT_OFFSET(z)` = `(z)==1 ? 3 : (z)==2 ? 2 : 0` (was 0/3/0): middle ring keeps its bottom-centre pair (bulb N/2 at 6 o'clock, partner one dot left), the OUTER ring moves two bulbs on so its pairs sit at residues 2,3 and FLANK top/bottom instead of straddling them - the inner ring's pattern, as close as the different counts allow (outer pair rel +20/+25 deg vs inner +20/+26.7 at the bottom; the top pair becomes asymmetric as an inherent side effect of the 6-bulb period). Web mirror and parity test (ladder + spin blocks) updated in lockstep; sim marquee audit stays 0 severe / 0 stale. **Min-FPS isolation (fresh captures, same ddbf9d5 build, neon/marquee/demo, pixelShift off; harness `tools/corr_zone_flip_fps.py`):** spin OFF 120 s -> min 58 / med 61, zone-flip seconds never below 58 (flips cost ~2 FPS, ob/s 1.8x steady); spin ON 181 s -> min 45 / med 58, worst 10 seconds carry 10-13 over-budget cycles/s at 50-61 ms worst cycles, 8/10 coinciding with zone crossings. The 40s mins are fast-motion seconds (demo sweep peak slew 9.789 psi/s near the zero crossing), where every tick invalidates the tenths cell + bar span; each spin step is an extra render cycle that pays the regionDBuf TE wait (up to a full 16.7 ms period) when the scan is crossing the readout band (rows ~185-288, right in the scan's path), so ~11 extra cycles/s cost ~13 FPS (58 -> 45). Zone flips add the widest single repaint (~40 k px readout recolor + word + bar + ring boxes, ~40 ms) but are NOT the floor (spin-off flip seconds >= 58). | The spin toggle is the dominant min-FPS lever and it is decorative: each 90 ms step is a render cycle charged the TE wait in fast motion. Caching the accent dots as sprites would NOT help - they are already opaque `lv_draw_rect` fills drawn only where dirty, and the cost is per-cycle (TE wait), not per-pixel; the pre-scaled sprite A/B already proved pixel-cost cuts move min only 41 -> 47. Real levers: slow the spin cadence, defer steps on heavy fast-motion ticks (spin already defers on zone-flip frames), or the stubbed `BOOST_LCD_TE_SCANLINE`. Re-measure min-FPS with `tools/corr_zone_flip_fps.py` (it enables spin, captures ~4 Hz, restores spin to off) rather than a 30 s window - a 30 s window can miss or over-sample the crossing seconds. |
| Neon invalidation tightened for the 60 fps push (2026-08-09 working tree; host-verified, hardware bench pending) | The marquee pre-scaled set AND the full-size set (tube/segments) both blit per-glyph tiles at `anchor + bbox`, but every readout-cell invalidation was the uniform label box (cell pitch + bleed, ~±41 px) unioned with the full-sprite tile — sized to SPACING, not ink, so it over-covered by tens of px per cell on every changed-cell repaint. The marquee bar also invalidated on every 16 ms sample whether the fill moved a pixel or not, and the live accent pass scanned all 192 bulbs on every callback invocation even when the dirty region could not reach the rings. | The invalidation never asked the baked sprite for its own footprint (it has one: the bake-time bbox + tile width). `neon_cell_x_span`/`neon_sign_x_span` now take the glyph index and REPLACE the label box with the tile's exact extent (+1 px AA margin): the marquee scaled set via the pre-scaled tile's `bbox_s` at the scaled anchor, the full-size set (mq=1.0) via the full-size bbox at `spr_dx`. Changed cells union the OLD and NEW glyph footprints (a '1' replacing a '0' sits differently), the count-change path still unions into the full composition box, and the fallbacks (sprites unavailable, marquee per-frame-transform) keep the conservative label-box union. The bar is gated on the DRAWN pixel extent + zone flip (`s_neon_bar_lo/hi`, INT_MIN/INT_MAX sentinels reset at scene build) so a static marquee goes idle like every other face. `neon_bulb_pos` offsets are precomputed once (bit-identical `lroundf(cosf/sinf·r)` table); the live accent scan is skipped when the dirty region stays inside the innermost ring's inner edge (`clip_reaches_radius`). | Host audits (25 s, 1550 samples, all four variants): **0 severe / 0 stale** everywhere. Marquee flush unchanged 14,848 px/cycle (spin 16,441); cycles 1350/1550 no-spin (the bar gate retired 200 cycles) and 1377/1550 spin. Tube/segments flush **19,753 → 18,397 px/cycle (−6.9%)** from the full-size tight span; cycles 1542/1550. `tools/test_neon_geom.c` and `node tools/test_neon_web_parity.js` green. The `±14` pad in `neon_inv_span` is NOT slack — it is the halo band's inner edge (radius 199, width 13 → inner 192.5) versus the invalidation's assumed 228±21 → 207; keep it. | Any future readout change must keep the invalidation and the blit sharing the SAME anchor+bbox formula (marquee: scaled anchor + `bbox_s`; full-size: `spr_dx` + bbox) or the tight span strands pixels. The locked-60 claim still needs the board: re-run `tools/bench_fast_motion.py` sweep + `tools/check_display_cadence.py` per layout with neon/demo on and compare `renderFps`/`framesOverBudget`/`worstRenderUs`, plus a fresh visual tear check. |
| Hardware validation completed (2026-08-09): locked-60 bench and the FPS-vs-TE accounting | The row above left "hardware bench pending". Separately, `_reconcile_te.py` summed waits+skips (~1.47x fps), implying teSkips and teWaits were separate event classes. The real accounting: `te_wait_for_region_spans()` increments `teWaits` UNCONDITIONALLY once per writeback/RENDER_READY-with-data pass (one per render cycle), so **teWaits == renderFps by construction**, and `teSkips` is only the SUBSET of those calls that skipped the wait (skips ⊂ waits). | Verified on hardware across 41 windows: `waits/fps = 1.000` everywhere. Battery A (30 s/window, fresh captures, all four neon layouts + dyno-cell, `teTimeouts 0` everywhere): dyno-cell min 58/med 61 (guard PASS), tube 53/58, segments 40/57, marquee 26/36 — nearly identical to the prior session reference (58/61, 52/58, 39/57, 24/36). Fast-motion constant-slew sweeps (`tools/bench_fast_motion.py sweep`, fresh boot per arm): marquee **min 56 / med 59** (1 ob/s, worstUs 43.4 ms), tube 45/56 (5 ob/s), segments **29/45 (14 ob/s)** — under sustained slew the layout ranking INVERTS vs the organic demo: segments re-lights discrete wedges every tick while the marquee's bar+readout cost stays bounded. Organic cross-check (90 s, marquee): fastest crossing seconds min 43/med 52 vs slowest peak-dwell seconds **min 24 / med 31** — the marquee's floor is the DWELL seconds (needle hovering at a turning point while the tenths digit flutters), not fast motion; the opposite of the Vault pattern, which must therefore be measured per layout, never assumed. `_reconcile_te.py` output fixed to report skips as a % of waits instead of an additive rate. README cadence section updated with these numbers. | A future TE-metric read: teWaits==renderFps is a property of the counter's placement (one increment per writeback pass), not a coincidence; teSkips ⊂ teWaits; only `teTimeouts` is an independent error signal (0 across every run this session). The locked-60 claim is now validated for dyno-cell (guard PASS) and for the marquee in the constant-slew regime (56-59); organic-demo medians sit lower on every face by design. Remaining before calling the neon work done: a fresh visual tear check on the physical panel — framebuffer snapshots cannot contain a tear, so only the user's eyes on the glass can close that item. |
| Contract (2026-08-09): every selectable theme is a locked-60 target; dyno-cell is the reference guard, not a ceiling | The cadence contract and AMOLED gate read as if dyno-cell were the only face expected at 60 FPS ("Only the first of those is the guard" / "the richer faces legitimately sit lower than arc"). That framing predates the other faces — dyno-cell was the only theme when the guard was established — and survived as a permission for every later face to sit below 60. | Per user directive: **every selectable theme locked at 60 FPS** in demo mode — dyno-cell, vault-tec, night-city, big-digit, and neon tube/segments/marquee must each hold a sustained median ≥60 under both the organic demo waveform and the constant-slew fast-motion sweep (`tools/bench_fast_motion.py sweep`, 9.789 psi/s). dyno-cell keeps its status as the reference guard (the conditions the threshold was established under); the sweep is the brutal-test instrument the remaining faces are measured against. No visual compromise is allowed to buy frames; a visual-vs-performance trade is a proposal to the user, not an implementation. | Baseline (2026-08-09, aafcfcf) sweep matrix (constant slew, 9.789 psi/s, fresh boot per arm): dyno-cell min 56 / med 60 (0 ob/s), vault-tec 59/60 (0 ob/s), night-city 41/60 (zone-crossing tail, 77 ob sum over 19 windows), big-digit 57/60 (0 ob/s), neon tube 45/56 (5 ob/s), segments 29/45 (14 ob/s), marquee 56/59 (1 ob/s), marquee spin-on 42/52.5 (8 ob/s). The organic demo differs sharply where dwell-time flutter dominates: big-digit ~27-30 (bucket-boundary jitter re-runs the banded ground sweep), marquee 26/36 (tenths flutter), night-city ~40-42 (zone flips). The two waveforms stress different costs and BOTH are required gates. |
| Theme optimization campaign (2026-08-09): four no-visual-change wins integrated; the remaining gaps are visual-vs-performance trades (proposals) | The locked-60 contract needs per-theme work. A 5-agent campaign (one per theme, each in its own worktree) plus coordinator work produced four host-verified, hardware-verified commits on main. | (a) dyno-cell (`df35958`): `update_arc()` ran a soft-float `%.1f` conversion for the PEAK label every tick and `set_value_arc()` recomputed angles/colours on dwell ticks where the wedge was already committed (its invalidations were zero-length no-ops). Peak text is now cached behind `s_peak_psi`; `set_value_arc()` early-outs on equal endpoint+colour. Wedge invalidation geometry byte-for-byte unchanged. (b) vault-tec (`9402ff2`): `invalidate_vault_needle()` applied one flat 9 px pad to all three radial slices although the wedge tapers 7→2.5 px; pads now follow the local half-width via a new `VAULT_NEEDLE_TIP_HALF` shared with the draw so the two cannot drift. (c) night-city (`ad49e8f`): the HUD fill arc invalidation used a ROUNDED stroke box (over-covered by HUD_ARC_WIDTH/2 on every edge on every tick); switched to the exact flat stroke box + 3 px AA margin. (d) vault-tec (`f0c0c32`, rescued from the completed vault subagent's second commit): `draw_vault_readout()` skips any slot whose box misses `layer->_clip_area` (`neon_area_overlaps`), eliminating the LVGL label draw-task allocation + clip test for invisible slots on every readout repaint; a skipped slot's ink sits inside its own 26x34 box and non-adjacent slot boxes are 23 px apart, so it cannot reach the dirty region. Rendered pixels byte-identical. | Host audits (0 severe everywhere; dyno 0 stale, night-city 0 stale, vault 3-5 isolated 1-step AA seams = the documented baseline condition): vault flushed px/cycle 10786→9926 (−8%, pad fix) then 9926→9862 with the clip-rejection (combined −8.6%); night-city 7141→6658 (−6.8%); dyno flush unchanged (geometry untouched). Hardware (fresh boots): sweep arms (30 s) — dyno 56/60→56/60 flat (the win shows in organic dwell), vault 59/60→58/60 with worstUs 17689→16906 (−4%), then the clip-rejection build (f0c0c32) re-verified on hardware: vault sweep median 60 (min 51 = one settle-transient window), worstUs median 17.9 ms, over-budget median 0, pixels/s 1.06 M, teTimeouts 0 — flat vs baseline, no regression. night-city min 41→43 with over-budget sum 77→70 (−9%, median 60 both). Organic matrix after (20 s arms): dyno 59/60 PASS, night-city 51/62 PASS, vault 52/58, neon tube 54/59, segments 36/56, marquee no-spin 27/34 / spin 25/36, big-digit 21/35 — the known organic floors. Conclusion: dyno/vault/night-city/big-digit all hold median 60 under the brutal sweep; the organic-demo floors (big-digit ~21-27, marquee 25-36, segments 36-56, tube 54-59) are the real remaining gaps, and the safe no-visual-change wins there are exhausted (tight per-glyph spans, pre-scaled sprites, idle gates, segment-box clip, banded recolour all already shipped). | **Proposals for the user (visual-vs-performance trades, NOT implemented):** (1) **Big Digit** — the organic floor is the ground re-colour re-firing on boundary jitter: buckets are ~0.42 psi wide (24 over 0..max) and the demo flutter is ±0.2 psi, so the value sits in boundary-crossing range roughly half the time it is positive; a committed-bucket hysteresis (start a banded wipe only when psi has moved a full bucket past the last committed one) would keep the visible sweep and stop bounce-back restarts, likely recovering most of the 21→60 organic gap. (2) **Neon segments** — the sweep floor (29/45) is the per-cycle raster of ~3.3 segments x 3 arcs plus the readout; reducing `NEON_NSEG` (fewer, wider wedges) is a chunkier look. (3) **Neon marquee** — the dwell floor is the tenths glyph fluttering at turning points; a fast-motion tenths sample-and-hold is a visible readout trade. (4) **Neon spin** — each 90 ms step pays a TE wait (already deferred on zone flips); slowing the cadence trades sparkle for cadence. (5) **Vault peak-mark** (from the vault subagent's report) — the PEAK object is 34x34 while the drawn triangle needs at most ~24x24 incl. AA; shrinking to ~26 cuts ~10% of mean flushed px with byte-identical rendered pixels but changes a layout property, so proposal only. (6) **Vault needle gate** — the 0.35 deg (1.03 px at tip) gate could rise to ~0.5-0.7 deg to skip more sub-pixel repaints; that is a visible jitter/lag trade, proposal only. All are conversations, not shipped. |
| Over-engineering cleanup (2026-08-11): ~2,600 lines of dead code, speculative tools and duplicated harness plumbing removed | A full-tree ponytail audit (not a diff) found dead tool files, a stranded legacy gesture subsystem, an unreachable Sport Cluster renderer, dead model/media plumbing, and eleven copies of the same board HTTP client with drifted timeouts. | **Deleted:** tools/model_neon_demand.py, gauge_preview.html, neon_mockup.py + preview/neon_mock/, bench_neon_cadence.py, neon_sprite_budget.py, capture_state.py; the legacy gesture subsystem + boost_gauge_create() in boost_gauge.c (stranded: boost_page.c owns gesture classification); Sport Cluster outright (renderer, enum member, `"sport"` style token, web mirror - user sign-off; design history stays in git); boost_model media-status plumbing (s_media, set/get_media_status, playback_supported - zero callers); #if 0 neon-numeral block; boost_page_root(); dot_index dead var; web drawSportGauge, mediaPreview, linMap, hudPrevPsi, el.shell/el.gaugeMirror, dead CSS; android dead model fields, pit-lane->dyno-cell defaults, ConnectionStore inlined, dead gradle deps, Math.floorMod. **Refactored:** three theme-payload folds -> applyThemePayload() (web/app.js), three /time POSTs -> syncDeviceClock(), tools/bench_common.py (api_get/put/post/wait_online/wait_display_metrics) shared by bench_fast_motion/bench_region_dbuf/bench_hud_gradient/bench_neon_readout. **Deliberately kept per user:** TPMS protocol layer + boost_tpms get/set/poll/.enabled/BLE define, TE-scanline compile stub, sim run_chase, tools/_reconcile_te.py, RGBA->PNG format. `neonSpinTicks` is NOT dead - the parity test injects it for a deterministic spin phase; the original "dead conditional" finding was wrong and the hook was kept. | Sim rebuilt (boost_gauge/theme/neon_geom/page/tpms all recompiled clean), full IDF build green with regenerated assets, neon web parity green, test_neon_geom + test_tpms_protocol pass, sim screenshots render, all touched tools py_compile, test_map_conversion passes, mock_server CSV endpoint verified, and the refactored dashboard exercised end-to-end in a browser against the mock (cockpit + settings load, badge Live-Http-4Hz, 5 themes/no sport, theme switch to Neon applies, regionDBuf toggle fires its fold). | Guard now: web edits are useless until tools/embed_web.py is re-run (done here); any future re-animation of the marquee spin must keep the state.neonSpinTicks parity-test hook. Next bench work should extend tools/bench_common.py instead of copy-pasting another api_get. |
| Neon tube inner-dark-ring (halo) tip pump traced to the 0.2 deg halo extension being quantized by LVGL's 1 deg integer arc grid; extension reverted, pump gone (2026-08-12, flashed + measured) | The first fix (a 0.2 deg halo tip extension to compensate the radius-dependent angular AA) made the inner ring WORSE in a different way: the user reported the inner dark ring 'goes out of sync ever so slightly... sometimes a tiny bit ahead and sometimes a tiny bit behind, like it's late to react'. | LVGL truncates arc angles to integers (`lv_draw_sw_arc.c:88-89`), so the extension arc [a_val, a_val+0.2] paints NOTHING when frac(a_val) <= 0.8 and a full 1 deg halo stub when frac > 0.8 (the zero-span case also early-returns at line 58). The halo's painted tip edge therefore pumped between aligned and +1 deg ahead (measured in the sim: h-t -0.82/-0.75/-0.90 on extension frames vs +0.10..+0.14 on aligned frames - a 1 deg dither on ~20-40% of frames). The original 'lag' diagnosis was itself partly a coverage-threshold measurement artifact (dim tones need higher coverage to read, so the halo's high-coverage edge sits inside the geometric tip while the bright bands' sits past it). | Removed `NEON_TUBE_HALO_TIP_EXT` entirely (the define, the extra halo-band arc in `draw_neon_live`, and the invalidation expansion in `update_neon`). With the extension gone the halo's painted edge tracks the track/cap exactly (same tip arc, same truncated end), and the residual visible offset is a constant sub-degree fade difference. | Sim TIPLOG harness (temporary, removed): halo-track delta constant +0.10..+0.14 deg across all vacuum frames (was -0.82/-0.75/-0.90 dithering). All three neon layouts still audit 0 severe / 0 stale. Board (linear sweep, BLOODMOON, 10 snapshots): track-halo range [-0.15, -0.01] deg - consistent sub-pixel, no pump. The sub-degree residual is inherent to the 1 deg integer arc grid + radius-dependent AA; a true fix would need a custom hard-edged tip mask, not an arc. A fresh visual check on glass is the final word. |
| Demo source became a 3-way select in Settings: Off (live sensors) / Demo / Demo + linear sweep (2026-08-12, flashed) | The board supports `demoFastSweep` (transient 9.789 psi/s constant-slew triangle) but the dashboard only exposed a demoMode checkbox, so the user could not switch the sweep on without the API. | The firmware already handled both fields; the web UI did not. `web/settings.html` replaced the demoMode checkbox with `<select id="demoMode">` (off/demo/sweep); `web/app.js` derives demoMode from `pick !== "off"` and demoFastSweep from `pick === "sweep"` in the form-to-payload direction, folds both booleans straight from the PUT response in `applyThemePayload` (the firmware echoes the full config), and `syncDisplayToggles` maps state back to the select (sweep > demo > off). `tools/mock_server.py` now round-trips `demoFastSweep` and serves GET /api/v1/themes/config. | Verified on the mock (PUT/GET round-trip both fields) and on the board: served settings.html contains the select, app.js contains demoFastSweep (decompress check), and the sweep runs with peak ratcheting to 9.99. demoFastSweep stays transient - it does not survive reboot and requires demoMode on. |
| Neon tube/segments geometry rework (2026-08-11, host-verified, not yet flashed) | User-requested visual tweaks to the neon theme: segments 35% wider with the original 2-degree gap restored; tube 0 marker 25% narrower and centred on the real zero; tube white outline kept skinny; the track widened into two clearly distinct tones that read as a smooth gradient (dark halo -> bloomed middle -> lighter outer -> white cap), never a dark-bright-dark sandwich. Also: the sim's "boost" screenshot (8.5 psi) was actually the OVERBOOST zone (threshold 8), so every gauge sheet lacked a real boost column. | The old segments had 54 x 5-degree slots (3-degree lit wedges, 2-degree gaps); widening the lit wedge alone ate the gap. The tube marker paints off-centre because lv_draw_arc's trig table quantises edges. Lightening the track outer toward white desaturated it into the cap ("too pale"); deepening it broke the gradient into a sandwich; the working rule is HSL lightness +0.20 keeping hue+saturation. | **Segments:** NEON_NSEG 54->45 (6-degree slots -> 4-degree lit wedges with the 2-degree gap exactly restored; 35% is limited by the integer count, so 33% is the closest), NEON_SEG_HALO_W 20 vs the 25 px body (was equal 25/25), NEON_SEG_BAND_DEPTH 49. **Tube:** four bands - NEON_TUBE_HALO_W 20, track halves NEON_TUBE_TRACK_HALF 16 (32 total, each < halo), outer band = neon_hsl_lighten(neon_lit(accent), NEON_TUBE_TRACK_LIGHT 0.20) (new RGB<->HSL helper), cap stays 6 px at NEON_R; marker NEON_TUBE_ZERO_DEG 3.0->2.25 plus NEON_TUBE_ZERO_CENTER +0.25 so the painted centroid lands on the run start; unlit track widened to the track+cap footprint. Sim: boost shot 8.5->5.0 psi. Web mirror and parity test updated (outer colour asserted to be the firmware HSL lighten, not a white-lift/deepen). | Host: parity + geom green; tube and segments 25 s stale-pixel audits 0 severe / 0 stale every round; mid->outer band distance ~107-140. NOT flashed - the user is reviewing the sim renders; re-run the dyno-cell cadence guard and a visual tear check before flashing, since the tube's bake/invalidation radii changed. |
| Neon peak tell-tale rework + invalidation tightening (2026-08-11, host-verified, not yet flashed) | The user's bench review: the tube's peak marker sat up to a full segment pitch off the actual measurement and did not cover the track's inner depth, flickered in/out as the run crossed it, and re-tinted in the live zone colour; both tube/segments stutter at the boost->overboost flip. | (1) The tube reused the segments' marker: a single arc snapped to the 6-degree grid (up to ~6 deg off the exact peak angle) at NEON_SEG_W=30 body width (missed the inner 6 px of the 55-deep unlit track) in the peak value's bloomed zone colour. (2) `peak_in_run` suppression toggled at segment granularity while the run tip moved continuously, so the marker popped in/out around the peak. (3) A genuine stale-pixel bug: the ring guard's corner-radius threshold (NEON_R minus band depth = 179 segments / 173 tube) sat ABOVE the baked halo tiles' AA fringe (~r=178 segments); a readout repaint whose right-edge corner landed just under 179 skipped the marker and repainted the background canvas over its fringe, stranding it black (tile-marker audit failed 2 severe). (4) Segments still invalidated the ring in 90-degree chunks (the tube's 30-degree knee was measured in the flip-deferral row but never ported) and both layouts padded the sector bbox by 14 px, though `lv_draw_arc_get_area` already includes the end-corner rays and the gradient mask overhangs only 4 px. | Tube: continuous marker at ap +/- NEON_TUBE_PEAK_DEG (3.0) at full NEON_TUBE_BAND_DEPTH, ALWAYS drawn while a peak exists (no in-run suppression -> no flicker), skipped only when it would overlap the white zero marker. Segments: the segment-quantised selection is verified correct (floor((ap-START)/PITCH), the same indexing the run's `boost_neon_lit_span` uses), now drawn at full depth via the three baked band A8 tiles recoloured flat (byte-identical to a lit segment's geometry; the full-depth live arc and the recoloured-tile blit both failed the byte-exact audit until the guard fix below), body-width arc fallback. Both layouts use the fixed dimmed vacuum inner-ring tone `scale_rgb(vacuum, NEON_HALO_DIM)` (`neon_peak_color`): a reference mark that never re-tints at zone thresholds, so `peak_color_flip` and `s_neon_peak_color_psi` were deleted. Ring guard lowered 3 px inside the band inner edge (176 segments / 170 tube) so every region that can touch the marker/run AA fringe runs the ring draw. Segments chunk step 90->30. Pad 14->7 (`NEON_INV_PAD`: 4 px mask overhang + ~2 px AA + 1 px margin). | Sim audits byte-clean (0 severe / 0 stale, 517 compares) on tube, segments, marquee and marquee-spin. Flip worst-cycle flush: tube 83161->73504 px (-11.6%), segments 103124->73303 px (-28.9% combined with the pad); flushed px/cycle 19111->17448 (tube, -8.7%) and 19334->18353 (segments, -5.1%); marquee unchanged. The tile-marker stale bug was caught by the audit, bisected to the guard, and the guard fix re-verified (2 severe -> 0). neon geom + web parity green; the web mirror draws no ring peak marker (only the PEAK text), so no mirror change. NOT flashed - the user is reviewing sim renders; before flashing, re-run the dyno-cell cadence guard and a visual tear check, since the tube's marker geometry and both layouts' invalidation bounds changed. |
| Neon marker/zero-marker review on glass (2026-08-11, flashed) | User's bench review of the flashed peak-marker build: (1) the tube's white ZERO marker extends past the track - it should be fully contained within it; (2) the arc never appears to extend past the max PSI marker - the linear sweep should max at 9.9-10 but the run stops at the marker's near edge, and the arc should be drawn OVER the marker; (3) the segments peak marker was extended beyond what was asked - it should be the width of the track; (4) on tube, make the max PSI marker the same width as the zero marker. | (1) The tube zero marker (baked AND live-redrawn) used NEON_TUBE_BAND_DEPTH (55, r 173-228) while the UNLIT TRACK is only NEON_R - NEON_TUBE_HALO_R + 1 = 36 deep (r 192-228): the marker bled 19 px past the track's inner edge into the black halo gap. (2) The tube peak marker was drawn AFTER the run, so it painted OVER the arc and hid everything beyond its near edge - the run seemed to stop at ~9.3 psi. Compounding it, the linear sweep (demoFastSweep) clamped at PSI_MAX = 9.6 while the dial maxes at 10, so the run never reached the dial end and the peak (a ratchet to the sweep max) sat right on the run tip. (3) The segments marker was extended to full NEON_SEG_BAND_DEPTH (49, halo included) in the prior row - the user only ever wanted the track width (NEON_SEG_W = 30). (4) The tube peak marker and zero marker used different widths (55 vs 55 - actually the same BAND_DEPTH, but both were the wrong width; the ask is that both equal the track width). | (1) New `NEON_TUBE_TRACK_W (NEON_R - NEON_TUBE_HALO_R + 1)` (36) is now the single source for the unlit track bake, the zero marker (baked + live), AND the tube peak marker - the zero marker is fully inside the track and the max marker is the same width. (2) The tube peak marker now draws BEFORE the run (the lit arc sweeps over it), clamped to [ARC_START, ARC_START+ARC_RANGE] so a peak at/over psiMax can never paint past the dial end; the invalidation clamps the same way. The linear sweep gained `FAST_SWEEP_MAX` 10.0 (waveform, clamp, and period all use it; organic demo waveform still clamps at PSI_MAX 9.6), mirrored in `tools/bench_fast_motion.py`. (3) Segments peak marker reverted to a single body-width arc at NEON_SEG_W (the track width); the full-depth tile-blit path was deleted. (4) Both tube markers now share NEON_TUBE_TRACK_W; the marker stays in the dimmed vacuum tone `neon_peak_color`, always-drawn (no flicker), skipped only when it would overlap the zero marker. | Sim audits byte-clean on tube, segments, marquee and marquee-spin (0 severe / 0 stale, 414 compares each); neon geom + web parity green. Firmware built and flashed; glass-verified: zero marker white extent r 193-227 (track 192-228, was 173-228), peak marker r 191-226 (track width) clamped at the dial end with nothing painted past math 315 (= 405 deg LVGL = psiMax), the run covers the marker at the sweep top (0 marker pixels past it), and the sweep peak now ratchets to 9.99-10.0 (was 9.6) at 60 renderFps / 0 teTimeouts. Re-run the dyno-cell cadence guard and a fresh visual tear check on glass before declaring the neon work done - the marker/zero geometry and both layouts' invalidation bounds changed. |
| Neon marker bench follow-up: zero marker restored, peak marker angular width halved (2026-08-12, flashed) | After the previous row's glass review, the user clarified two things: (1) the "keep the marker inside the track" request was about the PEAK/max marker ONLY - the white zero marker was shortened by mistake and must go back to its original full band depth; (2) the peak marker mid-track reads "a lot wider" than at the dial end: at psiMax the dial clamp cuts the +-3.0 deg marker in half to a 3-deg band, and that cut-off band is the "correct" width - mid-track the full 6 deg looked twice too wide. | (1) The previous row applied NEON_TUBE_TRACK_W (36) to the zero marker (baked AND live redraw) based on the misspoken request. (2) NEON_TUBE_PEAK_DEG 3.0 makes the marker 6 deg total; the dial-end clamp (hi = min(ap+DEG, ARC_END)) halves it to 3 deg there, so the same marker appeared as two different sizes depending on position. | (1) Zero marker (bake in build_neon + live redraw in draw_neon_live) back to NEON_TUBE_BAND_DEPTH (55, r 173-228) - a bright full-band landmark again; the web mirror already drew it at full depth, so firmware now matches the mirror again. NEON_TUBE_TRACK_W (36) remains the width for the unlit track bake and the TUBE PEAK marker only. (2) NEON_TUBE_PEAK_DEG 3.0 -> 1.5 (3 deg total): the marker is now the same size everywhere, equal to the dial-end look the user approved; at psiMax the clamp still halves it (1.5 deg visible), the same natural cut-off. Invalidation spans (update_neon) follow the constant automatically. | Sim audits byte-clean: tube/segments/marquee 0 severe / 0 stale (414 compares each). Sim pixel-verified hold state (psi 3, peak 6): zero marker white r 173.7-228.6 (full depth), peak marker 2.83 deg span (target 3) at r 192.0-227.3 (track width). Firmware built + flashed; glass-verified under the linear sweep (demoFastSweep, peak held at 10.0): zero-marker white reaches r 173.9 in every snapshot (full depth restored), peak marker at the dial end spans 1.8 deg (clamped 1.5 + AA) at r 191.6-227 (track width). The mid-track 3-deg marker is gesture-reset-only on glass, so it is sim-verified (same arc call, unclamped). The vacuum run's halo band is the same dim tone as the marker by design (scale_rgb(vacuum, NEON_HALO_DIM)). |

| Tube peak marker: angular width matched to the 0 marker, radial depth kept inside the track (2026-08-12, flashed, corrected ledger) | A mid-round misread sent the marker to the full 55 px band (r 173-228, the zero marker's depth) on the claim that "skinnier than the 0 marker" meant radial thinness. The user's follow-up was explicit: the peak marker must stay CONTAINED WITHIN the track (it must not bleed into the dark halo the way the 0 marker does), and "width" means the ANGULAR span - how many degrees it extends left/right of its centre line - which must equal the 0 marker's total angular width. | NEON_TUBE_PEAK_DEG had been cut to 1.5 (3 deg total) after an earlier bench round where the 6 deg mid-track marker looked twice as wide as the dial-end 3 deg cut-off; that left it at 2/3 of the 0 marker's 4.5 deg, which is exactly what read as "skinnier". The radial depth was momentarily set to NEON_TUBE_BAND_DEPTH (55) in the mid-round misread. | `NEON_TUBE_PEAK_DEG` 1.5 -> 2.25 (== NEON_TUBE_ZERO_DEG), so the two landmarks share the same total angular width (4.5 deg, both truncated to 4 deg by LVGL's integer angle mask - identical for both). `arc.width` back to NEON_TUBE_TRACK_W (36, r 192-228) so the marker stays fully inside the track; the zero marker keeps the full band. Draw-before-run order, dial clamp (cuts the band in half at psiMax - accepted), always-drawn (no flicker), dim vacuum ink, and the zero-overlap skip are unchanged. Bonus: the wider 2.25 span moved the marker's start edge past the readout dirty-box corner, so the 1-step AA seam that the full-depth variant introduced at (401,301) is GONE - the tube audit is byte-clean again (0 severe / 0 stale). | Sim: all three layouts + marquee spin 0 severe / 0 stale; geom + web parity green. Hold-state render (psi=3, peak=6): peak marker r 192.2-227.2 (track-contained) spanning 335.02..338.76 deg (3.75 deg painted from the same 4-deg truncated mask as the 0 marker). Firmware rebuilt and flashed to COM3; on glass under the linear sweep (peak 9.99 clamped at the dial end) the dim BLOODMOON marker spans r 191.6-226.5 (track band) over 42.2..44.8 deg - contained, and the angular half-width now equals the 0 marker's. | The peak marker's reference is the 0 marker: same ANGULAR half-width (NEON_TUBE_PEAK_DEG == NEON_TUBE_ZERO_DEG), but never the 0 marker's full radial depth - track width only. A mid-track tap-reset is the only way to see the full 4.5 deg on glass (no API resets the peak); the dial-end clamp halving it is the accepted cut-off. |

| Dyno Cell theme rework: 1.2x arc, Archivo Black readout, centred stack, cap hidden behind the 0 marker (2026-08-12, flashed + measured) | User-driven visual pass on the dyno-cell face: widen the arc, enlarge all text, drop the readout toward the panel centre, use a wider (non-skinny) readout font, give the readout->PSI gap the same whitespace as the zone->readout gap, and stop the arc's edge peeking past the 0 marker. | (1) ARC_WIDTH 45->54 (1.2x) grew the rounded-cap reach to ~(width/2)/center_r = 7.5 deg, so the cap poked ~0.4 deg past the 0 marker's far edge at the old 4.0/3.6 deg gaps (measured full-colour arc pixels to 232.7 deg vs marker edge 233.1). (2) Amazon Ember CdRC is a *condensed* face; even regenerated to 68 px it reads skinny. A 1.3x LVGL `transform_scale_x` widen was tried FIRST and failed the stale-pixel audit on 411/414 frames: LV_LAYER_TYPE_TRANSFORM scale interpolation leaves 1-step AA seams at glyph edges, so the transform approach is REJECTED, not weakened. (3) The readout is top-aligned in its slot (LVGL label), so ink sits above the slot centre; the old -22 offset left it high. (4) PSI/PEAK/DEMO were crammed ~7 px under the readout. | ARC_WIDTH 45->54 (shared by track, value arc, invalidation and zero notch - one define). Readout font -> Archivo Black 56 px (Google Fonts, `main/fonts/archivo_black_56.c`, digits ~30-34 px wide at 56 px); slot pitch 34->37 and slot width 40 for the wider advance; whole readout shifted left 9 px so the decimal sits 1/4 of the ones->decimal gap from centre (ones x=207, decimal x=240, screen centre 233). Vertical stack: readout -4, PSI +26->+55 (readout->PSI ink gap = zone->readout 46 px), PEAK/DEMO keep the original 28 px rhythm (83/111). ZERO_GAP_VAC/BOOST 3.6/4.0 -> 5.0 so the wider cap sits fully behind the 0 marker on both sides. Web mirror updated in lockstep (stroke 54, gaps 5.0, readout decimal at cx+8, PEAK/DEMO 83/111) and assets regenerated. | Sim: dyno-cell audit 0 stale / 0 severe; neon web parity + geom green. Pixel-verified: arc exactly 54 px at 12 o'clock; gaps 46/16/18; 0 arc-coloured pixels beyond the 0 marker in boost AND vacuum renders. Hardware: flashed COM3, 30 s dyno-cell demo cadence soak min 59 / median 62, teTimeouts 0, framesOverBudget 0, worstRenderUs ~15 ms. | Archivo Black is single-weight (400); source TTF is `main/fonts/ArchivoBlack-Regular.ttf`. Do not reintroduce `transform_scale_x` for glyph widening (AA-seam failure above). `main/fonts/AmazonEmberCdRC_Bd.ttf` was left untracked/unused after the switch. Any future readout font change must re-derive pitch/slot width from the generated advance and re-run the dyno-cell audit.
| Companion-app BLE GATT server: boot-loop on first hardware flash, then adv-payload and double-start faults (2026-08-23, flashed + measured) | First flash of the dual-role build (central + `boost_app_ble` peripheral) boot-looped: `Guru Meditation LoadProhibited` at `ble_hs_lock` via `ble_att_set_preferred_mtu` called from `boost_app_ble_init()` BEFORE the host was mounted; EXCVADDR 0x44 (NULL lock). After fixing ordering, a second panic: `ble_att_svr_find_by_uuid` NULL-uuid from `ble_gatts_start()` called a second time in the sync callback (the host's own `ble_hs_start` already calls it, ble_hs.c:695). Third fault: advertising never started, `adv fields failed: 4` (BLE_HS_EMSGSIZE) - flags(3) + complete 128-bit UUID(18) + full name(12) = 33 > 31 legacy adv bytes. | main.c called `boost_app_ble_init()` before the conditional host mount, and the central's init started the host task immediately, leaving no valid window for GATT registration. | Load-bearing ordering, now enforced: `boost_obd_ble_init()` MOUNTS (nimble_port_init, RAM-guarded, task start deferred) -> `boost_app_ble_init()` registers GATT + security config (legal only mounted-not-started; skipped safely if the mount was refused) -> `boost_obd_ble_host_start()` starts the task; `ble_gatts_start()` is NEVER called from app code (host does it pre-sync). Name moved to the scan response (`ble_gap_adv_rsp_set_fields`). `appBle` gates ADVERTISING, not registration, so the runtime toggle never restarts the host; if the host was never mounted at boot, `boost_app_ble_start()` performs mount->register->start on demand. Hardware result: clean boot, zero panics, advertising 160-250 ms, runtime toggle verified, cadence median 62/min 57 with adv+WiFi+display, per-theme fast-slew all >=60, internal free 71 kB largest 59 kB at mount. | The shared NimBLE host has exactly one valid bring-up order: mount -> register -> start. Any new GATT service or host-level config (MTU, security, store) MUST run between mount and `boost_obd_ble_host_start()`; never call `ble_gatts_start()` from app code; never call host APIs before a successful `boost_obd_ble_init()`. The adv payload budget is 31 bytes: 128-bit UUID + flags leaves no room for the name - scan response only. |
| Companion-app hardware acceptance + AP-join field repro (2026-08-23, on v0.8.1-rebased companion branch) | The user's v0.8.1 in-car failure mode ("can't connect to the AP") needed a bench repro. The Mac (Intel, itlwm/HeliPort Wi-Fi) associated with `BoostGauge-5ED5` and was granted a DHCP lease (board log: `DHCP server assigned IP ... 192.168.4.2`), but NO TCP/ICMP data flowed in either direction; an iPhone joining the same AP loaded the full dashboard immediately. Separately, HTTP p50 over STA measured 147 ms with BLE advertising ON vs 16.8 ms OFF (matches the 2026-07-26 spike prediction; the cost is now hardware-quantified on the dual-role build). A reported "graph drew the organic waveform while sweep was selected" was investigated: firmware verified running the constant slew at exactly 9.79 psi/s; the sparkline backfills from `GET /logs?limit=300`, so first load legitimately rendered pre-switch organic ring history. | The board's SoftAP data path is healthy; the Mac's failure is the itlwm/HeliPort userspace stack (association + DHCP work, the BSD interface never passes data frames) - a known OpenIntelWireless softAP weakness, NOT firmware. The mirror lag over the AP is the single-radio cost (STA+AP+BLE adv). | AP-join acceptance on this Mac is `manual`: join via HeliPort GUI with a static IP (192.168.4.2/24 gw 192.168.4.1) and verify from a PHONE (native stack) - CoreWLAN/networksetup see no interface and cannot join or diagnose. `tools/check_hardware_gates.py` ap-join gate documents this. Service-order fix for internet-while-on-AP: System Settings > Network > Set Service Order, Ethernet above Wi-Fi. The graph "desync" class: before reporting a waveform bug, check whether the sparkline is showing ring HISTORY spanning a waveform switch (`GET /logs` backfill) - sample live psi slew first (`/state` at 4 Hz, ~9.79 psi/s = sweep). |
| Physical-iPhone companion BLE E2E gate and GATT sizing/race fixes (2026-08-24, flashed + 3/3 hardware runs) | The Intel NUC8 Mac usually saw no gauge advertisements after its first CoreBluetooth scan session even though gauge serial showed continuous advertising and the iPhone discovered it immediately. A controller power cycle re-armed at most the next scan. Separately, the Mac harness could stop on the first arbitrary advertisement (the nearby JetKVM) before accepting the gauge. Once a physical iPhone reached the matrix, firmware failures included a 4 KiB NimBLE host stack overflow, response notifications attempted before Control subscription readiness, oversized full-state responses, Status read/notify contention, and an unbounded Log value. | Two independent layers were involved: the Mac Intel/CoreBluetooth stack was not a repeatable physical central, and the first-random-device callback was a real harness filter bug. On the device, the full request path consumed more stack than the prior host allocation; cached notification readiness survived at the wrong lifetime; the LAN `/state` and one-hour log shapes exceeded the bounded ATT contract; and the periodic Status notify could overlap a direct read. | `tools/check_ble_ios_e2e.sh` makes the Mac orchestrate a tethered physical iPhone through Xcode/XCTest, preserving the bond and running the complete request/read matrix three times. Firmware uses an 8 KiB NimBLE host stack and 6 KiB companion-driver stack; Control waits for live notify readiness, `GET /state` is a compact <=480-byte response, Status is bounded, the iOS client quiesces Status subscription around a forced read, and Log returns the latest eight `BGL1` samples. The accepted 3/3 artifacts are `/tmp/boost-gauge-ble-ios-e2e-20260824-191341-51420`; saved HTTP config reports `appBle:true`, serial showed advertising plus `control write: <N> B` request traffic. | Companion BLE acceptance is `bash tools/check_ble_ios_e2e.sh` on a paired tethered physical iPhone, with 3/3 required and the `.xcresult` artifacts retained. Before the run, HTTP must answer with `appBle:true` and serial must show advertising; during it, serial Control-write lines must prove firmware traffic. Do not reduce the 8 KiB host or 6 KiB companion-driver stacks, expand Control beyond 480 bytes, restore full HTTP state/full ring on ATT, allow Status notify/read races, uninstall the app, or erase the bond as routine setup without repeating the physical gate. Mac Intel CoreBluetooth is diagnostic-only on this host. An Android emulator is UI/build coverage only; Android hardware BLE acceptance requires a physical device. |
| Native companion reconnect, authoritative refresh, history, and theme-preview UX (2026-08-24) | Both native apps exposed Disconnect without a usable BLE link, required a fresh scan after reopening, and could render placeholder Status/Settings values until a manual refresh or tab round-trip. iOS BLE Status omitted the firmware field even though DeviceInfo carried it. Logs looked like unexplained isolated readings, while Themes showed bland rows without the configured face. Initial Android acceptance also saw no gauge while iPhone was connected, then returned 404 after pairing because relative app routes were sent unchanged over GATT. | Connection state and the selected peer were not consistently persisted/restored; page entry did not always replace drafts with authoritative responses; iOS did not fold DeviceInfo firmware into Status; and the log/theme views did not explain or visualize the data they already received. Android's first canonical WebView pass collapsed its relocated gauge to zero CSS height; the attempted raw-pixel repair double-scaled by the 1.5 display density. iOS Status depended too heavily on entry/notify events, and requesting all 18,000 log rows before publishing anything left the graph apparently empty. | iOS persists the peripheral UUID and reconnects through CoreBluetooth retrieval; Android persists address/name and reconnects its selected transport. Disconnect is conditional on an active/pending BLE link. Status refreshes authoritatively at 1 Hz and Settings reloads on entry/connection; iOS uses DeviceInfo as the BLE firmware fallback. Both apps use the canonical offline `web/app.js` 466×466 renderer for Themes and TPMS. Android measures the WebView, converts physical pixels to CSS pixels before drawing, keeps a square face, and removes the duplicate native tire row. iOS Logs publishes 300 HTTP samples promptly, then replaces them with the full 18,000-sample history; a BLE session uses the saved HTTP host when reachable and otherwise labels its bounded BGL1 window explicitly. | Never accept a packaged renderer from build evidence alone: install it, wait at least 10 seconds, leave/return to the tab, and inspect a screenshot for a nonblank, uncropped complete face. Keep renderer dimensions in CSS pixels, not Android physical pixels. Never block first paint on the one-hour log response; publish the recent window, then replace it with the full result and label scope/count. Evidence: iOS screenshots `/tmp/ios-themes-sim2.png`, `/tmp/ios-status-before.png`, `/tmp/ios-status-t3.png`, `/tmp/boost-ios-logs-populated.png`, `/tmp/ios-logs-full-wait.png`; Android physical screenshots `/tmp/android-themes-canonical-square-11s.png` and `/tmp/android-status-tpms-canonical-square-11s.png`. Android 32 tests/build passed and APK was physically installed; iOS unit/canvas tests passed and the signed app was physically installed. BLE matrices remain 3/3 at `/tmp/boost-gauge-ble-ios-e2e-20260824-204958-76137` and `/tmp/boost-gauge-ble-android-e2e-20260824-211407-81521`. |
| Companion-app BLE enrichment: full /themes + /state over Control, device-info IP, physical gate re-run 3/3 (2026-08-25, flashed) | BLE mode rendered a sparse companion UI: the Themes editor showed only id/name/style (no palette colors or theme-config fields), Status lacked tpms/sensors/display, and Logs graphed a flat 2-8 point line. Root cause: the firmware BLE surface was deliberately bounded — Control responses capped at 480 B, `/themes` GET returned id/name/style only, `/state` + Status char returned a compact shape, `/themes/config` PUT ignored `neonFont` and echoed `{"ok":true}`, and the Log characteristic was hard-capped at 8 samples (APP_LOG_MAX_SAMPLES) because the 16-bit ATT Read-Blob offset cannot address past 64 KB. The full one-hour ring was only ever served over HTTP `/logs`. | The prior bounded-ATT design traded fidelity for the 480-byte Control cap; the companion apps consumed the same JSON shapes over HTTP and BLE, so the sparsity was a firmware-side contract gap, not an app bug. The Status notify/read contention on iOS (read starved by the 1 Hz full-state notification stream) added a client-side constraint. | Firmware: `APP_BLE_CTRL_RESP_MAX 4096u` (replaces the 480-byte cap); the Control route handler heap-allocates its response buffer; `app_themes_json` emits the full HTTP `/themes` mirror (all 8 palette roles, customized, every theme-config field incl. neonFont); `app_status_json` emits the full `/state` mirror (tpms/sensors/display/obd/epochMs/firmwareVersion); `route_state` uses it; `/themes/config` PUT parses `neonFont` and echoes the full themes payload; fragment send (`app_notify_fragmented`, chunk = MTU-3) already handled >MTU responses; Status char keeps the full state at 1 Hz (subscriber-gated); device-info JSON gains the STA `ip` so BLE-only clients can derive the HTTP host and pull the full one-hour ring (`boost_app_ble_set_sta_ip()`, called from `IP_EVENT_STA_GOT_IP`). iOS: BleTransport reassembles fragmented Control responses, does NOT subscribe to the Status char (live state = 1 Hz Control `/state` poll, mirroring HTTP), `readDeviceInfo` parses `ip`, and the Logs view builds an HTTP history transport from that IP to fetch the full 18,000-sample ring. Android: mirrors the no-status-subscription + `/state` poll design; `HardwareBleE2ETest` full matrix **3/3 PASSED** on the physical device (2026-08-25) after a one-time `svc bluetooth` toggle cleared a stale link-layer state that produced `GATT error 133` connection-establishment failures (the board saw no connect attempt, iPhone passed 3/3 in the same window). | Hardware: firmware flashed to the bench board; iOS `HardwareBleE2ETests` on a physical iPhone passed the full BLE matrix 3/3 (12.6-18.5 s each, 0 failures) asserting tpms.wheels==4, sensors/display presence, all 8 palette colors, neonFont, vaultVignette, pixelShiftSec — plus a Themes-editor-over-BLE UI check that expands Dyno Cell and finds the vacuum palette color well. Android `HardwareBleE2ETest` ran FAILED once pre-fix (link dropped on Status read/notify contention, the same class the iOS fix removes); post-fix compile/unit tests pass, device E2E must be re-run when the phone is reconnected. Board survived two clean serial-watched boots past the 60 s mark with no panic/watchdog/brownout. Final hardware verification (2026-08-25): iOS `HardwareBleE2ETests` **5/5 PASS on a physical iPhone** — matrix incl. `readDeviceInfoIP` (device-info carries `ip`) plus the Themes-editor-over-BLE and Logs-full-hour (`Full HTTP history · N samples`) UI checks; Android `HardwareBleE2ETest` **3/3 PASS** on the physical device (a one-time `svc bluetooth` toggle cleared a stale link-layer `GATT error 133`; board serial saw no connect attempt during those failures). Two firmware bugs found and fixed en route: `boost_app_ble_init()` ran AFTER the STA GOT_IP setter and its NULL rebuild clobbered the stored ip (now persisted in `s_ble_sta_ip` so any rebuild retains it), and the device-info snprintf format was missing the closing quote after the ip (`..."ip":"192.168.50.102}` — invalid JSON, iOS parse failed; now built as one `,"ip":"%s"` part). The Logs full-hour fetch also needed the `/logs` perf fix (see the row above) and a detached/retry history task so view-lifetime cancellation can't kill the fetch. | Control responses may exceed 480 B (now 4096, fragmented; clients reassemble end-to-end). Any further expansion still requires re-running the physical iOS BLE gate 3/3 (`bash tools/check_ble_ios_e2e.sh`). The iOS BLE live-state path is a 1 Hz Control `/state` poll, NOT the Status notification stream (subscription removed to end the read/notify contention; Status remains as a legacy broadcast). BLE Log stays an 8-sample diagnostic window by ATT design — the one-hour ring is HTTP-only; a BLE-only client needs the device-info `ip` to build the HTTP host. Never restore the 480-byte cap or the compact `/themes`/`/state` shapes without a companion-app UI acceptance.
| HTTP `/logs` full-ring response: per-sample chunks were 16 s for ~3.7 k samples (2026-08-25, flashed + measured) | The companion Logs graph pulls the full one-hour ring over HTTP (`/logs?limit=18000`). On hardware the response was catastrophically slow — 16.02 s for a 253 KB / 3,706-sample response (≈ 4.3 ms/sample), extrapolating to ~78 s for a full 18,000-sample ring — which made the BLE-mode full-history fetch time out/cancel intermittently and the Logs tab visibly stall. Root cause: `logs_get` emitted **one `httpd_resp_sendstr_chunk` per sample** (18,000 separate framed HTTP sends). | `boost_model_copy_logs` copies under the ring mutex then the handler serialized row-by-row. | `logs_get` now builds the whole `{"samples":[...]}` body into a PSRAM heap buffer (cap = n×128+32) and sends it with a single `httpd_resp_send`; if the buffer alloc fails it falls back to the old per-row chunk path (correct, slow). | Host: `curl /logs?limit=18000` on the bench board: **16.02 s → 0.150 s** (single response, valid JSON, ring samples intact). Serial boot clean, no errors. This is a transfer-encoding change (chunked → Content-Length); URLSession and curl both consume it. | Never reintroduce per-sample HTTP chunks for `/logs` (or any bulk endpoint): a full-ring response must be one buffered body. The 18,000-sample ring response is ~1.15 MB; keep the PSRAM allocation and the chunked fallback.
| Companion UI declutter + BLE-only transport UX + full-hour logs on Android over BLE (2026-08-25, both apps sim/emulator-verified) | User round: (1) Status/Dashboard still showed a redundant Boost/TPMS page switcher though both render on one page; (2) OBD2 card said "Enable tpmsBle" even when the setting was already on (no adapter present); (3) iOS Themes preview WebView leaked the web dashboard's page toggle on scroll and could scroll; (4) cramped theme-option spacing; (5) non-editable Face/Track/Text/Muted palette rows were noise; (6) 8 color dots per theme row vs the web UI's few; (7) iOS Logs graph stroked 18k points into ~400 px → the stroke filled the min-max envelope as a solid "ocean" block, every sample was listed below (18k rows, unusable), and labels said "HTTP history" while the user wants a Bluetooth-only app (HTTP config UI removed; the invisible LAN full-history fetch stays). Android additionally plotted only `takeLast(300)`. | iOS GaugeMirrorWebView's crop CSS let `.gauge-wrap` children other than `.gauge-device` render (the page toggle lived there); the chart had no per-pixel downsampling; Android's `GaugeApi.getLogs` over BLE only read the 8-sample BGL1 characteristic, so BLE hardware users would still get an 8-point graph. | iOS: crop hides `.gauge-wrap > *` except `.gauge-device`; LogPressureChart downsamples to per-column min/max with a short envelope smooth (pixel-verified line, not a block); page picker/`setPage` removed; OBD message conditional on persisted `tpmsBle`; zone-only palette (3 dots, editable pickers only); Settings is BLE-only (HTTP picker/host field removed; AppSession internal host machinery kept for the invisible fetch). Android: page tile removed; OBD message conditional; ColorSwatches → 3 zone colors; spacing +12 dp; HistoryGraph plots the whole loaded ring downsampled per pixel column; sample list removed; labels de-HTTPed; Settings BLE-only. Android `GaugeApi.getLogs` on BLE now reads device-info `ip` and pulls the full ring over HTTP invisibly, silently falling back to the BGL1 window with no LAN (BleGaugeTransport gained a default `readDeviceInfo`). | iOS: 57 unit tests + 3 sim acceptance tests pass; screenshots 01-05 (no toggle, Zone colors only, 3 dots, line graph with empty interior, no sample list/no HTTP strings). Android: compileDebugKotlin + testDebugUnitTest green; emulator screenshots 01-05 (no Page tile, both OBD branches, BLE-only Settings, 3 dots, line graph max 19.4% horizontal coverage). The Android BLE full-ring path is unit-compile-verified only — NOT yet hardware-verified (needs a phone run). | The theme previews are OFFLINE (bundled web assets; loadHTMLString / WebViewAssetLoader style) — they must keep working with no network, that is the in-car contract. Do not reintroduce per-sample chart points without per-column downsampling (measured fill failure). Do not reintroduce HTTP transport UI; HTTP remains internal-only plumbing for the LAN full-history fetch. Re-run the physical BLE E2Es (iOS HardwareBleE2ETests, Android HardwareBleE2ETest) after these UI changes before release.
| Companion round 3: circular bezel preview, timezone-only clock sync, settings sub-pages, native Android TPMS cards, iOS 26 tab-bar clearance (2026-08-25, sim/emulator + hardware-verified firmware) | User round: theme previews rendered as black squares (ugly in light mode; black-face themes blended into the page), the preview circle was clipped top/bottom with a harsh light-mode shadow, clock sync sent the phone epoch when the DS3231 RTC must stay the time authority, flat Settings pages had outgrown one level, Android still drew TPMS as the drivetrain PNG, and the Logs export button wrapped three lines. Separately, on iOS 26 the floating tab bar rode over list bottoms. | GaugeMirrorWebView was framed as a square; the first bezel attempt put `aspectRatio` on a ZStack containing a WKWebView (ambiguous sizing → vertical clipping) plus an offset shadow that reads harsh on light pages; `/time` required `epochMs`; lists under the iOS 26 floating tab bar lacked bottom scroll clearance. | Preview: `aspectRatio` directly on the WebView, `.clipShape(Circle())`, concentric bezel strokes in `.background` (8 px #0c0e12 pod ring + hairline), no offset shadow, generous row padding. Firmware: `/time` accepts a timezone-only body (`{"timezoneOffsetMinutes","timezoneTz"}` without `epochMs`) via new `boost_model_set_timezone()` — config+state update only, RTC never touched; full-epoch form unchanged for the web UI (both hardware-verified 200/400). Apps: sync buttons send timezone only (+ curated POSIX TZ dropdowns with Custom); iOS Settings reorganized into sub-pages with sensor data moved to Calibrate (mirroring Android); Android TPMS = native 2×2 tire capsules (valid/low/invalid states); single-line Export CSV; both apps' scrolling pages get `.contentMargins(.bottom)` clearance. Views migrated `NavigationView`→`NavigationStack`, deployment target 15.0→17.0 (contentMargins; devices run iOS 26). | Firmware: tz-only POST 200 (state reflects zone), epoch POST 200, missing-tz 400 on the bench board. iOS: 61 unit tests + 8/8 SimAcceptanceUITests pass — incl. new `testThemesListScrollsClearOfFloatingTabBar` (last row scrolls above the bar, frame-intersection assert) and big-digit bezel screenshot test; Gemini visual QA confirmed the circular bezel renders correctly light+dark after two FAIL rounds caught the clipping and shadow. Android: 42 unit tests green; emulator screenshots show TPMS capsules (valid/amber/invalid), one-line Export CSV, sub-page menu + timezone dropdown. Android's flagged "firmware contract risk" is stale — it read the release checkout's boost_web.c; the companion repo has the change and the flashed board verifies it. | The gauge preview is a CIRCLE with the web `.gauge-device` bezel — never a bare black square, and never sized via aspectRatio on a ZStack wrapping a WKWebView. The app NEVER sends phone epoch to `/time`; timezone-only is the only app-side sync (RTC keeps time). Lazy Lists materialize off-screen rows late: UITests must swipe until an element EXISTS before asserting hittability. Watch-all-wheels when asserting rotating low-pressure states. Re-run physical BLE E2Es before release.
| Android companion round 6: transport remnant cleanup + BLE reconnect + foreground service (2026-08-26, emulator-5554 simBle + host: 66 unit tests green, compileDebugKotlin 15 executed + testDebugUnitTest 23 executed, 3 Connection screenshots to /tmp/boostgauge-shots/android-round6-{live,disconnected,reconnecting}.png, Gemini QA PASS) | (1) Stale HTTP transport auto-connected at startup to 192.168.4.1 while scanning BLE, surfacing "HTTP request failed to connect" banner; (2) BLE gave up after 5 retries ("disconnected after 5 retries") and never retried; serial showed repeated "phone disconnected (reason 531)" HCI 0x13 REMOTE USER TERMINATED — phone closed link, not gauge — combined with 5-attempt/~5s ladder, background suspension stalled GATT and app tore link down; no foreground service | (1) TransportController.restore fell back to HTTP when BLE blank and SettingsStore default was HTTP 192.168.4.1 SoftAP, HttpTransport fallback hardcoded same address; (2) BleTransport RETRY_DELAYS_MS 0,200,800,1500,2500 then gave up, no indefinite reconnect, and no foreground service so screen-off suspended GATT traffic through the window | (1) Bluetooth-first: SettingsStore default BLE empty, TransportController never restores HTTP, migrates persisted HTTP→BLE empty and persists, HttpTransport empty host now throws, HTTP banners never surface over BLE; (2) GaugeRepository exponential backoff 1→2→5→10→30 cap 60s indefinite, "Reconnecting… (attempt N)" while retrying, Disconnected only pre-first-connection, plus foreground service (foregroundServiceType connectedDevice, POST_NOTIFICATIONS for API 33+, started on BLE connect, stopped on explicit disconnect), per-request 5-attempt ladder retained as guard; iOS parity noted: iOS caps at single reconnect at launch (reconnectSavedBLE) plus no auto-retry on link loss, Android now diverges to indefinite per explicit FIX, documented here | Bluetooth-first: HTTP never the active transport, 192.168.4.1 not user-visible; BLE reconnect is indefinite with backoff 1/2/5/10/30/60s and attempt UI, foreground service holds GATT while connected, HTTP banner never surfaces over BLE; re-verify with /tmp/boostgauge-shots and unit tests for migration/backoff, note iOS divergence (single attempt vs indefinite) |
| Companion BLE hardening round: BLE /logs + /network routes, CCCD resubscribe recovery, OBD-scan coex gate, Android stale-bond recovery, theme-preview reveal fix, per-call BLE timeouts (2026-08-28, flashed + hardware-verified on iOS + Android) | Companion round: (1) Logs page empty then "no samples" — the BLE Control /logs route returned only `{"count":N}`; first fix attempt (verbose 42-pt window) aliased the 9.789 psi/s sweep into staircase pulses; a second attempt (APP_BLE_CTRL_RESP_MAX 8192 + a 4 KB stack buffer in the async driver-task handler) caused a boot-loop stack overflow and, earlier, a LoadProhibited panic at host-sync from doubled 8 KB control mallocs under Wi-Fi+LVGL DMA pressure; (2) Settings showed a recurring "device not found"/not-in-range toast and Wi-Fi status never reflected the real STA state because GET/PUT/DELETE /network had no BLE Control routes; (3) theme preview froze on the previous face after selecting a new theme; (4) after any board reboot, iOS Logs intermittently failed with "The device did not respond" — firmware serial instrumentation proved the request ARRIVED and the response was built (3.4 KB in ~5 ms) and fragmented, but iOS never received it; (5) Android could never reconnect after firmware reflashes: board logged `encryption changed status 13` (PIN/KEY_MISSING) every attempt — the phone kept encrypting with an LTK the board lost across reflashes; (6) enabling the OBD2 BLE link re-introduced intermittent Logs timeouts; (7) switching log windows took 10–30 s (BLE 10 s timeout × retry cascade re-sending the same request). | (1) The /logs stub predated real data; (2) the Wi-Fi page was designed HTTP-first; (3) GaugeMirrorWebView's reveal gate bumped renderToken on every same-theme updateUIView pass and its 40×50 ms poll + +400/+1200 ms rescue re-renders only ran at page finish; (4) a board reboot resets the firmware's RAM CCCD state while CoreBluetooth keeps its subscription "active" and never re-issues setNotifyValue on auto-reconnect — responses silently vanished; (5) Android's stack caches the stale bond keys through BT toggles (dumpsys shows no bond yet encryption is attempted with the dead LTK), and attemptBond() skipped createBond when bondState read BONDED mid-churn; (6) the OBD central's 3 s active scan bursts starved the peripheral notification path mid-fragment; (7) send() armed a 10 s per-attempt timeout with a 4-step retry ladder for a firmware route that answers in <10 ms. | Firmware (`boost_app_ble.c`): /logs returns a bounded compact window `{"tMs","psi"}` (~22 B/sample) decimated EVENLY across the requested ?limit= (128 pts at cap/32; verbose was 42 at cap/96 — 42-pt point-sampling undersampled the 60-triangle 5 m sweep at 0.7 pts/triangle and aliased); GET /logs moved OFF the NimBLE host task to the driver task (APP_EV_LOGS) with a HEAP body (a 4 KB stack buffer there boot-looped); GET/PUT/DELETE /network + GET /network/scan + POST /network/reconnect added mirroring the HTTP shapes (scan async on the driver task via APP_EV_SCAN); APP_BLE_CTRL_RESP_MAX stays 4096 (8192 panicked — internal DMA/heap pressure with Wi-Fi+LVGL). OBD central (`boost_obd_ble.c`): the scan-retry loop postpones new scan bursts while `boost_app_ble_connected()` (re-queues every 3 s) — scan bursts were eating peripheral notifications mid-fragment; a stored-peer direct connect and a real scan hit still go through immediately, so the in-car adapter link is unaffected. iOS: `BleTransport.send()` gained per-call `timeout:maxRetries:` (all legacy call sites keep 10 s/4 retries; /logs uses 20 s/1) and re-subscribes Control notifications on EVERY write/timeout failure even with retries disabled (the CCCD recovery — idempotent); LogsViewModel publishes cached samples for the target window BEFORE the fetch (stale-while-revalidate) so chip switches repaint instantly; GaugeMirrorWebView takes an explicit `themeID` change signal, keys reveal gating on the REQUESTED key (not revealedKey), and re-arms the +400/+1200 ms rescue re-renders on every theme switch. Android: `BleTransport.connect()` verifies the encrypted link before the CCCD write and on insufficiency/failure removes the stale bond (reflection removeBond), re-bonds fresh, and retries the CCCD write exactly once (BondOperations seam, unit-tested). | Hardware: three consecutive LogsWindowsHardwareUITests passes on a physical iPhone over pure BLE cycling 5m→1m→15m→5m with `Last X · 128 samples` each and the link Connected throughout — first with OBD off, then 2/2 and a third at full speed with OBD BLE enabled; firmware serial shows every /logs built in 3.5–5 ms; ThemeCycleHardwareUITests cycled all five themes over BLE on the board (preview label updated per theme, no reboot, no disconnect); LogsHardwareUITests `Last 5 minutes · 128 samples` + still connected; WifiScanHardwareUITests scan rows over BLE; Android stale-bond fix verified on the Pixel: removeBond → fresh pairing → `encryption changed status 0` + continuous 1 Hz state writes ≥60 s, 92/92 unit tests; host suite 11/11 throughout. | APP_BLE_CTRL_RESP_MAX is 4096 — never raise it without re-verifying Wi-Fi+LVGL DMA pressure (8192 panicked twice, two different signatures). Any blocking route (logs build, Wi-Fi scan, calibration, time) runs on the driver task via an APP_EV_* event with HEAP buffers, never inline on the NimBLE host and never on the driver stack. iOS recovers a rebooted board's lost CCCD only via the resubscribe-on-failure path: the first request after a board reboot eats one timeout (~20 s on /logs) — do not remove the resubscribe. Android requires the stale-bond removeBond/re-bond recovery; never "simplify" connect() back to pre-gatt bonding only. OBD scan bursts defer while a companion client is connected; if in-car logs still stall with a live adapter, gate is scan-only by design — do not extend the gate to established OBD links without measurement. BLE logs stay a bounded 128-point compact window (staircase-free at ~2 pts/triangle; finer needs binary paging, not bigger JSON). |
| Over-engineering cleanup round 2 (2026-08-28): ~1,300 lines of duplicated JSON, dead broadcast, stale docs and per-platform model/serializer drift removed | A full-tree ponytail audit (second after 2026-08-11) found: the HTTP and BLE transports each hand-built the same six JSON shapes ("mirror byte-for-byte" comments admitted the design); the BLE Status characteristic still broadcast at 1 Hz although both companion apps had moved to Control /state polling and the iOS transport refused to subscribe; the ISO-TP parser shipped in the image with zero firmware callers; 36 MB of `tools/ble_central_test/.build` object files were committed; `web/verification.md` described v0.3.0 20 Hz behavior and was *embedded in the shipping binary* by `embed_web.py`; the three copies of the timezone table had already drifted (web shipped `AEST10AEDT` for Sydney = POSIX UTC-10, both apps had the correct `AEST-10AEDT`); apps decoded ~46 never-read model fields per state frame and SimBleTransport shipped in release binaries. | Copy-synced parity cannot survive three surfaces (HTTP, BLE Control, two companion apps) touching one API; broadcast with no subscriber is pure ATT traffic; `.md` inside `web/` is an *asset*. The tz sign is POSIX west-positive: `time.tzset()` A/B on 2026 dates: `AEST-10AEDT` Jan 10:00/Jul 11:00 (correct), `AEST10AEDT` 14:00/15:00 (UTC-10). | **Firmware:** new `main/boost_json.c/.h` owns every JSON shape (state/config/themes/calibration/network/tpms/escape); boost_web.c and boost_app_ble.c lost ~600 duplicated lines and their local copies; BLE Status characteristic is now READ-only (notify broadcast, `s_status_subscribed`, timer tick and `ensureStatusNotify` plumbing on iOS deleted; Android `statusFramer`/`handleStatusNotify` deleted; `ble_gauge_sim` Status char redefined read + doc table updated); ISO-TP parser and its test case deleted (zero firmware callers; multi-frame stays out until a real DID needs it - git has the code); five zero-caller functions deleted (`boost_brightness_toggle_max_min`, `boost_display_te`, `boost_display_region_dbuf`, `boost_tpms_poll`, `boost_tpms_mock_get_scenario`); `boost_sample_t.map_nominal_kpa` removed (written, never read); six internal-only exports made static; one shared `boost_brightness_clamp_percent()` replaced two copies; `boost_network_reconnect` `cfg={0}` for the now-inlinable init path. **Companions:** Android `SettingsViewModel` seven save() copies folded into one helper; iOS `ThemesViewModel` three PUT copies folded; both models dropped ~46 zero-read fields (13-field Display block, obd tail, apIp/hasPassword/auth); SimBleTransport moved debug-only on both platforms (Kotlin: `src/debug` + `DebugHooks` ServiceLoader seam, verified absent from release APK dex; Swift: `#if DEBUG`); MainActivity screenshot fixture untouched (18 L, flagged low). **Web:** `web/tz.json` is now the canonical POSIX table (signs corrected, southern-hemisphere entries fixed against tzset() ground truth); app.js 41-line literal replaced with a fetch + re-seed; `web/verification.md` deleted (stale, embedded, unreferenced); `embed_web.py` learned `.json`. **Repo:** 75 committed `.build` files (36 MB) untracked + `.build/` ignored; `tools/check_neon_hw.py` (136 L, referenced nowhere) deleted; tests re-pointed at boost_json.c. | Host-only: ESP-IDF 5.5.1 build green (app 2,647,712 -> 2,644,656 B, zero warnings), sim rebuilt (tpms_protocol + neon_geom + QR harness green), 11/11 `tools/test_suite.py`, node neon web parity green, `xcodebuild` Release + Debug-for-testing green, 92-test iOS suite green except two Settings timezone tests PROVEN failing identically at HEAD 216e8cd in a throwaway worktree (pre-existing, not caused here), Android `assembleDebug`/`assembleRelease` + both unit suites green with `--rerun-tasks`, release APK dex verified free of SimBleTransport/DebugHooksImpl. Board NOT reflashed; BLE Status change is a GATT-surface change. | Before any release flash: board OTA + physical iOS BLE gate 3/3 (the Status char lost its Notify flag - a bonded phone must reconnect clean, and `readStatus(forceRead:true)` in the E2E matrix must still answer via Control /state), `check_display_cadence.py` 30 s soak (display path untouched but firmware reflowed), and one browser check that the timezone dropdown populates from /tz.json and Sydney shows +10 not -10. Guards: new JSON shape goes in boost_json.c ONLY (both transports import; the byte-for-byte comments are history); `web/` contents ship in the binary - never drop documentation there; companion apps never re-add a second timezone literal (generate from web/tz.json); no Notify flag without a consumer that survives the physical matrix; the tz sign convention is POSIX (west-positive) and web/tz.json is the single source. |
| OBD2 BLE toggle on the physical panel (two-finger overlay) did not survive a reboot | Toggling the OBD2 link ON from the panel Connections page worked live (central started, adapter connected) but after a reboot the link was off again. The companion/App toggle looked equally broken only because both switches share the overlay page and get flipped together. | `boost_page.c:qr_toggle_apply_cb` (the deferred one-shot that exists because NimBLE side effects stalled the LVGL task) called `boost_obd_set_enabled()` directly — the RAM gate only. Every other surface persists first: web + BLE `PUT /themes/config` call `boost_theme_set_tpms_ble()` (NVS `tpms_ble`) then the gate; main.c resumes from the theme store at boot. The overlay path was the single missing writer (v0.9.2 shipped with it; `appBle` always persisted via `boost_app_ble_set_enabled` -> NVS `boost/app_ble` and was verified healthy on all three surfaces). | `qr_toggle_apply_cb` now calls `boost_theme_set_tpms_ble(on)` before `boost_obd_set_enabled(on)`, matching the routes' order. `sim --qr-test` asserts the regression both ways: an unchecked tap must leave the store false, and a CHECKED tap (seeded `g_sim_obd_state=true` + re-shown overlay) must land true in `boost_theme_tpms_ble()` AND the live link; A/B verified (fails against the pre-fix callback, passes against the fix). | Panel overlay toggles must go through the same persisting setters the web/BLE routes use (`appBle` -> `boost_app_ble_set_enabled`; OBD2 -> `boost_theme_set_tpms_ble` + `boost_obd_set_enabled` pair) — a bare `boost_obd_set_enabled()` write is RAM-only by design. Re-check `--qr-test` green before any release; re-verify on the board (flash + reboot with OBD2 ON from the panel). |
| OBD2 /state froze valid=true/ageMs=0 after a runtime disable; companion TPMS cards blanked stale data (2026-08-28, host-verified) | Toggling the OBD2 link OFF from the panel while connected: the iOS Status card kept a green "link" with frozen RPM/Coolant/Battery and Age `0h 00m 00s` forever, while its TPMS card went fully `--.-` even though the gauge's own TPMS page correctly kept values + amber-stale. | `boost_obd_set_enabled(false)` publishes once, but the STOP event is async so `boost_obd_ble_state()` can still read READY, and `s_last_reply_ms` is never cleared — `age = now - elm_last ≈ 0` → `valid=true` frozen in the model; the poll loop then parked on `if (!s_enabled) continue` and never republished. The apps keyed both cards solely on `wheel.valid`/`obd.valid`; the web mirror and the physical face use the aggregate `tpms.status==1` (STALE) to keep the last psi in amber. | `publish_state()` now gates liveness on `s_enabled && bst == BOOST_OBD_BLE_READY` (age 0 + valid false otherwise), and the disabled park path republishes every 200 ms so the async-STOP race self-heals. iOS `StatusView.tireCapsule` and Android `TireCapsule` mirror the web contract: `status==1` → retained psi in amber (#FFB020; Android gained `BoostColors.amber` because `warning` is #FF9500), `--.-` only for never-received. | Companion stale rendering must follow the web/gauge contract (aggregate `tpms.status`, never per-wheel `valid` alone); `/state obd.valid` is only true while the link is READY and enabled — never restore reply-time-only liveness, and keep the parked-loop republish or the disable transition freezes again.
| OBD2 cold-start pairing took 1-3 min: miss-then-back-off against an adapter that boots with the ignition (2026-08-28, host-reviewed, hardware re-test pending) | Driver starts the car, waits 1-2 min, no adapter link; it connects "eventually while driving". | The ELM and gauge power up together; the single initial 5 s directed connect usually misses the adapter's advertising window, then the 2026-08-15 exponential backoff (10→120 s) spaces scan bursts at ~8/18/41/84/167 s — each miss doubles the wait. With the phone app connected the 2026-08-28 deferral froze *all* retries (the stored-peer connect was never supposed to be gated, but CONNECT_FAIL fell into the scan-gated path), so pairing waited for the phone to drop. | Startup fast-retry window: for 60 s after `OBD_EV_START`/enable, a stored peer retries a **directed connect** every 2 s (`OBD_STARTUP_FAST_RETRY_MS`) instead of growing the scan backoff; cleared on any connect or window expiry. Directed connects are targeted and passive (no scan-request spam), and the 2026-08-28 gate explicitly never applied to stored-peer connects — the active-scan deferral and the 10→120 s absent-peer backoff are untouched. | Adapter-absent steady state must keep the 2026-08-15 cadence (no fast retries after the window, no fast retries without a stored peer); re-run the 2026-08-15 web-latency soak (BLE on, adapter absent, fresh boot: p95 ≤ ~150 ms, 0 timeouts) and the 2026-08-28 iOS /logs gate with the adapter present before release.
| BLE `/sensors/supply` PUT ran inline on the NimBLE host task; NVS commit wedged the link and a first fix boot-looped the board (2026-08-31, flashed + web-verified) | User: saving MAP supply from the iOS app did nothing (no toast), the web UI change "had not taken effect", and BLE flaked — status page stalled until an app restart; later the board boot-looped outright with `***ERROR*** A stack overflow in task boost_app_ble`. | The route added 2026-08-30 (`route_supply_put` in `s_routes[]`) executed ON the NimBLE host task: `boost_sensors_set_supply_volts()` does an NVS blob write + commit (flash stall) plus calibration recompute — exactly the blocking class the 2026-08-28 guard reserves for the driver task. The stalled host delayed notification fragments past the phone's response window; the iOS transport timed out and (after repeated failures) the session wedged. The first refactor put `char body[APP_BLE_CTRL_RESP_MAX + 64]` (4,160 B) on the 6,144 B driver-task stack — instant overflow boot-loop, the identical failure the 2026-08-28 /logs row documented. Web "not taking effect" was the board dying mid-save, not stale assets (decompressed `app.js` verified current; browser E2E save verified green after the fix). | Supply PUT now dispatches like calibrate/logs/scan: the Control access callback dumps the request body to a heap string, queues `APP_EV_SUPPLY`, and returns; the driver task parses it, runs `route_supply_put` into a HEAP `malloc(APP_BLE_CTRL_RESP_MAX)` body (stack buffers forbidden there), enqueues the fragmented response, and frees both. The route-table entry was removed and replaced with a comment marking the route as event-dispatched — an inline entry is how the bug shipped in the first place. | Flash + serial: clean boot, no overflow lines, `host synced`, advertising, `HTTP API ready`; host suite 11/11. Browser E2E over HTTP: edit 5.10 → debounced PUT → `calStatus` = "MAP supply 5.10 V saved" → board value confirmed 5.1 → restored 5.23 (HTTP 200). BLE phone-path (iOS + Android supply save over Control) still to be exercised on the phone; the Mac cannot act as central here (itlwm-era Intel radio, RSSI -100, never discovers the board — diagnostic-only per the 2026-08-24 row). Sim render strips for the arc-width question (54/40/16 px) produced at /tmp/arcwidth (throwaway; ARC_WIDTH restored, `git diff` clean); at 16 px the 5.0° zero gap shows a ~1° sliver (gap constants are tuned to the 54 px cap reach) — a look change, not yet a user decision. | ANY route that touches NVS/flash/I2C/multi-hundred-ms work MUST go through an APP_EV_* driver-task event with HEAP buffers — including supply PUT; never add a blocking handler to `s_routes[]`, and never size a driver-task response buffer on the stack (two independent boot-loops, same root cause). The physical iOS BLE E2E gate (3/3) must be re-run before release since the Control surface changed.
| iOS Calibration Save supply button produced zero BLE traffic; toast invisible behind keyboard; no tap-outside keyboard dismissal (2026-08-31, flashed + hardware-verified) | Tapping "Save supply voltage" on the iPhone did nothing: no toast, no state change, and the serial capture showed ZERO Control writes per tap (only the ~0.6 s calibration poll). The keyboard could not be dismissed either (decimal pad, no return key), and once a toast path existed it was invisible because the keyboard window covers the bottom of the screen where toasts render. | This round's keyboard-dismissal "improvements" on CalibrationView (`.scrollDismissesKeyboard(.immediately)` + a Form-level tap gesture + keyboard-notification observers) intercepted the Save button's tap. SwiftUI gesture modifiers compete in the gesture arena and win over Button taps; the plain-Form Settings page (identical field+button pattern, no machinery) always worked — the user's observation that the pattern was already proven was the decisive evidence. The first repair attempt kept a `simultaneousGesture` variant and STILL ate taps; only full removal of every gesture/notification helper restored the button. Toast invisibility was a z-order issue (keyboard window vs `.alert+1` toast window at screen bottom); the missing dismissal was just no affordance on `.decimalPad`. | CalibrationView now matches the proven Settings pattern exactly: all SwiftUI gesture/dismissal machinery deleted; keyboard dismissal is `@FocusState` (`supplyFieldFocused = false` in the Save action before dispatch, plus a standard keyboard-toolbar Done button); tap-outside-to-dismiss is a UIKit `UITapGestureRecognizer` on the KEY WINDOW with `cancelsTouchesInView = false`, `delaysTouches{Began,Ended} = false` (recognizer fires on any tap but never cancels the underlying touch, so Button tap-ups are unaffected — serial-verified Save round trip after the change: `PUT /sensors/supply` → `MAP supply set to 5.00 V` → 449 B response fragmented), hit-test-excluding UITextField ancestors so tapping the field keeps focus. Attached at window level because a Form is a UICollectionView that hit-tests its full bounds — a background-sibling view never receives row taps (simulator-proven). `.scrollDismissesKeyboard(.interactively)` added as a safe drag complement. Firmware instrumentation added the same day (`control req id=%lu %s %s`, `supply ev fired`, `tx resp len=`) — that instrumentation is what localized the failure to the phone within one capture. | NEVER add SwiftUI tap gestures, scrollDismissesKeyboard(.immediately), or keyboard-notification observers to a Form that contains Buttons on this project — they eat button taps. Keyboard dismissal is FocusState + the keyboard toolbar Done + the window-level cancel-free recognizer only. Debug order for "app did nothing": serial capture FIRST (the board logs every request now), then the app. Board-side value can move without any app feedback if the response is lost — `/sensors/calibration` is the source of truth, and instrumentation lines stay in the firmware.

## 2026-08-31 — iOS theme-preview freeze (four reproduced paths), apps-only fix

Symptom: on iPhone (0.9.3 (3)), tapping theme rows switched the physical gauge
every time (serial: every `PUT /themes/active` answered 200 + full echo) while
the in-app preview froze on the old theme for minutes and survived restart.
Subagent investigation reproduced four independent paths as deterministic
unit tests, then fixed all of them:

- H3 (primary, the minutes-long freeze): a suspended WebContent process
  (backgrounded app) fails every `evaluateJavaScript`; the mirror's rescue
  renders fire once and the `requestedKey` gate never re-arms for the same
  theme — overlay frozen with no recovery, and no scenePhase hook existed.
  Fix: `mirrorRearm` environment value bumped on `scenePhase .active`;
  `rearmForForeground()` re-arms rescue renders. Restart did not fix it
  because foregrounding does not resume a suspended WebContent process.
- H2: lost PUT echo (board switched anyway) left stale UI with only an error
  row; fix: reconcile GET after a failed activation — adopt the board's
  theme, clear the error only if the board took the requested theme.
- H1: `resyncActiveTheme()` applied the disk cache first and swallowed fetch
  failures (empty catch), re-applying a stale theme on every launch; fix:
  surface the failure in `errorMessage`.
- H4: `load()`'s no-seq apply could clobber a newer tap; fix: no-seq applies
  only set `activeThemeID` when `activationSeq == newestRequestSeq`.

Android parity audit (same change-set): H2/H4 existed and were fixed
identically (`requestSeq` guard, `reconcileAfterLostEcho`); H1 not present
(no theme cache); H3 freeze mechanism not present (ungated WebView that
re-evaluates on recomposition) — a tab re-entry resync was added to mirror
iOS `.onAppear`. Tests: iOS H1–H4 flipped from bug-demo to contract
(101 tests, 2 pre-existing timezone failures); Android ThemesViewModelTest
+3 (99 total, green). Hardware: user confirmed preview recovers on 0.9.4
build.

## 2026-09-01 — dyno-cell zero dead zone (min-sweep stub removed)

Symptom (user, on-glass): at ±0.02 psi the dyno-cell arc still drew its
minimum-size stub (and the same on the negative side), while neon showed a
small dead zone around 0 that counts as atmosphere. Worse, when the reading
rapidly flipped between ±0.02 the arc flashed, including showing white —
the zero notch's colour dominating the region as the stub popped in and out.

Root cause: `value_arc_angles()` (main/boost_gauge.c) clamped any nonzero psi
to `ARC_MIN_SWEEP_DEG` (1 deg). But the arc's rounded caps extend
~(width/2)/center_r = 6.7 deg past each endpoint, so the "minimum" arc was
never one degree on glass — it painted a ~14 deg capsule blob huddled against
the zero notch. Combined with the side-flip colour change (vacuum cyan ↔
boost green) this produced blob/nothing/blob flashing on flutter around zero.
The original min-sweep existed because sub-degree sweeps truncate to zero
length in LVGL; the blob itself was the stub plus cap geometry.

Fix: replace the minimum with a true dead zone — until the value's own angle
clears the gap edge the raw sweep is negative and the arc draws nothing
(atmosphere), matching neon's half-segment lit threshold semantics. Above
the gap edge the arc tip emerges from behind the notch and grows
continuously; the mapping reduces to the original `end = psi_to_angle(psi)`.
`ARC_MIN_SWEEP_DEG` removed. Web mirror `valueArcAngles()` (web/app.js)
updated in lockstep and embedded assets regenerated
(`tools/embed_web.py`). Sim verified: ±0.02 renders byte-match the 0.0
atmo state (no stub); +0.5/-0.5 renders show continuous growth from the
notch edge with no pop. Host suite 11/11.

## 2026-09-01 — dyno-cell zero gap: outward-rounded edges, adaptive to any zeroAngle

Follow-up to the dead-zone fix. The original 5-degree gap silently depended on
the default zero angle: LVGL truncates arc angles to whole degrees, and a
fractional zeroAngle puts a fraction on the gap edge too. Truncation rounds
both edges DOWN in absolute angle, shrinking the boost gap while growing the
vacuum one - a 3.75 nominal gap at zero=236.25 drew its boost start at 240
(effective 3.75, cap AA fringe peeking past the marker) while vacuum drew
4.25 (safe but wasted). The user caught the asymmetry in sim renders: peek on
boost, clean on vacuum.

Fix - derive, don't tune:

- value_arc_angles() rounds each gap edge OUTWARD (ceil boost start, floor
  vacuum end). Effective gap >= nominal at EVERY user-configured zeroAngle;
  the integer grid can only add dead zone, never remove it.
- Nominal gap 5.0 -> 3.6 deg (floor: cap reach 6.7 - marker half-width 3.2
  plus pad), zero marker ZERO_LINE_W 20 -> 26 px (+-3.2 deg at the 231 px
  centre radius). Web mirror identical, embedded assets regenerated.

Measured effective gaps / dead zones (defaults -15..10 psi): zero=236.25 ->
4.75/5.25 deg = 0.28/0.78 psi; zero=220 (user's on-car setting) -> 4.0/4.0
deg = 0.22/0.71 psi. Sim verified at both zero angles: +-0.02 psi renders
byte-match the atmo state; +0.3/-0.7 psi emergence tucks the cap fully behind
the fatter marker. Host suite 11/11. Hardware cadence + screenshot diff still
owed before the next release (arc-geometry guard).

## 2026-09-01 — v0.9.5 field rollback (panel-toggle BLE race) + confirm-window fix

Field report: v0.9.5 OTA'd successfully, the user opened the connections page
and toggled App link / OBD2 on; the gauge rebooted and came back as v0.9.4
(version label gone, app reporting the old firmware). The bootloader's
PENDING_VERIFY rollback fired: the crash hit the image before main.c's
confirm gate had run.

Root cause (two compounding defects):

1. Panel-toggle BLE race. qr_toggle_apply_cb ran boost_app_ble_set_enabled()
   on the LVGL task, which calls boost_obd_ble_init() -> nimble_port_init().
   During the boot-time DHCP window app_main had not yet reached its own
   boost_obd_ble_init(), and the unlocked check-then-act on s_init_done let
   two concurrent callers enter nimble_port_init() — the crash. The web
   route never exposed this because it runs after boot bring-up completes.
2. 25-second unconfirmed window. web_start waited up to 25 s for the STA
   DHCP lease BEFORE starting the HTTP server, so the OTA-confirm gate in
   main.c ran ~25 s after boot. Any crash in that window — including one
   caused by an unrelated bug — rolled back a healthy image.

Fixes:

- boost_obd_ble_init()/boost_obd_ble_host_start() serialize the whole
  mount/host-start sequence behind a mutex (s_init_lock); concurrent
  callers block and then no-op. Failed mounts leave s_init_done clear so a
  later caller retries.
- web_start starts the HTTP server BEFORE the DHCP wait
  (network_start(0) -> httpd_start -> return), and main.c calls
  boost_network_wait_sta(25000) AFTER the confirm gate. The SoftAP
  interface exists from boot, so the server listens within ~2 s and the
  confirm fires then. Hardware boot measured: HTTP API ready at t=2.0 s
  (was 27.0 s), NimBLE mounted at 2.0 s, DHCP wait runs last and the join
  lands at 7.8 s.

Operational note discovered during the session: idf.py app-flash writes the
app to ota_0 (0x20000, per flash_args), but after a web OTA the board boots
ota_1 (0x420000) — flashing "Done" into a slot the bootloader ignores. To
replace a web-OTA'd image over serial, flash explicitly at 0x420000. Three
consecutive "successful" flashes with unchanged behaviour cost an hour
before this was identified; the boot log's "Loaded app from partition at
offset" line is the tell.

Hardware verification (board on serial, v0.9.5-2-g26d8e3e): demo mode on
dyno-cell fast-sweep, 30 s cadence gate median 60 FPS (min 57), serial
clean (no ESP_ERR_NO_MEM / send color data failed / panics), both BLE
toggles enabled via the web route with the board surviving, manual restart
persists v0.9.5. Host suite 11/11.

## 2026-09-05 — dim schedule missed in car (UTC5 timezone), BLE scan failures, dyno-cell ±0.1 readout dead zone

### Dim did not engage at 20:20

Field symptom: with the gauge in the car, dim (start 20:20, brightnessLow 25)
did not engage at 20:25. The schedule code was never wrong — the board's
TIMEZONE was. `/config` reported `timezoneTz: "UTC5"` (fixed UTC-5, no DST
rule) with effective offset -300 in September (EDT is -240), so the board's
"local" time was a full hour behind the car; 20:20 board-local is 21:20 real.

Root cause: the phone app (iOS 0.9.4 build 4, which predates the curated-TZ
fix already in the iOS tree at SettingsViewModel.swift "a synthetic UTC4
overwrote the gauge's...") wrote an offset-derived POSIX string; the firmware
then derives `UTC5` from the stored standard offset. The DST rule was lost at
that write, not in the schedule evaluation.

Live repair: POST /api/v1/time with the correct epochMs +
`EST5EDT,M3.2.0/2,M11.1.0/2` re-seeded the clock AND recalibrated the DS3231
(RTC is the write authority; OSF cleared). The panel dropped to 25% within
one schedule tick — measured, not inferred. The web dashboard was never
affected (tzForOffset() maps -300 to the EST5EDT rule).

Guard added: dim-schedule rows in AGENTS.md now require timezoneTz to be a
DST-carrying POSIX rule when the board's effective offset differs from the
stored standard offset; a fixed UTC offset TZ string in September (EDT season)
must be treated as the regression signature, not a cosmetic detail.

### BLE /network/scan "scan failed" / "did not respond"

The Wi-Fi scan itself was healthy (HTTP /network/scan returned 12 networks in
5.1 s). Both failures were on the phone's BLE route, and the serial capture
during an HTTP scan found the smoking gun:

  W (690099) wifi: Error! Should use default active scan time parameter for
  WiFi scan when Bluetooth is enabled!

With NimBLE coexisting, the Wi-Fi driver rejects a custom active scan time.
Both boost_network.c scan configs carried 40/80 ms active dwell values —
when the driver refuses them, esp_wifi_scan_start() returns WIFI_STATE_INIT
and the BLE route surfaced scan_failed; a second attempt that collides with
the background saved-network scan burst (30 s, every 30 s per the 2026-08-15
row) can hold the radio until the phone's 10 s timeout fires ("did not
respond").

Fixes: (1) both scan configs leave scan_time zeroed so the driver's default
dwell applies under BLE coexistence; (2) boost_network_scan() retries once
after 1.5 s when the background scan task is running (s_background_scan_running
flag) instead of surfacing the transient state error to the phone.

### dyno-cell readout ±0.1 psi dead zone

User request: with a real MAP sensor idling at atmosphere the readout flapped
between "0.0" and "-0.1" every sample. Added arc_readout_display_psi() in
boost_gauge.c and arcReadoutDisplayPsi() in web/app.js: values within
±0.1 psi fold to 0.0, raw values outside pass through. The one-band-shift
"continuous" mapping was explicitly tested and REJECTED: raw -0.15 shifted to
-0.05 clears the sign threshold (format_value_slots' -0.05) and renders
POSITIVE "0.1" — a sign lie. The fold is monotone and sign-safe. The arc
wedge (value_arc_angles) and zone colours keep raw psi; the geometric gap
already hides sub-gap motion there. Inclusive band edges (>=/<=) so ±0.10
exactly renders 0.0.

Host contract test tools/tests/test_readout_deadzone.py (12/12 suite) guards:
the fold shape on both sides, firmware/web band equality, wedge/zone excluded
from the dead zone, both scan call sites leaving scan_time default, the retry
path, and the WIFI_SCAN_ACTIVE_* macros staying gone.

Hardware verification (v0.9.6-1-g9c2424b-dirty, flashed at 0x420000):
served /app.js decompresses to carry the fold (grep-the-gzip proves nothing —
decompress first), 30 s cadence gate on dyno-cell fast-sweep median 61
(min 58), serial clean (no ESP_ERR_NO_MEM / send color data failed / panics),
demo restored OFF, real-sensor mode active. Host suite 12/12.

## 2026-09-05 — v0.9.7 release (timezone, BLE-coex scan, readout dead zone)

Tag `v0.9.7` on the fixes; artifacts from the release/ set (binary reports
`v0.9.6-3-gee90519`, i.e. the release build of the fix commit). Companion
apps unchanged: iOS 0.9.5 build 5, Android 0.9.5 versionCode 6. Published
asset checksums re-downloaded and verified against release/SHA256SUMS before
marking latest. The fixed-offset-timezone signature and the BLE-coex scan
dwell are guards in AGENTS.md; the readout dead zone is contract-tested in
tools/tests/test_readout_deadzone.py. Verification carried in the 2026-09-05
row above (cadence gate median 61, serial clean, host suite 12/12, served
dashboard decompress-verified). Remaining unverified risks recorded there:
dead zone not exercised against a real idle MAP trace (bench), phone-side
scan fix pending the user's app update.

## 2026-09-06 — dead zone extended to every theme except Vault-Tec; v0.9.7 republished

Field request: keep the ±0.1 psi readout dead zone on all themes EXCEPT
Vault-Tec, whose two-decimal phosphor readout is part of the retro-fiction
and must keep showing the raw value. Republished into the existing v0.9.7
release (OTA; the gauge was back in the car with no serial connection, so
verification is host-side only and hardware re-verification is pending the
next bench/car contact).

Change shape: the fold helper moved to the ONE include every theme's readout
path already shares — `boost_readout_display_psi()` /
`BOOST_READOUT_DEADBAND_PSI 0.1f` in `main/boost_neon_geom.h` (included by
both `boost_gauge.c` and `boost_neon_geom.c`), replacing the arc-local
`ARC_READOUT_DEADBAND`. Applied at:

- arc / dyno-cell: `format_value_slots()` via `arc_readout_display_psi()`
  (unchanged behaviour, now delegating);
- night-city HUD: `update_hud()` digit slots AND both its sign checks
  (`s_hud_val_str` composition + ghost-pass sign) — folding only the digits
  would have re-created the flap as a sign flap;
- big-digit: `update_bigdigit()` digit slots + the `neg` minus-visibility
  check;
- neon: `boost_neon_layout_readout()` folds psi BEFORE the sign/cell math.
  This is the single choke point shared by `draw_neon_live()` and the
  invalidation composition in `update_neon()`, so draw and dirty-rect
  tracking cannot disagree — the neon invalidation contract (same anchor
  and bbox formula on both paths) is preserved by construction.
- vault-tec: `update_vault()` untouched (raw hundredths slots, raw sign).

Web mirror `web/app.js`: `arcReadoutDisplayPsi()` is the same shared fold,
now routed at `drawFixedPsi` (arc), the HUD `splitNum(..., 1)`, big-digit
digit/minus math, and the neon digit composition + both sign branches
(doto shift + SF sign draw). `drawVaultGauge`/`splitNum(psi, 2)` stay raw.
Embedded assets regenerated (tools/embed_web.py); served asset must be
decompress-verified after the OTA.

Contract test expanded: `tools/tests/test_readout_deadzone.py` now 39
checks — per-theme routing (HUD/big-digit/neon), vault-tec raw-exclusion on
both platforms, arc helper must delegate (no second band definition),
sign-check parity, plus the prior band/edge/scan contract.
`tools/test_neon_web_parity.js` scope extended with
`arcReadoutDisplayPsi`/`ARC_READOUT_DEADBAND` extraction (it extracts the
mirror's real code, so the fold ships through the parity test rather than
around it).

Verification (host-only, no serial): full IDF 5.5.1 build green;
`python3 tools/test_suite.py` 12/12; `tools/test_neon_geom.c` (gcc, links
boost_neon_geom.c + boost_theme.c + boost_sim.c) green — the existing
sign/cell assertions (including `-0.02 -> sign:false, cells '0'` and the
rounded-up `8.95 -> '9.0'` carry case) pass with the fold in place; neon web
parity green. NOT verified on hardware: physical render on all five faces
(no display attached — the 60 fps cadence gate and per-theme sweep could not
run; the change touches only readout text composition, but the
readout-only-risk judgement itself is unmeasured), and the served dashboard
decompress check (needs the board online). Unverified-risk row for the
release: first OTA to the car should be followed by a visual pass over
every theme at idle atmosphere before trusting the fix.

## 2026-09-09 — Neon zone-colour fold (engine-off zone flicker + marquee second-ring flashing). HOST-VERIFIED ONLY

Field report (engine fully off, Neon theme): the zone colour rapidly flips
between the vacuum and boost colours, and on the marquee layout the second
ring (the boost-stage bulb ring) flashes on/off.

Root cause (confirmed by code read, not re-litigated): the 2026-09-06 readout
dead zone (±0.1 psi) was applied ONLY to displayed numbers. The Neon zone
decision stayed on RAW psi — `neon_zone_rgb()` / `neon_zone_id()` in
`main/boost_gauge.c` tested `psi > 0.05f` on the raw sample — and the web
mirror repeated it (`web/app.js` accent + marquee `zone`). Engine-off sensor
noise (~±0.05 psi) straddles 0.05, so the zone id flipped on every 16 ms
sample. Consequence chain: `update_neon()`'s colour-flip test calls
`neon_zone_rgb()` on the previous and current sample, so the flip fired
constantly; a zone flip defers the run repaint one frame (word-first,
arc-next-frame — the accepted 2026-08-11 lag), so constant flips meant a
pending repaint every other frame, visible as the marquee's second ring
flashing and the ring/bar flickering between vacuum and boost colours.

Fix (smallest change, one band definition — 2026-09-09 user override of the
earlier "zone colours keep RAW psi" decision): BOTH choke points and their
web mirrors now consume the existing fold helper BEFORE the threshold tests:

- `main/boost_gauge.c` `neon_zone_rgb()`: folds psi through
  `boost_readout_display_psi()` (the shared ±0.1 band from
  `boost_neon_geom.h` — the ONE band definition, no second constant), then
  applies the unchanged overboost/boost thresholds to the folded value;
- `main/boost_gauge.c` `neon_zone_id()`: same fold, same thresholds;
- `web/app.js`: new `neonZoneDisplayPsi()` which delegates to
  `arcReadoutDisplayPsi()` (one band definition), routed at the accent
  (zone colour) and marquee bulb-ladder (zone id) sites.

Inside ±0.1 psi the folded value is exactly 0.0, so the zone is constant
(zone 0, vacuum colour) with zero flicker; outside the band the raw value
passes through unchanged (raw -0.15 stays vacuum, +0.12 becomes boost —
same behaviour as before beyond the band). No hysteresis and no second
threshold band were added. Because the draw (`draw_neon_live()` accent/bar
colour, arc gradient-bake keying, accent bulbs, ring bands) and the
flip-detection/invalidation (`update_neon()` colour-flip test, deferred
zone-flip repaint, accent-bulb pair boxes, gradient-bake zone selection)
all decide through these two functions, draw and flip detection share the
folded decision by construction.

Deliberately left RAW (call sites checked, unchanged):

- dyno-cell: `zone_color_for_psi()` / `zone_for_psi()` / `value_arc_angles()`
  — the zero-gap guard already draws nothing at atmosphere, so there is
  nothing to flicker; unchanged per the existing ledger row;
- vault-tec readout (`update_vault()`, web `drawVaultGauge`/`splitNum(psi,2)`)
  — the deliberate raw exception;
- neon ATMO word thresholds (`neon_word_id()`, ±0.35) — the word is stable at
  engine off (band width ≫ noise) and is display-only;
- static scale tick labels (`format_tick_text()` / `formatTickLabel()`,
  ±0.05 round-to-zero) — labels of the FIXED scale, not sample-driven;
- web `splitNum()`'s internal `psi < -0.05` — a generic helper; its vault
  caller must stay raw (deliberate exception) and its night-city caller
  already folds at the call site; the neon/bid-digit sign checks are fed
  pre-folded values (`readoutPsi` / `splitNum(arcReadoutDisplayPsi(psi), 1)`).

Verification — HOST-VERIFIED ONLY, no hardware run yet (no board attached;
do not treat this row as hardware evidence):

- `python3 tools/test_suite.py` — 12/12 PASS (11.5 s);
- `tools/tests/test_readout_deadzone.py` extended 39 → 46 checks: contract
  that `neon_zone_rgb`/`neon_zone_id` reference `boost_readout_display_psi`
  and keep no raw `0.05` zone threshold at those sites, that the web zone
  helper delegates without a second band constant, and that both web zone
  sites consume it;
- `node tools/test_neon_web_parity.js` — PASS (exit 0): the mirror renders
  the real `drawNeonGauge`, so the fold ships through the parity harness;
  its extraction list now includes `neonZoneDisplayPsi`;
- host sim (`cmake` build of the real `main/boost_gauge.c`) builds clean and
  headless screenshots render all five faces (`preview/sim/gauge_*.png`);

NOT verified on hardware: the physical panel at engine-off atmosphere (the
actual field condition), the marquee second-ring stability on glass, and the
served-asset decompress check after the next OTA. First flash to hardware
should park the car engine-off on the Neon marquee layout and watch the
rings for a full minute before trusting the fix.
Version string: there is NO editable firmware version constant in `main/` —
`/api/v1/state`'s `firmwareVersion` comes from `esp_app_get_description()`
(`main/boost_model.c:437`), which ESP-IDF fills from `PROJECT_VER`, which
derives from `git describe` (`CONFIG_APP_PROJECT_VER_FROM_CONFIG` is not
set; no `version.txt`; the only literal is the sim-only `v0.9.5-sim`
fallback in `main/boost_page.c`). The requested `0.9.9` bump therefore
lands with the release commit + `v0.9.9` tag for this change-set, at which
point `/api/v1/state` reports `v0.9.9(-n-gXXXXXX)`. Left to the coordinator
because tagging is a release action; no source edit can make it sooner.

## 2026-10-02 — Selectable pressure units (PSI / bar / kPa), all surfaces

Feature: a single global display unit, selectable on the physical panel, the
web dashboard, and both companion apps. This is a PRESENTATION change only —
no canonical value, gauge geometry, or threshold changed units.

Contract (frozen; `'/Users/chaotic/.omp/agent/sessions/-.paseo-worktrees-1kv8y7jv-unique-walrus/2026-10-02T19-00-12-197Z_01a0fdfd-0325-7712-9777-c1e1da6696be/local/units-contract.md'` during dev):

- Setting key `pressureUnit` (`"psi"|"bar"|"kPa"`, default `"psi"`), persisted
  in the theme store (NVS `unit`, `main/boost_theme.c`) and served in
  `GET /api/v1/themes`; written by `PUT /api/v1/themes/config`.
- Canonical values are unchanged: `/config` `psiMin/psiMax/psiOverboost` (PSI),
  `/state` `psi/peakPsi/tpms.*` (PSI), `/logs` columns (PSI), sensor/calibration
  kPa diagnostics (kPa, never relabelled).
- Factors bar = psi x 0.0689475729, kPa = psi x 6.89475729 (reciprocal of the
  existing 0.145037738 psi/kPa). Decimals: psi 1, bar 2, kPa 0.

Firmware:

- New `main/boost_units.[ch]` is the single conversion/format definition
  (`boost_units_from_psi`/`to_psi`/`format`/`format_tick`/`label`/`parse`).
- Every face converts ONLY at the numeral/unit-mark boundary; `psiToAngle`/
  `psiToSweep`, ranges, and the zero marker stay in PSI. The HUD/arc gradient
  and zone thresholds still consume PSI (with the existing ±0.1 fold).
- The dyno-cell arc, vault, HUD, big-digit and neon readouts each gained a
  non-PSI layout (arc/vault: advances/mono-centred cells; HUD/big-digit: one
  centred string; neon: `boost_neon_layout_readout_fmt()`). The PSI readout
  path is BYTE-FOR-BYTE unchanged — proven by rendering with the pre-change
  `main/boost_gauge.c` and diffing: 0 differing pixels (>8/255) across all
  four dyno-cell states.
- Unit marks per theme: arc `PSI`/`bar`/`kPa`, vault `MANIFOLD <unit>`,
  HUD `<unit> // FORCED INDUCTION`, big-digit `<unit>`, neon `P S I`/`B A R`/
  `K P A` (the neon label face has no lowercase — a plain `bar`/`kPa` rendered
  as tofu; caught in the sim).
- TPMS panel wheel values convert; the low-pressure comparison stays kPa.
- Physical two-finger overlay's connections page reworked from two toggle rows
  to three square buttons (OBD BLE / APP BLE / UNITS; 2 up + 1 down). Tap
  toggles/cycles; on-state is a glow + status LED + `ON`; the UNITS button's
  second line is the current unit. A unit change persists and rebuilds the
  gauge scene.

Web / apps:

- `web/app.js` reads `state.pressureUnit`; every face readout, peak, unit mark,
  tick numeral, TPMS value/threshold, logs label and range input converts;
  a `<select id="pressureUnit">` sits in the Range panel. The default-PSI
  canvas draw commands are identical to `git HEAD` (recorded fillText
  comparison over all five faces + TPMS).
- iOS (`apps/ios/BoostGauge`) and Android (`apps/android/BoostGauge`) add the
  unit at the top of the Range page, save it immediately via
  `PUT /themes/config {"pressureUnit"}`, convert all readouts/inputs, and pass
  `pressureUnit` into the theme-preview payload.
- `main/generated_web_assets.c/.h` regenerated after the web edits.

Verification (host only — NO hardware run; no board attached in this
environment, so this row is not hardware evidence):

- `idf.py build` — app image builds clean (pre-existing cJSON `-Wdiscarded-
  qualifiers` warnings only); `build/boost_gauge.bin` generated.
- `python3 tools/test_suite.py` — 12/12 PASS.
- `tools/test_neon_geom.c` — all assertions pass (the psi wrapper output is
  unchanged by the `_fmt` generalisation).
- Host sim `--qr-test` — PASS, 0 failures (overlay buttons, persistence path),
  and the three-button page renders correctly (glow/LED/ON-OFF/unit line).
- Host sim screenshots at `--unit bar` / `--unit kPa` for all five faces render
  correct converted readouts, peaks, tick numerals and unit marks with no
  clipping.
- Mock-server browser check: Range `PSI -> bar` shows `psiMax 10 -> 0.69`, and
  converts the hint/labels/TPMS threshold.
- iOS `xcodebuild build` SUCCEEDS; Android `:app:compileDebugKotlin` SUCCEEDS
  with 35 existing regression tests passing.

NOT verified on hardware: the physical cadence guard at bar/kPa (the psi path
is proven unchanged, and only the readout region differs, but the 60 FPS gate
was not re-run on a board), and the on-glass overlay layout/feel. First flash
should re-run the demo-mode dyno-cell cadence guard and eyeball each face in
bar/kPa before trusting it.

### 2026-10-02 — units: simulator verification (iOS + Android) and a found iOS bug

Once the simulators were actually exercised (not just builds), the Android
emulator and an iOS UI test both surfaced real end-to-end behaviour; the iOS
one exposed a bug the host suite could not see.

Android emulator (`test31`, `emulator-5556`, 1080x2340 @440dpi):

- Installed the debug APK and launched with `--es screenshotState connected`
  (the debug sim transport, `app/src/debug/.../SimBleTransport.kt`) so the app
  has a live fixture gauge — without a transport the unit PUT fails with the
  "no transport selected" snackbar and the field returns to psi.
- `Settings ▸ Range` renders `Pressure unit` = `psi`, and after selecting
  `bar` from the dropdown the field dump reads `-1.03 / 0.69 / 0.55` with
  `zeroAngle` still `220` — the psi fields converted at the contract precision
  and the non-pressure field stayed raw.

iOS simulator (iPhone 17 Pro Max, iOS 26.3):

- New UI test `SimAcceptanceUITests.testRangePressureUnitPickerConvertsFields`
  (runs in the `BoostGaugeE2E` scheme with `-e2eSimBle -e2eTab settings`):
  navigates Settings ▸ Range, asserts the fixture fields render raw in psi
  (`-15 / 10 / 8 / 220`), selects `bar` and asserts `-1.03 / 0.69 / 0.55 / 220`.
- The test FAILED on first run: the bar fields rendered `-1.034214 / 0.689476 /
  0.551581`. Root cause: `PressureUnit.display(fromPsi:unit:)` returns the raw
  product and the Range `TextField(value:format:.number)` prints the full
  double. Fix: `PressureUnit.displayRounded(fromPsi:unit:)` (rounds to the
  unit's contract decimals) used by the Range psi fields, the TPMS low-stepper
  binding and its 14.5…58 psi bounds. No wire change — the model stays PSI.
  Test then passed (0 failures), with `Saved` toast confirming the
  `PUT /themes/config` round-trip through the sim transport.
- `SimAcceptanceUITests.testSettingsSubPagesAndTimezonePicker` still fails, at
  its FIRST assertion ("root row Theme & demo"): the app's Settings root rows
  are the PARITY.md set (`… Demo mode, Clock & timezone, TPMS & OBD2, Wi-Fi,
  About`), so that test's hard-coded row list is stale. PRE-EXISTING and
  unrelated — this change-set's SettingsView diff contains no row-title edits.

Full-suite results at this revision:

- iOS `BoostGaugeTests`: 110 executed, 2 failures — both in
  `ViewModelTests` timezone paths (`SyncTimezoneSendsNoEpoch`,
  `ApplyTimezoneOptionPostsTimeThenSavesConfig`) which assert a timezone-only
  sync must NOT send `epochMs` while `SettingsViewModel` sends it. The test
  file is untouched by this change-set and the ViewModel diff is additive only.
  PRE-EXISTING.
- Android `:app:testDebugUnitTest`: 109 tests, 0 failures, 0 errors.
- Host `python3 tools/test_suite.py`: 12/12.

Tooling note: `npx serve-sim` cannot drive input on this host — its Swift
helper aborts with `Fatal error: Incorrect actor executor assumption; Expected
same executor as SimNative.FrameCapture` a few frames after start, so taps
race the crash. iOS interaction was therefore driven with native XCUITest on
the simulator instead.

## 2026-10-02 — Pre-merge review round 2: units defects found and fixed

PR #1 was reviewed before merge by a fan-out of six read-only reviewer slices.
Four completed and returned structured findings; `GaugeRendering` exited 1 with a
truncated report and `WebSurface` died with an empty payload (model quota), so the
web surface was re-reviewed separately. Every finding below was reproduced against
the source before being fixed, and each fix records the concrete wrong output.

Firmware protocol (`main/boost_units.c`, `boost_web.c`, `boost_app_ble.c`, `boost_json.c`)

- `boost_units_parse()` accepted the aliases `kpa`/`KPA` while the wire vocabulary is
  exactly `psi|bar|kPa`; a `PUT {"pressureUnit":"kpa"}` was persisted and echoed as
  `kPa` although the host mock rejected it. Now the exact three tokens only.
- A present-but-non-string `pressureUnit` (`123`) was silently ignored and returned
  200. Now 400 `invalid_pressure_unit` on both the HTTP and BLE routes.
- The unit setter ran before later fields were validated, so
  `{"pressureUnit":"bar","vaultFace":"not-a-color"}` returned 400 `invalid_color`
  having ALREADY persisted bar. The setter is now deferred to the existing trailing
  rebuild point, behind every early-return.
- `pressureUnit` was absent from `/state`, so a unit changed on the panel's UNITS
  button could never reach an open dashboard and a client that missed its initial
  `/themes` fetch stayed wrong forever. `/state` now carries it as its third field
  via the shared `boost_units_name()` accessor, and every client adopts it from
  every sample — this also removes the Android cold-start race in one stroke.

Gauge rendering (`main/boost_gauge.c`, `main/boost_tpms_ui.c`)

- Big Digit dropped the sign in bar/kPa: the signed string went into `s_big_val`
  (font cmap holds only `.` and digits) while `s_big_minus` was force-hidden, so
  `-1.0` psi painted `0.07` bar — a reversed reading, not a cosmetic defect. The
  magnitude now goes into the label and the existing custom minus is shown and
  positioned 3 px left of the advances-centred string.
- Night City ghosts stayed `LV_TEXT_ALIGN_RIGHT` in the old PSI box while the
  bar/kPa primary is centred, detaching the two chromatic passes from the number.
- TPMS showed a converted value with no unit mark (`32.0` psi → `221` in kPa). Each
  capsule now carries a unit label, created but hidden under psi so that face is
  unchanged; it is maintained on every tick because a unit change does not rebuild
  the lazily-built TPMS page.
- The 16 ms big-digit value path called `lv_label_set_text` (lv_malloc/lv_free per
  value change — ~every 15 ms in bar at the 9.789 psi/s sweep) and formatted with
  float `snprintf`. It now uses integer math into a static buffer published with
  `lv_label_set_text_static`, and only when the string actually changed.

Physical overlay (`main/boost_page.c`)

- The documented "a swipe starting on a button flips pages" was false: the square
  buttons registered only PRESSED/RELEASED/CLICKED, never `LV_EVENT_PRESSING`, and
  `s_qr_swipe_suppress` was never assigned true, so a 48-100 px drag starting on a
  button ended as CLICKED and toggled the button instead of flipping the page. All
  three buttons now feed the shared classifier, and a classified drag suppresses the
  trailing CLICKED in both the button tap callback and `qr_click_cb`.
- Tapping UNITS while a GIF was loaded buried the overlay: the unit-cycle
  `boost_gauge_apply_theme()` rebuild ends by moving `s_media_gif` to the foreground,
  so the open overlay was replaced by the paused GIF while `s_qr_active` stayed true.
  `qr_reassert_overlay()` now re-raises it after that rebuild.

iOS (`Helpers.swift`, `AppSession.swift`, `SettingsViewModel.swift`, `StatusViewModel.swift`, `SettingsView.swift`)

- `Format.pressure` preserved caller precision, so psi rendered 2 decimals
  (`10.04 psi`) while bar/kPa were correct. Every unit now formats at the contract
  precision; the only deliberate exceptions are the canonical `/logs.csv` columns and
  integer psi chart ticks.
- The picker published the unit app-wide before the PUT succeeded and launched
  unsequenced writes, so a failed BLE write left the app showing bar while the gauge
  stayed psi, and a late echo could overwrite a newer selection. Publishing now
  happens only on a confirmed 200, with monotonic write sequencing (a stale echo is
  dropped) and the session as the single source of truth.

Android (`Models.kt`, `StatusViewModel.kt`, `SettingsViewModel.kt`, `DashboardScreen.kt`, `SettingsScreen.kt`)

- The Range form stored only rounded display strings and reconstructed PSI on save:
  an untouched `psiMax=10.0` became `10.0076` psi, and `psiMin=-30.0` became
  `-30.0228`, which the firmware rejects (`psiMin < -30`) so saving an untouched form
  returned 400. Each field now retains its canonical PSI and an untouched field sends
  it back unchanged; only an edited field converts.
- The unit was never adopted on a normal cold start: the one-shot `/themes` fetch in
  `StatusViewModel.init` raced the async `container.initialize()` and swallowed its
  failure, and reconnect refreshed only `/state`. Fixed by the `/state` adoption above.
- The picker rendered lowercase `psi` instead of the contract's `PSI`.

Web (`web/app.js`, `tools/mock_server.py`, `tools/tests/test_web_api_contract.py`)

- `pressureText` had the same caller-precision bug as iOS (10 call sites), and the
  TPMS no-data placeholder was a fixed `--.--`. Both now follow the contract, the
  logs summary re-derives on a unit change without refetching, and the calibration
  offset figure converts while the kPa diagnostic stays raw. Verified in a real
  browser with the `/themes` request aborted: the dashboard still converged to the
  unit from `/state` alone.

Verification at this revision: host suite 12/12 PASS; `sim --qr-test` PASS; Android
unit tests PASS; iOS build + `BoostGaugeTests` (2 pre-existing timezone failures) +
the units UI test PASS; firmware `idf.py build` clean. Still no hardware run — the
60 FPS cadence gate for converted readouts and the on-glass feel of the new overlay
gestures remain unmeasured.

### 2026-10-02 — Pre-merge review round 2b (web + gauge re-runs): findings and fixes

The two review slices that failed in round 1 were re-run on a second model
(`omni/opencode-go/deepseek-v4.1-flash`). Web returned REQUEST-CHANGES; gauge
returned MERGE-WITH-NITS with all four round-1 fixes VERIFIED (vision on sim
renders: big-digit bar vac `-0.83` / boost `0.34` with no stray minus, TPMS
`bar`/`kPa` marks, Night City fringes registered to the digits). Both sets of
findings are fixed below; every number here is a measurement, not a claim.

Web surface (six findings, all reproduced live in headless Chromium against
`tools/mock_server.py` before and after):

- WRONG SIGN IN CONVERTED UNITS. `splitNum()` tested `neg = psi < -0.05`, a
  PSI-domain threshold, on a value the arc/HUD/vault call sites passed through
  `toDisplay()`. In bar that threshold is -0.73 psi, so `-0.5` psi painted
  `+0.03` while the firmware prints `-0.03` (same for HUD and vault). The sign
  is now derived from the PSI value (`displayIsNegative`), with the firmware's
  rounds-to-zero rule so kPa cannot print `-0` at atmosphere.
- RANGE SAVE DRIFT. `readRangeForm()` reconstructed PSI from the rounded
  display strings, so an UNTOUCHED Save with unit bar PUT
  `-14.938886993076444 / 10.007603907983249 / 7.977075578827228`. Fields now
  retain `{psi, text}`; an untouched field emits its retained PSI and the
  observed body is exactly `-15 / 10 / 8` (editing one field converts only it).
- Vault kPa painted a stray `.` (`-48.`); the point is now skipped when the
  fraction is empty.
- The web TPMS face showed converted numbers with no unit; it now draws the
  active unit mark under each capsule (psi unchanged).
- The mock assigned `pressureUnit` before later fields validated, so a 400
  still persisted it; it now stages and applies at the end, with a contract
  assertion (`test_web_api_contract.py`: 223/223).
- `refreshPressureUnitPresentation()` re-entered `renderConfig()`, which
  re-asserted the timezone dropdown, brightness sliders, companion-BLE toggle
  and all range fields from `psiRange()` fallbacks — i.e. the "unit changed
  while the initial /themes fetch failed" path stamped in defaults. It now
  refreshes only unit-derived presentation.

Gauge slice (eight findings):

- PERF: the big-digit bar/kPa readout was a single `DISP_SIZE`-wide label, so
  every 0.01-bar step (~15 ms at 9.789 psi/s) invalidated the whole 466x120 box.
  Measured non-flip flush: psi 21,243 px/cycle vs bar 75,687 / kPa 75,668
  (3.56x). It is now one label cell per character sized to its glyph advance:
  bar 38,366 (-49.3%, 1.81x psi), kPa 23,483 (-69.0%, 1.11x), p50 host cycle
  bar 0.85 -> 0.75 ms, kPa 0.59 -> 0.46 ms. Big-digit psi/bar/kPa screenshots
  (4 states + 24 anim frames each) are byte-identical before/after.
- Vault readout centring: `(i - (n-1)/2) * 24` biased even-length strings 12 px
  right (`0.34` ink centre 244.5 vs `-0.83` at 234.5). Now
  `(2*i - (n-1)) * 12`: unsigned even/odd both centre at 233.0; psi byte-identical.
- PEAK labels had started folding the +/-0.1 psi dead band, a silent psi-path
  change (psi peak 0.05 rendered `0.0`, was `0.1`). All four peak sites now pass
  `fold_deadband = false`; the fold belongs to the live readout only.
- `boost_units_format_tick()` applied a psi-scaled epsilon after conversion, so
  bar ticks under 0.05 bar printed `0` (`tick(BAR, 0.5 psi)` -> `0`, because
  0.5/10^2 = 0.005 widened the integer branch 10x). Term removed: psi and kPa
  tick output diff count 0 over psi in [-30, 40] step 0.01, bar 260 values
  corrected.
- `format_big_magnitude()` was a second implementation of the magnitude
  contract; it moved to `main/boost_units.c` as `boost_units_format_scaled()`
  and is now pinned by the new `tools/test_units_format.c` (`test_units_format`
  CMake target, 14,002 compares) against `boost_units_format`.
- The neon PSI layout had been routed through the float-`snprintf` `_fmt` path;
  the integer decomposition is restored for psi (verified equivalent to `_fmt`
  at 1 decimal over psi in [-30, 40] step 0.01 for both fonts, 0 field
  mismatches) and `test_neon_geom` passes UNCHANGED.
- `boost_units_to_psi()` had no caller in firmware or host tests; deleted.

Stale-pixel audit after all of the above: 0 mismatches for dyno-cell,
night-city, big-digit and neon in psi, bar and kPa; vault-tec 1 px, PROVEN
pre-existing by rebuilding HEAD's `boost_gauge.c` (same AA needle seam at
(185,224), identical in all three units, already recorded in this ledger).

Verification: host suite 12/12; `sim --qr-test` PASS; `test_units_format` PASS;
`test_neon_geom` PASS; `test_web_api_contract.py` 223/223; `test_mock_api.py`
96/96; `idf.py build` clean. No hardware run — the big-digit cadence A/B and
the live overlay unit-cycle rebuild remain unmeasured on glass.

Residual, non-blocking (found by the round-2b confirmation pass; recorded here so
they are not lost with the review session; both the web and the gauge reviewer
returned FIXED for every reported finding):

- The web range HINT still re-derives from `psiRange()` (`web/app.js:2484`), so in
  the degenerate state where `/config` never landed the hint can disagree with the
  fields (observed hint "Scale -103 → 69 kPa" beside a field of 80 kPa). The hint is
  display-only and is never persisted; the fields themselves carry retained
  canonical PSI, so no Save can be corrupted by it.
- At an exact rounding tie (`|value| == 0.5/10^d`, e.g. -0.0725 psi in kPa) the web
  prints `-1` where the firmware prints `-0`; measure-zero and both are one step.

## 2026-10-02 — v1.0.0 release: one version source, enforced by a gate

The release version had no single owner, and had already drifted before this
release was cut: `AGENTS.md` still claimed v0.9.7 while the tags and `release/`
were at v0.9.9; the iOS XcodeGen spec said 0.9.2 while the committed generated
pbxproj said 0.9.7 (so a regeneration would have silently DOWNGRADED the shipped
app); Android said 0.9.7; the mock served a hardcoded `v0.8.0` that the suite in
turn pinned; the sim's fallback literal `v0.9.5-sim` had outlived v0.9.5 by four
releases. The historical failure is on record too: the v0.9.7 release shipped a
binary reporting `v0.9.6-3-gee90519`, because PROJECT_VER was never set and
ESP-IDF filled `esp_app_desc.version` from `git describe` at build time - a
binary built one commit after a tag can then never name the release it is in.

Root cause: the version was an OUTPUT of the build environment (`git describe`,
hand-edited literals) instead of an INPUT of the build.

Fix: `version.txt` (repo root, bare `MAJOR.MINOR.PATCH`, committed) is that input.

- Firmware: ESP-IDF reads it in `project.cmake`
  (`__project_get_revision_from_version_file`) into PROJECT_VER ->
  `esp_app_desc.version` -> `/state.firmwareVersion` and the BLE DeviceInfo.
  Nothing may shadow it: no `set(PROJECT_VER ...)` in CMake, no
  `CONFIG_APP_PROJECT_VER_FROM_CONFIG`.
- Sim: `sim_fw_version()` reads the same file (host-only path); `SIM_FW_VERSION`
  still overrides it for screenshot work.
- Mock: `load_firmware_version()` reads it once at startup and FAILS LOUDLY if the
  file is absent or empty; `test_mock_api.py` asserts against the file itself
  rather than a copied literal (drift-detection proven by pointing the mock at a
  temp file containing 9.9.9 and observing /state serve 9.9.9).
- iOS: `project.yml` and every `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION`
  occurrence in the generated pbxproj. Android: `versionName`/`versionCode`.
  The Android `About` fallback literal `"0.9.1"` (shown when the PackageManager
  read throws) became a non-version `"unknown"`: a fallback must never claim a
  release number.

Gate: `tools/tests/test_version_consistency.py`, in the host suite on the SOURCE
surfaces and as `--release` before publishing. `--release` reads the SHIPPED
bytes, not the sources: it parses `esp_app_desc` out of `release/boost_gauge.bin`
and out of the merged image at the app-partition offset taken from `flash_args`,
reads the IPA's built `Info.plist` through plistlib, reads the APK's
`versionName`/`versionCode` through `aapt2`, and re-hashes every `SHA256SUMS`
entry against the file it names. It also fails when `version.txt` is not tracked
by git - an untracked copy means a fresh clone has no version file and ESP-IDF
silently falls back to `git describe`, which is the original failure - and when
any superseded version literal survives in code.

Two of the new checks proved themselves non-vacuous while being written: the
tracking check failed on the then-untracked file, and the stale-literal sweep
initially MISSED `"v0.9.5-sim"` because `\b0\.9\.` cannot match after a `v` (both
are word characters); the pattern is now `(?<![\d.])0\.9\.\d+(?![\d.])`.

iOS note: `xcodegen generate` was attempted and ABORTED. In this worktree it
rewrote the root PBXGroup to the worktree's directory name and rehashed the five
web resource file references (35 insertions/35 deletions of unrelated churn). The
four version fields were edited directly instead, which is why the pbxproj diff is
exactly 4 lines. The invariant the gate enforces is that the spec and the
generated project AGREE, not that any particular tool produced it.

Release verification: `idf.py -B build_release build` + `merge-bin` clean;
`tools/test_suite.py` green (13 tests); `test_version_consistency.py --release`
PASS; Android `:app:assembleDebug :app:testDebugUnitTest` 109 tests 0 failures,
with `aapt2` reading `versionName='1.0.0' versionCode='10'` from the shipped APK;
iOS unsigned Release archive (`CODE_SIGNING_ALLOWED=NO` - the only provisioning
profile on this machine is an unrelated tvOS profile expiring 2026-10-03), IPA's
built `Info.plist` reading 1.0.0 (8), binary arm64 (device, not simulator).
Hashes for every artifact are in `release/SHA256SUMS`.

HARDWARE: not run - no board was attached. 1.0.0's firmware is host-built and
simulator-verified only; the converted big-digit cadence A/B and the physical feel
of the overlay UNITS button remain unmeasured on glass. v0.9.7 stays the last
hardware-verified baseline.

### 2026-10-02 — the version gate was itself reviewed (three rounds) before v1.0.0

The guard is the deliverable the user asked for, so its holes mattered more than
its green checks. It was adversarially reviewed (read-only subagents, on the model
the user named) and hardened twice; every reported bypass was reproduced by the
reviewer and then re-reproduced against the fix.

Round 1 - 30 checks, five holes VERIFIED by execution:

1. `release/BoostGauge-ios-app.zip` (the documented `devicectl` install path) was
   never opened - only the IPA was. Forcing the zip to 0.9.9/build 3 and
   regenerating SHA256SUMS still printed PASS. Both iOS packages are now read from
   their built `Info.plist` and cross-checked against each other.
2. The stale-literal sweep skipped every line starting with `#`. That is right for
   Python and wrong for C, where `#` introduces a preprocessor directive:
   `#define ... "0.9.9"` was invisible.
3. No markdown surface was read, so an `AGENTS.md` claiming v0.9.7 - the exact
   incident that motivated the guard - passed. `AGENTS.md`, `docs/release-notes.md`
   and `apps/PARITY.md` are now version surfaces.
4. The superseded-artifact check globbed only `BoostGauge-*-ios.ipa`, so a leftover
   `BoostGauge-0.9.9-android.apk` passed - and the coverage check *required* it to
   be hashed.
5. The `PROJECT_VER` shadow check was a case-sensitive substring on the root
   CMakeLists only; CMake command names are case-insensitive, so
   `SET(PROJECT_VER "0.9.9")` passed. It now scans every CMakeLists in the tree,
   plus `sdkconfig.defaults*` (including `.<target>`) and `$SDKCONFIG_DEFAULTS`.

Round 2 - 41 checks, and the re-review found that round 1's fix was two-sided:

6. Comment detection was a line-prefix test, so `*out = "0.9.9";` - C code that
   merely STARTS with `*` - was skipped, while `static int x = 1; /* was 0.9.5 */`
   and star-prefixed block-comment continuations were wrongly flagged (a false
   POSITIVE that would have failed ordinary development). `code_lines()` now tracks
   block comments and quoted strings and judges a literal on what the compiler sees.
7. Build-number monotonicity was skipped whenever `version.txt` equalled the
   highest tag - i.e. exactly in the tag-first ordering it exists to protect. The
   reference is now the newest tag BELOW the current version.
8. `release/flash.sh`'s write OFFSET was never checked: `0x0 -> 0x20000` stayed
   green, which would flash the merged image over the running app partition.
9. `release/` now has an exact expected set, so a second artifact for the same
   version fails as an unexpected file instead of being silently hashed.
10. Concatenated literals (`#define FW "1.0." "0"`) were invisible; the de-quoted
    line is compared too.

Final state: 45 checks (30 -> 41 -> 45), all falsified rather than assumed -
bumping `version.txt` without rebuilding fails eight checks, and each of the ten
findings above was reproduced against the fixed guard and then restored.

Accepted residual risk (stated, not hidden; the PRIMARY defence is the `--release`
app-descriptor check, this sweep is a secondary source-mode guard):
- `code_lines()` does not model Python triple-quoted strings, so a version literal
  inside a docstring is treated as code. That errs STRICT (a false positive), never
  permissive, and no swept file contains one today.
- A literal split across a line continuation (`"1.0." \` newline `"0"`) is a
  per-line comparison and would not be matched.
- A version with fewer than three components in a filename is not matched by
  `VERSION_IN_NAME`; the exact-expected-set check covers the file either way.

## 2026-10-03 — unit-dependent layout: bounds and anchors

Reported from a flashed board (phone + gauge): bar digits running onto the neon
rings, bar tick numerals over the dyno arc, Night City no longer right-aligned
in kPa. The sim rendered all five themes x three units at the time, so the
breakage was already visible here — it had simply never been looked at across
units. Root cause is one pattern repeated per theme: the psi face is a set of
fixed slots, and each theme bolted on a bespoke "centre the string" fallback for
bar/kPa with no collision test and no shared anchor.

Measured with `boost_gauge_sim --screenshot` + Pillow, on the real renders:

| defect | measured BEFORE | AFTER |
|---|---|---|
| dyno-cell bar dial numerals vs the arc band (inner edge r=177) | ink to **r=183.4**, 6.4 px into the band | **r=172.0**, 5.0 px clear |
| dyno-cell kPa dial numerals | r=178.0 | r=171.4, 5.6 px clear |
| night-city readout right edge, psi/bar/kPa | **339 / 295 / 256** — a 44-83 px jump on unit change | **339 / 339 / 339** |
| night-city psi render | — | byte-identical (211..339 unchanged) |
| big-digit bar/kPa readout | centred on x=0, composition centre ~29 px left of psi's | right-aligned; union right edge matches psi's 356 exactly |
| vault-tec psi render | — | byte-identical (0 px changed) |
| vault-tec bar dial numerals | r=190.1 vs tick ring inner 194 (tight) | ~4.7 px clear |

Fixes: (a) `place_radial_label()` bounds a dial numeral by its far CORNER
against `DIAL_NUM_LIMIT`, used by both `paint_arc_background` and `build_vault`
— a label that already fits does not move; (b) night-city `draw_hud_readout`
and big-digit `update_bigdigit` right-align the bar/kPa string to the same edge
the psi odometer grows left from (`+109`, and `BIG_TENTHS_X +
BIG_DIGIT_INK_HALF` = the tenths slot's measured right ink edge).

Honest notes:
- psi is NOT byte-identical on dyno-cell: its own `-15` and `10` numerals were
  already grazing the band (r=176.7 and 173.4 against 177) and move 5.9/2.9 px
  inward. The audit subagent rejected the "psi is byte-identical" claim in the
  first draft of the comment; the measurement (704 changed px, confined to
  y=333..355) agrees with its derivation. That is a fix to a latent overlap, not
  a regression, and it is scene-build only — the cached background bake, not the
  16 ms per-frame path or the arc/wedge geometry the 60 FPS guard covers.
- vault-tec's bar numerals were TIGHT, not overlapping; the bound moved them
  ~4 px further out of the tick ring.

### Neon: root-caused, measured, deliberately NOT changed

`neon_readout_place()` hangs the sign off the LEADING GLYPH's ink edge, so a
value starting with a wide digit (`0` — which is every bar reading below 1.00,
e.g. `-0.83` in vacuum) is ~22 px wider than one starting with `1` (the psi
`-12.0` the rings were sized against). Measured as extra unit-dependent ink
inside the ring annulus, bar vs psi: segments **+161 px**, tube **+73 px**,
marquee **+0** (marquee was and is clean; psi is clean in all three).

A "clamp the composition half-width" fix was implemented and REVERTED: it traded
left-side intrusion for right-side (segments +161 -> +75, but tube +73 -> +205),
i.e. it moved the problem rather than removing it, and left the block visibly
off-centre. The honest fix is a design decision (a narrower readout for the ring
layouts, or ring radii that clear the widest composition), and it needs eyes on
the glass — the new panel is the tool for that. Do not re-land the clamp.

### New harness: interactive sim panel

`./sim/build/boost_gauge_sim --stream` (host-only; frames on stdout, commands on
stdin) + `python3 tools/sim_panel.py` -> http://127.0.0.1:8787/ : live gauge
image, theme/unit/layout/font/preset, pressure slider + number, organic and
fast-sweep demo waveforms, TPMS scenario, and a Save-screenshot button. It drives
the same `boost_theme_set_*`/`boost_page_*` entry points the settings UI does, so
it cannot render a lie. `tools/tests/test_sim_panel.py` covers it in the host
suite (skips when the sim is not built). This is the class of bug it exists to
catch: batch screenshots existed, but nobody rendered the unit matrix.

## 2026-10-03 (second round) — converted-unit readouts are odometers

Reported from the flashed board: on several themes the bar/kPa number "shifts
around depending on how many digits are displayed and whether there's a negative
sign", worst on Big Digit, where even the width of an individual digit moved it.

The first round (above) right-aligned/centred the string per theme. That fixed
the cross-unit placement and introduced this: the string was laid out from the
font's per-glyph ADVANCES, so adding an integer digit, adding the sign, or (on
Alvida's proportional digits, 45 px for '1' against 81 px for '0') changing any
single digit moved every glyph in the number.

Root cause, stated plainly: **PSI is stable because its slot positions are a
function of a character's PLACE IN THE NUMBER, not of the string's width.** The
converted formats were laid out as strings with a shared anchor. Fixed by giving
each affected theme a derived slot grid whose anchor is one of its own psi slots,
so the converted face inherits the odometer property and reuses psi geometry
wherever psi has a slot.

|theme|anchored on|digit pitch|point|fraction pitch|sign|
|---|---|---|---|---|---|
|dyno-cell (arc)|`VALUE_ONES_X` -27|43 (`VALUE_DIGIT_PITCH`, = `VALUE_ONES_X - VALUE_TENS_X`)|`VALUE_DECIMAL_X` 9|36 (`VALUE_FRAC_PITCH`)|leading digit - 32 (psi's own -59/-102)|
|vault-tec|`VAULT_ONES_X` -12|24 (`VAULT_PITCH`, the mono advance)|`VAULT_DOT_X` +12 = ones + pitch|24|leading digit - 24 (psi slot 0/1/2)|
|big-digit|right `BIG_TENTHS_X + BIG_DIGIT_INK_HALF` = +123|81 (`BIG_VAL_DIGIT_CELL` = `BIG_SLOT`)|`BIG_VAL_DOT_CELL` 50|50|leading cell - `BIG_MINUS_EDGE_GAP` - `BIG_MINUS_W`/2|

Big Digit is the exception on anchoring, forced by geometry: psi's own worst case
is "-15.0", whose minus ink already reaches face x -205 of a 466 px face. A kPa
"-103" at psi's 81 px pitch needs sign + three integer digits and lands at -286,
off-screen, so its cells stay fixed-pitch but the block is anchored on its right
edge instead. Big Digit's cells also had to be changed from `LV_TEXT_ALIGN_LEFT`
to `LV_TEXT_ALIGN_CENTER`: with a fixed cell width a left-aligned narrow glyph
sits at the left of its cell (the '1' in "1.34" measured 14.5 px out of place).

Measured stability: seven pressures (-12, -3, 0, 3, 5, 9, 19.5 psi) per theme per
unit, reading the ink-run centres in the readout band of real sim renders. Every
slot is stationary; only the ink CENTRE of a slot wobbles by up to 2.5 px as the
digit changes, which is glyph asymmetry inside an advance-centred slot and is
exactly what PSI already does. Screen-x slots:

|theme|unit|hundreds|tens|ones|point|tenths|hundredths|
|---|---|---|---|---|---|---|---|
|dyno-cell|kPa|120|163|206|-|-|-|
|dyno-cell|bar|-|-|206|241.5|278|314|
|vault-tec|kPa|-|196.5|220.5|-|-|-|
|vault-tec|bar|-|-|220.5|244.5|268.5|293|
|big-digit|kPa|-|234.5|315.5|-|-|-|
|big-digit|bar|-|-|103.5|169|234.5|315.5|

(`dyno-cell bar`'s tenths and hundredths merge into one 75 px ink run centred at
296 in every render; `kPa 34` merges its tens and ones likewise. The slot
positions above are read off the cases where they separate.)

**PSI is byte-identical.** The committed HEAD binary and the new one were built
side by side and all 5 themes x 4 sim states rendered with each: **0 differing
pixels** in all 20 renders. The arc change is a pure refactor of the psi branch
(the cell writes moved into `arc_set_cell()`) plus a new non-psi branch; vault and
big-digit psi paths are untouched. This matters because psi is the 60 FPS
reference path.

Deliberately NOT changed, with the reason:

- **night-city** — its psi slots are 52 px digit-to-digit and 40 px around the
  point, so bar's hundredths would land at +122. The readout object's right edge
  is `HUD_READOUT_OBJ_X2` 117 (LVGL clips a widget's draw to its coords) and the
  reticle bracket sits at `HUD_BRACKET_X` 126, so pinning the point clashes with
  the bracket; the only clash-free alternative is right-anchoring, which moves
  the whole number 52 px on a unit change. Its current defect is small — the '.'
  (advance 435) and '-' (551) against a digit's 829 shift the run by ~8.6 px —
  and the cure costs more than the disease. Open, needs a design decision.
- **neon** — its readout is a centred uniform-pitch block by design, so it
  re-centres when the digit count changes. Same class as above, and it is also
  the theme with the unfixed ring-annulus intrusion; both want one design pass
  with the panel open.

## 2026-10-03 — TPMS unit marks are content-sized

The TPMS page's unit mark (`main/boost_tpms_ui.c:make_unit_label()`) was built
with `lv_obj_set_width(label, 66)` and LVGL's default `LV_LABEL_LONG_WRAP`, left
at whatever height the host's font metrics produced. The reported symptom (the
top-left wheel's `bar` cut on its right, the bottom two wheels' cut at the top)
could not be reproduced in any render — the panel, `--tpms normal`, and the
psi/bar/kPa matrix all give four pixel-identical `bar` marks 5-7 px clear of the
wheel art — but the box was a real latent clip: the left wheels' right-aligned ink
ended on exactly x=120, which is the box's own right edge, and the height was
host-derived, so a one-pixel rounding difference in advance or line box is a
shave. Fixed structurally rather than cosmetically: the label is now sized to its
own text (never wraps) with the height pinned to `lv_text_get_size()`'s line box,
and positioned from the VALUE label's own `lv_obj_get_coords()` so the two can
never disagree. `TPMS_UNIT_DY` is now a true pixel gap below the value's measured
box instead of a hardcoded 24 px that assumed the value font's line height. PSI
stays hidden and its render is byte-identical (0 differing pixels).

## 2026-10-03 — Dyno Cell true-black face

`dynoTrueBlack`, mirroring Night City's `hudTrueBlack` exactly (NVS `dyno_black`,
`/themes` + both `/themes/config` transports, web, iOS, Android). The renderer
reads it through `arc_face_color()` at the two places the arc face colour is
chosen: the cached background canvas fill and the scene root. Measured in the
panel: the dominant face colour goes (8,8,8) -> (0,0,0) and back. Like Night
City's, it is read at scene build, so a toggle lands through the scene rebuild a
`/themes/config` PUT already performs. The sim panel gained a `dynoblack on|off`
command and a Dyno Cell control so it can be eyeballed before flashing.

On 2026-12-16, a simulator comparison showed that the 60%-opacity track
darkened from `#101818` to `#101410` over the black face. In True Black mode,
`paint_arc_background()` now preblends the track over the normal face using
LVGL's RGB565 blend. LVGL still antialiases the edges against the actual face.
At zero pressure, the top and right track samples measured `#101818` in both
modes for psi, bar, and kPa. The normal frames were byte-identical to the
previous build and True Black still produced a `#000000` face. The panel
regression fails against the previous build on track color. These are
simulator results.

## 2026-10-04 — the panel was serving a pre-build sim

Reported as "was the sim not updated? it still appears the exact same". It was
not the firmware. `tools/sim_panel.py` supervises its `--stream` child for
CRASHES only: `_supervise()` spawned once and then blocked in `proc.wait()`, so a
panel started before a `cmake --build` kept streaming the old binary forever. The
panel on :8787 had been up since 23:00:46 while the last sim build was 23:16:54,
i.e. every render it served predated the whole layout round. This is the harness's
worst failure mode: **a stale render is indistinguishable from a change that did
not work**, which is exactly how it was read.

Fixed in the supervisor: it now polls the binary's mtime while the child runs and
respawns on a change (skipping the 0.5 s crash backoff, which exists for crash
loops, not rebuilds). `/state` gained `simBuiltAt`, `rebuilds` and the page's
status line shows the sim's build time and any auto-restart, so stale-vs-current
is visible without asking. `tools/tests/test_sim_panel.py` now drives a real
panel, bumps the binary's mtime, and requires the respawn AND that the panel comes
back serving (19 checks). The first run of that test failed on the comeback check
— the restart left a dead window because `rebuilds` is incremented before the
respawn — which is a reminder that the test is doing real work.

Rule: after `cmake --build sim/build`, either the panel restarts itself (now) or
you restart it. Never read "unchanged" off a panel you have not confirmed is
serving the build you just made.

## 2026-10-04 — kPa was stable but parked left of centre

Board report: "kpa numbers are sitting super far to the left on dyno cell and
vault tec? super far from centered." The odometer pass had pinned the kPa units
digit on psi's ONES slot, which is where psi's ones digit sits only because psi
has a `.0` to its right. kPa has no decimal point, so its block is just as wide
as its digits and nothing balances the empty right side.

Measured ink centres, face centre 233 (dyno psi's own mean is -3.9, vault's is
+0.5 — i.e. both psi faces are centred):

| value | dyno-cell kPa BEFORE | AFTER | vault kPa BEFORE | AFTER |
|---|---|---|---|---|
| `-83` | -59.5 | -5.5 | -34.5 | -4.5 |
| `0` | -27.0 | +27.0 | -12.5 | +17.5 |
| `34` | -48.0 | +6.0 | -24.5 | +5.5 |
| `134` | -61.0 | -13.0 | -36.0 | -6.0 |
| **mean** | **-48** | **+3.6** | **-29** | **+3.1** |

Fix: a format WITH no decimal point anchors its units digit on a new
`VALUE_KPA_ONES_X` 27 (arc) / `VAULT_KPA_ONES_X` 18 (vault) — the anchor that puts
the block's mean optical centre over the kPa range onto psi's own mean optical
centre, derived as `pitch * 0.727 - psi_mean` (0.727 is the mean half-cell count
over a 1..4-cell range). bar keeps psi's anchor: it HAS a decimal point, and
sharing psi's point/ones slots is exactly what stops its digits from jumping when
the unit is switched. Stability is untouched — the slots are still a function of
the digit's place in the number; only where the block sits moved.

Tradeoff recorded: kPa's block still drifts with the digit count (a single `0`
now sits +27 on the arc against psi's +9 at atmosphere) because a fixed anchor
plus a variable-width block cannot be centred for every value at once. That is
inherent, and the same reason psi's own number moves between `5.0` and `-12.0`;
what matters is that the MEAN is now on the dial centre instead of 48 px left.
The lesson for the guard rails: stability and centring are two separate
requirements, and satisfying one does not imply the other.

big-digit had the same defect MIRRORED, found by measuring rather than by
report (the board report named only dyno-cell and vault-tec): it is right-anchored
on psi's tenths ink edge, so a fractionless block that is only as wide as its
digits sat far RIGHT — a lone `0` measured +82 px and the mean +22.8 against psi's
own +2.1. It now uses `BIG_VAL_KPA_RIGHT_X` (psi's edge - 21) for a fractionless
format and keeps psi's edge for one with a decimal point, exactly like the arc and
vault. After: `-83` -12.5, `0` +61.0, `34` +20.0, `134` -19.0, mean +12.4.

Scope check: bar is BYTE-IDENTICAL on every theme (0 changed pixels over 4 states
on dyno-cell, vault-tec and big-digit) because the new anchors are selected only
when the formatted string has no decimal point, and psi is byte-identical on all
five themes. The kPa change is confined to the fractionless path by construction,
not by luck.

## 2026-10-04 — the converted readout's second fraction digit, and big-digit kPa's anchor

Board-reported, two items in one message.

**(1) "on dyno cell, in bar, the tenths and hundredths digits are too close
together, and overlap in some cases."** Reproduced exactly: `VALUE_FRAC_PITCH`
36 is psi's point-to-tenths step, sized for the narrow decimal MARK beside the
ONE fraction digit psi prints, and never exercised past it. Bar prints two, and
this font's ink here is 39-41 px - wider than the pitch. dyno-cell bar's tenths
and hundredths rendered as a SINGLE 75 px ink run: 78 px of glyph in 75 px of
space, i.e. ~3 px of overlap. Every fraction digit after the first now continues
on `VALUE_DIGIT_PITCH` 43, psi's own digit-to-digit pitch, so the first fraction
digit still lands on psi's tenths slot. Exact ink gaps after the fix (1 px
splitter): `0.00` 9 / 10 / 4, `0.34` 9 / 10 / 3, `1.34` 9 / 10 / 3, `-0.83`
5 / 9 / 10 / 4 - the decimal keeps its 9-10 px because it is a mark, and the
digits are 3-4 px apart against psi's integer digits' 4-5 px.

Vault-Tec measured and left alone: a mono font on a uniform `VAULT_PITCH` 24
gives 2-3 px digit gaps already, which is that theme's own convention, and there
is no overlap. night-city and neon lay out from the font's advances, which
cannot overlap by construction.

**(2) "on big digit, can you have it be centered on the point halfway between
the ones an[d] tens place digits when in kpa?"** `BIG_VAL_KPA_RIGHT_X` is now
`BIG_SLOT` (81), which puts the ones/tens BOUNDARY on the dial centre: the cells
are right-anchored one BIG_SLOT-wide cell at a time, so the ones cell spans
[0, 81] and the tens [-81, 0]. Verified per-cell on the sim renders - the ones
digit's ink centre is +40.0 and the tens -41/-42 in EVERY value (odometer holds;
a new hundreds digit or the sign is tacked on outside the pair), and the 2-digit
case is exactly symmetric. Consequence, deliberate and worth knowing: a 1- or
3-digit kPa now sits ~40 px off centre (`0` +40, `34` -2, `134` -41, `-83` -33),
because the anchor is the digit pair, not the block. This is the user's explicit
choice of anchor; the earlier psi-mean-matched edge (psi's edge - 21) remains the
rule for dyno-cell and vault-tec, whose spans are 1-4 cells of integer digits.
bar keeps the psi edge - it has a decimal point and shares psi's point/tenths
geometry, which is what stops its digits jumping on a unit change.

Scope, isolated against a HEAD binary built side by side rather than asserted:
psi is 0 changed pixels on all five themes, and vault-tec, big-digit, night-city
and neon are 0 changed pixels in bar and kPa. Only dyno-cell bar (the intended
fraction fix) and big-digit kPa (the intended anchor) differ.

Surface check: the defect is firmware-only, which is also evidence for which
surface was reported. The web mirror draws the fraction as ONE natural-advance
string (`drawFixedDecimal`, web/app.js), and a proportional font's advances
cannot overlap, so bar's tenths/hundredths are clean there. The firmware's fixed
36 px slot is what collided. The mirror's big-digit fractionless anchor also
differs by design - it centres the whole block, which agrees with the new
ones/tens anchor for the 2-digit case and differs by ~40 px for 1- and 3-digit
values. That is a pre-existing approximation (the web already lays its readout
out from canvas font metrics rather than the firmware's pixel slots), flagged
rather than changed unilaterally: re-anchoring it also re-derives its
auto-sizing extents, a design change the user has not seen.

## 2026-10-04 — dyno-cell bar: the tenths digit on the dial centre, and a build trap

Board request: "on dyno cell with bar units, can you position it so that the
tenths place is centered?" psi's tenths slot is 45 px right of the dial centre,
which is what left the bar block reading as pushed right. The bar readout is now
psi's own slots TRANSLATED by `VALUE_BAR_SHIFT` (-45) so the tenths lands on the
centre. The translation is uniform, so nothing about the internal spacing
changes - the point keeps its 36 px gap to the tenths and the digits their 43 px
pitch; only where the block sits moves. Measured cell ink centres, all four sim
states: ones -72.0, point -36.5, tenths **+0.0**, hundredths +43.0, and for the
negative case the sign a complete 17 px minus at -105.0 (the same width psi's own
minus measures, so it is not clipped by the readout container, whose left edge is
118 and whose measured margin is 2 px). Ink gaps 5 / 9 / 10 / 4 - unchanged, as a
pure translation must leave them. psi returns early on its hand-tuned slots and
kPa passes `shift = 0`, so neither is touched.

**The trap, recorded because it silently invalidated a verification run.** To
isolate a change I build a baseline binary by copying the working source aside,
`git checkout --` the file, building, saving the binary, restoring the source and
building again. That second build was a NO-OP: `cp` restored the source and the
recompile landed in the same second as the baseline build, so the timestamp
comparison saw the object as up to date. The binary left on disk was HEAD's, the
panel was serving the pre-change layout, and the "isolation matrix" compared HEAD
against HEAD - it would have reported 0 changed pixels everywhere and looked like
a clean result. Caught by measuring the rendered cells (they were the OLD
positions) and then confirming the binary's mtime had not moved. Lesson: after
any rebuild that a measurement depends on, assert the artifact's mtime CHANGED
(`touch` the source first), never assume the build produced a new file. The panel's
mtime watcher was not at fault - there was no new mtime to see.

Headroom check for that translation, since it moves the whole bar block 45 px
left inside `ARC_READOUT_W` 230 (±115, LVGL clips a widget to its coords). The
firmware clamps the range (`clamp_psi_min` / `clamp_psi_max`, and
`gauge_config_valid`: psi_min in [-30, -1], psi_max in [5, 40]), so the widest
converted readouts are bounded and all still fit: bar's worst is psi_min -30 ->
`-2.07`, a 1-integer-digit format whose minus ink reaches -112.5 (2.5 px inside
the edge); psi's own worst stays `-40.0` at -111.5; kPa's is `-207`, sign ink at
-99.5. The container therefore needs no widening - but the bound is load-bearing:
a range clamped wider than psi_min -30 / psi_max 40 would clip a minus or a
hundreds digit, so re-derive this if those clamps ever move.

## 2026-10-04 — v1.0.0 reissued: the published artifacts now carry the layout rounds

User request: rebuild the binaries and replace the 1.0.0 release with the fixed
ones, plus a release-note line for the Dyno Cell true-black option. The version
stayed 1.0.0 by explicit instruction (same tag, replaced assets) — the two builds
are indistinguishable by file name or by the version they report, so `SHA256SUMS`
is the only way to tell them apart. That is called out in `release/README.md`
(which is also the published GitHub release body), `docs/release-notes.md` and
`AGENTS.md`.

Rebuilt from the branch tip in three parallel slices — firmware / iOS / Android —
with the coordinator owning the assembly, the gates and the publication.

| artifact | bytes | sha256 |
|---|---|---|
| `boost_gauge.bin` | 2,677,744 | `8befb0f9…caffde25` |
| `boost_gauge_merged.bin` | 2,808,816 | `3cd27eba…130de354` |
| `bootloader.bin` | 22,576 | `b6bf34ec…007c739c` |
| `BoostGauge-1.0.0-ios.ipa` | 1,305,755 | `759c2f36…636e424a3` |
| `BoostGauge-ios-app.zip` | 1,305,471 | `37e9dca3…f8d21319` |
| `BoostGauge-android-debug.apk` | 61,339,732 | `c0eca976…4d645ab5` |

Evidence actually observed:

- **Firmware**: `idf.py -B build_release build` + `merge-bin`; app image `0x28dbf0`
  (36% of `ota_0` free), merged image written to `0x0` with `dio / 80m / 16MB`;
  `esp_app_desc` version `1.0.0` in BOTH the app image and the merged image (at
  merged offset `0x20020`). `partition-table.bin`, `ota_data_initial.bin` and
  `flash_args` came out **byte-identical** to the 2026-10-02 cut; the bootloader
  differs only because it embeds a build timestamp (`Oct 3 2026 23:22:27` — it was
  correctly not rebuilt by an app-only change), which is why its hash moves while
  its bytes do not. `merge-bin -o` resolves RELATIVE paths against the build
  directory, so the output path must be absolute.
- **The shipped firmware really carries the web fixes** (the end-to-end check for
  the recorded "web edits shipped stale" failure): 8 gzip members decompress out
  of `release/boost_gauge.bin` and the two largest contain `dynoTrueBlack`,
  `pressureUnit` and `arcReadoutDisplayPsi`.
- **iOS**: unsigned arm64 device Release archive (Xcode 26.3,
  `CODE_SIGNING_ALLOWED=NO`, no provisioning profile installed), `Info.plist`
  1.0.0 (8); the built executable, the IPA's copy and the `.app` zip's copy hash
  identically, and neither archive carries stray `__MACOSX`/`.DS_Store` entries.
- **Android**: clean `:app:assembleDebug :app:testDebugUnitTest` — 109 tests, 0
  failures; `versionName 1.0.0` / `versionCode 10` / `minSdk 29` read from the
  SHIPPED apk via `aapt2`; the release copy is `cmp`-identical to the build output.
- **Gates**: `test_version_consistency.py --release` **45/45 PASS** (shipped bytes:
  the firmware descriptor, the merged image at the `flash_args` offset, the IPA and
  the `.app` zip, the APK, and every `SHA256SUMS` digest) and `tools/test_suite.py`
  **14/14 PASS**.

Two process notes worth keeping:

1. **A rebuild is only evidence if the binary on disk actually changed.** The
   baseline/restore recipe can recompile in the same second as the baseline and
   silently leave HEAD's binary in place (hit earlier the same day during the
   dyno-cell bar work). This reissue asserts it: the coordinator regenerated
   `main/generated_web_assets.c` through `tools/embed_web.py` while the firmware
   build's CMake configure was in flight, so the firmware slice had to prove the
   compile postdated that write — the object's mtime (14:52:56) is newer than the
   source's (14:52:18), and the regeneration produced an empty `git diff`. Benign,
   but only because it was checked rather than assumed.
2. **Concurrent builds starve the simulator.** The iOS suite run alongside the
   firmware and Android builds reported
   `GaugeMirrorWebViewTests/testCanonicalMirrorRendersVisibleCanvasOffline` failing
   on an empty `gaugeCanvas.toDataURL()` — a WKWebView process that never came up
   inside its 6 s + 6 s window on a 4-core machine under load, not a wrong render.
   Re-run ALONE with the machine idle: **8/8 pass, TEST SUCCEEDED**. The two
   `ViewModelTests` timezone failures are the known pre-existing ones. Never read a
   loaded-machine simulator failure as a product regression without an isolated
   re-run.

HARDWARE: still not run — no board was attached. 1.0.0 remains host-built and
simulator-verified; **v0.9.7 is the last hardware-verified baseline**.


## 2026-10-04 — pressure display reference (REL / ABS) and a three-page settings overlay

User request: "add an option for displaying either atmospheric or absolute ... based on
reading the bmp280 for reference", surfaced on the web UI, both apps and the physical gauge;
split the physical settings overlay into a connections page and a units page "accessible by
scrolling just like scrolling from the QR code, and with a third page indicator"; move the
two toggles "closer together and centered as opposed to the triangle layout"; and extend the
web SIM to walk the settings pages before flashing.

### What the reference is

`absolute = gauge + atmospheric`. The baseline needs no new sensor work: `boost_sensors.c`
already computes gauge psi as `map_abs - ambient`, so absolute mode displays the MAP sensor's
absolute manifold pressure and the BMP280 ambient is exactly the right reference. New module
`main/boost_pressure_ref.[ch]` owns it, NVS key `press_abs`, `/themes` key `pressureAbsolute`
(default false = Relative), parsed by BOTH config transports. `main/boost_sensors.c` now
aliases the single `BOOST_STANDARD_ATM_KPA` constant instead of carrying its own literal, so
the sensor fallback (101.325 kPa) and the display reference cannot drift.

Ordering is the load-bearing detail: the shared +-0.1 psi fold runs FIRST in gauge psi, then
the reference is added, then the unit conversion. A sample folded flat to 0.0 displays as
exactly 14.7 psi absolute, so in-band jitter cannot move the readout.

### Overlay: three pages, centred pairs

Pages are 0 QR, 1 Connections (OBD BLE, APP BLE), 2 Units (UNITS, REL/ABS); a horizontal
swipe steps one page in the DIRECTION OF THE DRAG with wraparound (left = forward), the
vertical swipe still changes theme (superseded 2026-10-05: a vertical drag on the overlay now does nothing), a fresh tap still dismisses, and the indicator is three
dots with the active one lit. Measured on the rendered pages: the pair lands at x 83..212 and
253..382, y 150..279 (130 px squares, 40 px gap, symmetric 83 px outer margins), and the lit
dot's centre moves 214.5 -> 232.5 -> 250.5 (18 px spacing) across pages 0/1/2.

The reference button is labelled `REL/ABS`, NOT `PRESSURE` or `GAUGE/ABS`, and that was a
measurement, not a guess: parsing LVGL's own `lv_font_montserrat_24` glyph advance table,
"PRESSURE" is 133.1 px and "GAUGE/ABS" 148.7 px against the button's 118 px label box
(`QR_BTN_SIZE - 12`) — both overflow — while "REL/ABS" is 106.8 px, the same width class as the
already-proven "OBD BLE" (113.1 px). The secondary line runs at `lv_font_montserrat_20`, so it
carries the full words rather than abbreviations: "RELATIVE" 99.9 px, "ABSOLUTE" 111.8 px. Its
square lights (glow + LED) only while absolute mode is on, and the secondary line always names
the current mode. (The first cut of this row shipped the label "ATM/ABS" with abbreviations; the
terminology round below renamed both.)

### Isolation: the psi render path is provably untouched

A baseline binary was built side by side whose ONLY difference is `main/boost_gauge.c` at HEAD
(everything else identical), then both binaries rendered 5 themes x 3 units x 4 states
(-12.0 / 0.0 / 5.0 / 19.5 psi) through the `--stream` command path:

    dyno-cell 0/0/0   vault-tec 0/0/0   night-city 0/0/0   big-digit 0/0/0   neon 0/0/0   (psi/bar/kPa)
    -> 60 renders, 0 differing pixels in relative mode

In absolute mode the same comparison changes pixels on every theme (dyno-cell 21388,
vault-tec 12537, night-city 30747, big-digit 35074, neon 93321 over the four states), which is
the feature being live rather than the layout moving. The mechanism is `boost_pressure_ref_display()`
returning its input with NO arithmetic when the mode is off.

Rendered proof of the conversion itself (dyno-cell, psi, 5.0 psi fixed reading): atmospheric
readout `5.0` with dial numerals `-15 / 0 / 5 / 8 / 10`; absolute readout `19.7` with dial
numerals `-0.3 / 14.7 / 19.7 / 22.7 / 24.7` and `PEAK 19.7`. The zone word stays `BOOST`/`VAC`
in both, because the zone decision is gauge-relative and keeps the fold-only call.

Web mirror, checked in a real browser against `tools/mock_server.py`: the Range page's
`#pressureAbsolute` control offers exactly `Relative` / `Absolute`; in absolute mode the
cockpit canvas paints `13.0 PSI` while the zone headline still reads `VAC`, and the dial
numerals relabel to `-0.3 / 14.7 / 19.7 / 22.7 / 24.7` (relative: `1.1 PSI`, dial
`-15 / 0 / 5 / 8 / 10`). The conversion function itself is drift-free and was checked
directly in-page: `boostDisplayPsi(5.0)` = 5 in relative mode, 19.6923 in absolute (=
5 + 101.3 x 0.145037738), and `neonZoneDisplayPsi` still delegates to the fold-only
`arcReadoutDisplayPsi`.

### Test coverage added or re-pinned

`tools/test_pressure_ref.c` (built by `sim/CMakeLists.txt` as `test_pressure_ref`, run like its
siblings `test_units_format`/`test_neon_geom`) pins the two load-bearing properties over
[-30, 40] psi step 0.01 in all three units: 63009 passthrough compares proving relative mode
is a byte-for-byte passthrough, and the fold-before-reference ordering with quoted strings
(`0.0 -> 14.7`, `5.0 -> 19.7`, `-12.0 -> 2.7`, the atmosphere tick -> 14.7 psi / 101 kPa). It
also pins the fallback ladder (non-positive, `ambient_is_fallback` and NaN all land on the
standard atmosphere) and the override precedence used by the sim.

`tools/tests/test_readout_deadzone.py` had SEVEN source-text pins at the exact call sites this
change rewired, so it failed. It was re-pinned to the new contract rather than weakened
(46 -> 51 checks, all passing), and it gained the invariants that matter most here: the
firmware zone colour/id must NOT contain the reference transform, the web zone helper must not
route through `boostDisplayPsi`/`refAdjustedPsi`, `boostDisplayPsi` must compose
`refAdjustedPsi(arcReadoutDisplayPsi(psi))` (fold first), and vault must take the reference
while still skipping the fold.

Host suite 14/14 (`tools/test_suite.py`, 18.94 s). Firmware `idf.py build` clean:
`boost_gauge.bin` 0x28e5a0 (2,678,176 B), 36 % of `ota_0` free — 922 B above the 1.0.0 release
image, consistent with one setting plus one module. iOS `xcodebuild test` 110/112 with the two
known pre-existing `ViewModelTests` timezone failures. Sim panel `tools/tests/test_sim_panel.py`
44 checks (pages pairwise pixel-differ, lit dot found and moved, `ref abs` repaints an OPEN
overlay page, `atmosphere` changes the absolute render, a restart re-asserts both).

### Two harness traps hit again, worth recording

1. **A rebuild that did not happen.** The first baseline build reused a stale `/tmp/simbase`
   and CMake refused to write it; because the recipe had already checked `boost_gauge.c` back
   to HEAD, the working tree sat with the reverted renderer for one step. Any baseline recipe
   must be trap-protected (`trap 'cp back' EXIT`) so a failure cannot leave the tree reverted,
   and it must assert a FRESH build directory.
2. **A frame reader that loses sync.** The first isolation harness dropped its partial-frame
   buffer between capture points and then misparsed every later frame, reporting "no frame"
   instead of a wrong comparison. A BGFR reader must keep its buffer across reads and resync on
   a bad magic (exactly what the panel does).

HARDWARE: still not run — no board was attached. The reference's live behaviour on the real
BMP280 (baseline stability in the enclosure, whether the psi last digit needs any smoothing)
remains a hardware-verification item, as does the new overlay page geometry on the glass.

### 2026-10-04 (later) — review round: two defects the render matrices could not see

Both were found by read-only reviewers comparing the clients against the firmware's own
fold policy, and neither was reachable from the coordinator's pixel matrices because the
test VALUES never landed in the window that exposes them.

1. **Web folded two things the firmware deliberately does not fold** (`web/app.js`).
   `boostDisplayPsi()` applies the ±0.1 psi readout fold, and four PEAK sites plus both dial
   tick numerals were routed through it. The firmware formats every theme's peak with
   `fold_deadband = false` (the documented "peak / max-hold readouts stay RAW" guard) and
   `boost_pressure_ref_format_tick()` passes `false` by construction, so a session peak or a
   tick in (0.05, 0.1] rendered "0.0" instead of "0.1" — and with `psiOverboost` = 0.1 (legal:
   the range validation accepts anything > 0) the dial painted "0" instead of "0.1".
   WHY THE MATRIX MISSED IT: the isolation sweeps used psi ∈ {-12, 0, 5, 19.5} and the default
   overboost, and a peak only grows to the values the sweep itself set — so nothing ever
   evaluated a value inside the band's upper half. The matrix was extended to
   psi ∈ {0.06, 0.07, 0.09, 0.11, 0.14} across 5 themes x 3 units and re-run: the FIRMWARE is
   byte-identical there too (75 renders, 0 px), which is what proved the defect was web-only.
   Fixed call shapes, now the written rule: `boostDisplayPsi` (fold-first) only for
   current-reading readouts (arc drawFixedPsi/drawFixedPressure, neon, HUD, big-digit);
   `pressureText(refAdjustedPsi(peak))` for peaks (all five themes, vault already);
   `pressureTickLabel(refAdjustedPsi(psi))` inside `boostTickLabel`;
   `signedPressure(refAdjustedPsi(low/peak))` for the settings Logs summary extremes. Verified
   in-page at the band edge: readout 0.07 → "0.0" (fold retained), peak 0.07 → "0.1",
   tick 0.1 → "0.1" / bar "0.01", and in absolute 14.7 / 14.8 / 14.8 — plus a rendered check
   with `psiOverboost` = 0.1, where the dial now carries the 0.1 flag beside -15/0/5/10.

2. **Cold boot in absolute mode baked the wrong scale** (`main/main.c`). `boost_page_create()`
   ran BEFORE the first sample, so the dial numerals — baked once, never re-derived per sample —
   used the standard-atmosphere default while every readout used the measured ambient. A real
   BMP280 at 98-103 kPa is 0.2-0.5 psi away, i.e. several display counts in psi and ~3 counts in
   kPa, persisting for the whole session until a theme/unit/reference rebuild. Fixed by taking
   the sample first and seeding the reference before the scene build:
   `boost_pressure_ref_update(next_sample())` ahead of `boost_page_create()`. The host harness
   cannot reproduce this by construction — the sim's `atmosphere` command drives the same
   override the bake reads — so it is recorded as a source-level invariant, and the sim's
   `atmosphere` command now rebuilds the scene for the same reason (verified: with the fix,
   switching 95 → 101.325 kPa in absolute mode moves 2166 px on the dial, not just the readout).

Both reviews also confirmed the areas they could falsify were clean: numeral-site coverage on
both sides, zone/geometry purity (`neon_zone_rgb`/`neon_zone_id`/`neonZoneDisplayPsi` keep the
fold-only call), fold-before-reference ordering everywhere, the overlay's paging/row mapping and
deferred-toggle rebuild, the NVS load/persist path, the `/themes` and `/state` format-string ↔
argument pairing (60 specifiers / 60 arguments, audited positionally), and that no reference
value reaches the wire.

Re-verified after the fixes: `test_pressure_ref` PASS (63009 compares), `test_units_format`
PASS, `test_neon_geom` PASS, `--qr-test` PASS (3 pages), `tools/tests/test_sim_panel.py` 44
checks, `tools/test_suite.py` 14/14, `idf.py build` clean.

## 2026-10-04 (later) — terminology: the mode pair is RELATIVE / ABSOLUTE, not "atmospheric"; and Vault-Tec's bar decimal lands on the box centre

### The terminology was wrong, and the user was right to challenge it

The feature shipped calling its two options "Atmospheric / Absolute". The user asked whether
that was the correct terminology. It is not: the standard pair for this axis is **relative (or
gauge) pressure** vs **absolute pressure** — `psig`/`psia`, "barg"/"bara" — and "atmospheric"
names the *reference value*, not the mode. Worse, it collides with the atmospheric baseline this
very feature adds (`atm` is also a unit of pressure), and the physical button's caption read
`ATM/ABS`. So it was also ambiguous on the glass.

Renamed to **Relative / Absolute** across every surface: the physical overlay button (caption
`REL/ABS`, state line now the full words `RELATIVE` / `ABSOLUTE` at Montserrat 20), the web
Range page option label and its hint text and save toast, the iOS Range picker, the Android
Range dropdown and its save message, the sim panel's Reference radios, and the sim's stream
command (`ref rel`, with `ref atm` now rejected outright — no alias shim).

`Relative` was chosen over the equally standard `Gauge` for two measured reasons: `GAUGE/ABS`
measures **148.7 px** against the physical button's 118 px label box (it overflows at 20 px too,
123.9 px), so `Gauge` would have forced an invented caption; and "gauge" already names the
device, so a button reading "GAUGE" on a boost gauge would read as the *device* mode. Everything
else keeps its existing name, because it was already accurate: the row stays **Pressure
reference**, and everything that names the BASELINE keeps `atmosphere` — `atmosphere <kpa>`,
`BOOST_STANDARD_ATM_KPA`, `boost_pressure_ref_atmosphere_kpa()`, "measured atmosphere",
"Calibrate MAP to ATM". The zone word `ATMO` (VAC/ATMO/BOOST) is a different axis and is
untouched. No identifier, JSON key or NVS key changed: `pressureAbsolute`, `press_abs`,
`boost_theme_pressure_absolute()` are all still correct.

Re-verified after the rename: web assets regenerated (226995 gzip bytes, idempotent, check
repeated on the regenerated .c by decompressing rather than grepping); Android **115 tests / 0
failures** + `assembleDebug` BUILD SUCCESSFUL; iOS **115 tests / 113 passed / 2 failed**, both
the known pre-existing `ViewModelTests` timezone failures; sim panel **44 checks** plus a live
round trip (`ref abs` -> `/state ref=abs`, `ref rel` -> `ref=rel`, `ref atm` rejected).

### Vault-Tec + bar: the decimal point now sits on the box centre

User request: "on Vault Tec when using bar units ... move the readout such that the decimal
point is centered in that box". The vault readout object is 146 px wide and centred on the face,
so the box centre is slot 0 of the field's 24 px mono pitch. bar had been anchored on psi's ones
slot (`VAULT_ONES_X` -12), which parked the point at **+12** — a visible half-cell right of
centre — and, more tellingly, diverged from the web mirror, which has always drawn the vault
decimal at x = 0 (`drawFixedDecimal(..., 0, 120)`). The fix anchors bar on `VAULT_BAR_ONES_X`
(-24) so the point lands on 0; bar can never outgrow that anchor because the psi range's 40 psi
ceiling is 2.76 bar and even the absolute reference's +14.7 psi reaches only 3.77, so the field
is sign + one integer digit + point + two decimals, landing on -48, -24, 0, +24, +48.

Measured with the `--screenshot` path (which re-renders the whole tree, so the readout is live —
the `--stream` frames are NOT suitable for readout-geometry work; verified below), vault-tec,
`gauge_boost` frame, bar:

    build A (HEAD) ink runs: 210..231  241..248  259..278  282..303
    build B (fix)  ink runs: 198..219  229..236  247..266  270..291
    best-fit shift = 12 px left over the band (160 residual AA px; every other shift 648+)
    decimal point (the w8 run): centre 244.5  ->  232.5   FACE / BOX CENTRE = 232.5

The whole-frame diff is confined to **x 198..303, y 346..373** — the readout row — so nothing
else on the face moved. Isolation against the same HEAD baseline binary, same screenshots:
**psi: all four gauge frames byte-identical; kPa: all four byte-identical; bar: all four differ**
(the intended change). This is the mirror divergence the earlier rounds' notes had left open for
the vault readout; the web needed no change, the firmware moved to the web's anchor.

A harness note worth keeping: the `--stream` path renders the vault readout from a stale state —
a 48 px gross shift of the cell anchor produced a byte-identical `--stream` frame, while the
same binaries differ under `--screenshot`. Any future readout-geometry measurement must use
`--screenshot` (or the live panel), never blind `--stream` diffs.

## 2026-10-04 (later) — pre-v1.1.0 independent review: four confirmed defects, the harness gaps and the mode-naming cleanups

PR #4 (`feat/pressure-units`, `8f48e92..3a8d1ae`) was reviewed by four independent
read-only slices before the v1.1.0 cut. Four defects were confirmed against the source and are
fixed in this round; each names its file and the invariant it restores. The measured evidence
for every item is the coordinator's post-fix verification — **pending here**; no number is
asserted from this round and no test is claimed to have run.

### Confirmed defects

- **The arc PEAK cache key did not include the reference** (`main/boost_gauge.c`). The
  `PEAK x.x` label is cached and re-formatted only when its inputs move; in absolute mode the
  text is a function of the peak psi AND the effective reference
  (`boost_pressure_ref_psi()`), so a held peak never re-rendered as the BMP280 ambient drifted.
  INVARIANT: the arc peak cache key must include the reference, not the peak value alone.
- **The neon psi readout folded twice** (`main/boost_gauge.c`). `neon_layout_readout_units()`'s
  psi branch re-applied the shared ±0.1 psi fold to a value the reference path had already
  folded, so a reference-adjusted sample landing inside the band was cut a second time.
  INVARIANT: the fold has exactly ONE definition (`boost_readout_display_psi()`) and the psi
  branch folds exactly once — it now calls the fold-free `boost_neon_layout_readout_raw()`,
  keeping RELATIVE mode byte-for-byte the pre-change renderer.
- **Web converted-unit dial ticks kept trailing zeros** (`web/app.js`). The bar/kPa dial-tick
  renderer emitted values the firmware's `boost_units_format_tick` trims (`1.10` where the
  firmware prints `1.1`). INVARIANT: tick numerals trim trailing zeros and psi ticks stay
  integer — the documented cosmetic exception, matching on both sides.
- **The theme previews used the standard atmosphere in absolute mode**
  (`apps/android/BoostGauge/app/src/main/java/com/boostgauge/app/ui/components/CanonicalGaugePreview.kt`,
  `apps/ios/BoostGauge/BoostGauge/Support/GaugeMirrorWebView.swift` and
  `apps/ios/BoostGauge/BoostGauge/ViewModels/ThemesViewModel.swift`, which now fetches `/state`
  for the ambient).
  The canonical-preview payload omitted the reference, so an absolute preview fell back to
  101.325 kPa instead of the measured `/state.sensors.ambientKpa` and disagreed with the
  dashboard. INVARIANT: every preview payload carries the ambient reference so absolute
  previews render the measured baseline.

### Harness gaps fixed

- **The passthrough test guarded the module, not the renderer** (`tools/test_pressure_ref.c`).
  Its 63,009 compares call the reference module and diff it against `boost_units_*`; no renderer
  is linked, so reverting any of the ~20 boost-side call sites in `main/boost_gauge.c` to the raw
  formatter would drop the reference silently with the suite green. The file's own claim was
  corrected, and a real call-site guard was added as `tools/tests/test_pressure_ref_sites.py`
  (registered in `tools/test_suite.py`): every live readout, PEAK label and dial tick in
  `main/boost_gauge.c` must route through `boost_pressure_ref_*`, with three documented
  post-reference exceptions. INVARIANT: a numeral that bypasses the reference fails the suite.
- **Checks that could not fail.** Three: `tools/test_pressure_ref.c` compared a deterministic
  function with itself under a "the wire is never touched" label (deleted);
  `tools/tests/test_web_api_contract.py` PUT `"yes"` while the flag was already true, so ignore
  and coerce both passed (now PUTs false, then `"yes"`, and asserts it stays false);
  `tools/tests/test_sim_panel.py` sent an out-of-range page while already at the last page (now
  starts at page 0). Each was proven to fail on a doctored copy of the code it guards.
- **`--qr-test` page-2 content** (`sim/main.c`): the self-test asserted only the page index and
  wrote the Units frame, so a page-2 build reusing page 1's widgets still passed; it now asserts
  the three page frames render differently before reporting PASS.
- **Dead-zone test's whitespace-exact JS pin** (`tools/tests/test_readout_deadzone.py`): a
  `web/app.js` source pin required exact whitespace and failed on any reformat; it now matches
  structurally while still proving the fold-before-reference call order, and the file gained a
  global one-band check (exactly one `BOOST_READOUT_DEADBAND_PSI` in firmware and one
  `ARC_READOUT_DEADBAND` in web, and no bare `0.1` band literal at any fold site).

### Mode-naming cleanups

The overlay's caption is `REL/ABS` and the mode pair is RELATIVE / ABSOLUTE; `atmosphere`
names only the BASELINE value. Stale comment forms were corrected in `sim/README.md`,
`main/boost_page.c`, `main/boost_page.h` and `sim/main.c`; a grep of the whole tree finds no
remaining place where `ATM`/`atmospheric` names the MODE (the survivors are the atmospheric
BASELINE value, the retired-label record, and the `ATMO` zone word, which is a different axis).

The `/logs` contract sentence was reconciled with the code: the reference never alters a wire
VALUE — `/state.psi`, the `/logs` JSON psi and the `/logs.csv` columns stay gauge psi — while
the client UIs may display those log numerals reference-adjusted (`AGENTS.md`, `apps/PARITY.md`).

### Measured evidence (coordinator, post-fix, tree at this commit)

- **RELATIVE psi byte-identity holds after the fixes.** Side-by-side sims: this tree vs a
  detached worktree at `3a8d1ae` (the pre-fix commit), `--screenshot` for all five themes:
  **35/35 frames byte-identical** (`gauge_vac/atmo/boost/over` + `tpms_normal/stale/disconnected`),
  0 differing.
- **The neon double fold was observable and is gone.** Scoped host harness: the psi branch's new
  shape `boost_neon_layout_readout_raw(fold(v))` equals the old `boost_neon_layout_readout(v)`
  for 3530 samples across [-30,+30] psi (so RELATIVE is untouched), while a reference-adjusted
  0.06 psi renders `0.1` on the raw path and `0.0` on the old double-fold path.
- **Firmware build:** clean, `boost_gauge.bin` 0x28e8e0 (36% free). The only warnings are the two
  pre-existing `cJSON_Delete` const warnings in `main/boost_app_ble.c`.
- **Host suite:** 15/15 (the new `test_pressure_ref_sites.py` is registered; 14 before this round).
  C host tests: `test_pressure_ref` PASS (63,009 compares), `test_units_format` PASS (14,002),
  `test_neon_geom` all assertions pass. `--qr-test` PASS including the new
  `page frames distinct: OK`.
- **Web tick parity:** the new `pressureTickLabel` was swept against `boost_units_format_tick`
  (and a float32 emulation of it) over -30..40 psi at 0.1 psi steps for bar and kPa: **0
  mismatches**; psi ticks unchanged. Assets regenerated, idempotent, **227,287 gzip bytes**
  (md5 7991f9fbcad316199ba9623f81158c2a), and the committed blob was re-checked by decompression.
- **Apps:** Android `testDebugUnitTest` BUILD SUCCESSFUL **115/115** + `compileDebugKotlin` OK;
  iOS `GaugeMirrorWebViewTests` **9/9** (including the new real-WebKit ambient-fold test) and
  ViewModelTests passing except the **2 pre-existing timezone failures**, reproduced at base
  `3a8d1ae`. Preview equality checked numerically against the real `web/app.js` functions:
  absolute numerals now match the dashboard hero exactly (was up to 0.48 psi apart).

**HARDWARE: not run — no board attached.** Every measurement above is host/simulator evidence.
v0.9.7 remains the last hardware-verified release.

## 2026-10-05 — two shipped-but-inert behaviours: panel rotation never applied, and the apps' timezone contract

### Screen rotation was a dead setting on this hardware (user-reported against v1.0.0)

The user set Screen rotation on v1.0.0, restarted as the toast instructed, and the glass
did not move. It never could: the value was stored (NVS `rotation`), echoed in `/themes`,
validated by `PUT /themes/config` (and the BLE mirror), and handed to the display adapter
— which **refuses to rotate this panel**. `boost_display.c` registers the display as
`ESP_LV_ADAPTER_PANEL_IF_OTHER` (QSPI/CO5300), and for that interface the vendored adapter
only logs `SPI rotation is not handled by adapter; use esp_lcd_panel_swap_xy/
esp_lcd_panel_mirror in panel init` (`display_manager.c:897-902`) while
`lvgl_bridge_v9.c:1408-1410` forces `need_rotate = false`; its only rotation
implementation is the PPA SRM path, `#if CONFIG_SOC_PPA_SUPPORTED` — ESP32-P4 silicon,
absent on the S3. The panel is 466x466, so even the adapter's 90/270 logical dimension swap
was identity. No `esp_lcd_panel_swap_xy`/`mirror` call existed anywhere in `main/`, and no
regression-ledger row or hardware gate ever covered the setting: it was introduced
2026-07-26 (`37339b4`, "… screen rotation") purely as `.rotation = rotation_setting()` on
the adapter profile, and the sim ignores rotation entirely, so nothing could have caught
it host-side. Two smaller falsehoods rode along: `themes_config_put`'s comment claimed the
response carries `restartRequired` (it returns the plain `/themes` payload), and
`boost_display_push_bitmap`'s guard comment described panel coordinates as equal to LVGL
coordinates "only at rotation 0".

Fix (repo-owned code only; the adapter is not ours to edit): `boost_theme_panel_orientation()`
maps the persisted quarter turn to `esp_lcd_panel_swap_xy`/`esp_lcd_panel_mirror`, the
visible-window gap, and the matching touch flags, and `panel_new()` applies it after
`esp_lcd_panel_init()` (which rewrites MADCTL) and before the display registers. The
adapter profile now stays `ESP_LV_ADAPTER_ROTATE_0` — a non-zero value there only swapped
logical dimensions and demanded a third full-size frame buffer this pipeline does not have.

**The touch mapping was the trap, and a tap simulation did not settle it on the first try.**
`bsp_touch_new()` forwards only `touch_flags` (it ignores the adapter rotation), so the touch
frame has to be rotated with the panel. The composed flags are the **inverse** of the panel
turn composed with the rotation-0 baseline — not the forward turn: copying the panel flags
straight onto touch is wrong at **every** rotation, **24 of 24** sample taps (the panel flags
are never the required composed inverse).

The trap inside the trap: `esp_lcd_touch` applies its flags in a fixed order — `mirror_x`,
then `mirror_y`, then `swap_xy` (`esp_lcd_touch.c:91-104`) — and mirror and swap do **not**
commute, so a swap-first model is the inverse composition. The guard's first version applied
swap first and therefore validated a transposed 90/270 touch pair: with the helper patched to
the driver's real order (and the firmware untouched) the simulation failed at 90 deg, and
under the corrected model the shipped pair was **12 of 24** taps wrong. Caught in the
pre-merge review, fixed the same day: `flags_apply()` now mirrors both axes before swapping,
and the 90/270 mirror pairs are transposed relative to the first implementation. **Neither
mapping has had a glass run** — host-only in both directions.

`tools/test_panel_orientation.c` simulates a tap per rotation (project the drawn logical point
to the glass with the panel turn, invert the rotation-0 calibration to get the controller's
report, require the flags to return the original point), re-derives the visible-window coverage
from the flags and gaps (a transposed mirror axis or a gap left on the wrong side fails), and
pins rotation 0 to the vendor geometry. Proven to fail on a doctored mapping both ways:
transposing the 90 deg mirrors fails the first simulated tap, and reverting the helper to the
swap-first order fails against the fixed firmware. PASS with 34 checks on the real table.

Gap arithmetic, which is the remaining glass-only unknown: the CO5300 GRAM is 480x480 and
the visible area is 466x466 inset `(6, 0)` by the vendor init, so a mirrored axis puts the
inset at the far side (`8`/`14`) and `swap_xy` exchanges which axis takes which inset. The
boot log now prints the applied orientation and gap
(`panel up at 80 MHz QSPI, orientation N deg (swap=… mx=… my=… gap=…)`) so a single serial
line confirms or refutes it. `boost_display_push_bitmap()` still refuses while rotation ≠ 0
(conservative: the rotated direct push has no glass run yet, so GIF playback keeps the
bounded LVGL deviation).

**HARDWARE: not run — no board attached.** The rotation mapping is host-verified only; the
visible-window offset at 90/180/270, the touch alignment on glass, and the cadence/tear
guard under rotation are open hardware items.

### The iOS timezone failures were a two-convention disagreement, and the epoch send has to retry

Two `ViewModelTests` failures (`testSettingsViewModelSyncTimezoneSendsNoEpoch`,
`…ApplyTimezoneOptionPostsTimeThenSavesConfig`) assert `XCTAssertNil(body["epochMs"])` —
"the gauge RTC is the time authority" — while `SettingsViewModel.syncTimezone()`
(`:665`) and `saveTimezoneCustom()` (`:691`) send the phone epoch. The firmware does not
require it (`main/boost_web.c:585-598`: `timezoneOffsetMinutes` is required, `epochMs` is
optional; an epoch-less body routes to `boost_model_set_timezone()`, and a present epoch
against a valid DS3231 more than 5 minutes away returns 409 `clock_rejected`). Both apps'
comments claiming "the firmware /time route requires epochMs … tz-only bodies 400 with
invalid_time" were false.

How it happened: 2026-08-25 round 3 logged "clock sync sent the phone epoch when the
DS3231 RTC must stay the time authority" as a bug and fixed it zone-only; 2026-08-27
(`183f53a`) removed the epoch from iOS and added those two assertions; 2026-08-28
(`d1e9e14`) re-added the epoch to **both** apps under the false premise and flipped
Android's tests to assert its presence, leaving iOS's assertions untouched — red ever
since (reproduced at base `3a8d1ae`). iOS was the only platform that failed because only
iOS's suite pinned the no-epoch contract; Android sent the epoch *and asserted it*
(`GaugeApiTest.kt:129-131`, `SettingsViewModelTest.kt:165`), and the web has always sent it
(`web/app.js:3974`, the deliberate browser-Sync-calibrates-the-RTC path per AGENTS.md).

Resolved by user decision as the middle path, with both behaviours preserved: the apps send
the epoch (so a board with an unset RTC gets seeded — zone-only cannot do that) and, when
the gauge answers **409 `clock_rejected`**, retry the identical body without `epochMs` so
the timezone still lands. iOS does it in the shared `postTimezone` choke point; Android
inspects the raw status before `parse`. Tests: iOS assertions flipped to require the epoch
plus a 409-fallback case; Android gained
`timeSyncClockRejectionRetriesWithoutEpoch` and a renamed
`timezoneSyncAppliesLocallyThenSendsTimezoneAndEpochOnExplicitSync`; the misleading
"firmware REQUIRES epochMs" comments are gone. The full Android unit suite is green
(116 tests, 0 failures; 24 of them in the three touched classes); the web's clock-sync
button is unchanged (it is a clock action with its own `clock_rejected` message).

### 2026-10-05 (later) — the force-clock recovery path, and the BLE parity break it exposed

The user asked how clock syncing actually works and pushed back on one consequence of the
2026-08-17 guard: with a readable DS3231, an epoch more than 5 minutes away is *rejected*,
so an RTC that is genuinely wrong cannot be corrected by any sync — the documented recovery
was to pull the RTC battery (the web's own error message said so). Decision: keep the guard
for automatic syncs, add an explicit force/reset path.

`boost_model_set_time(..., bool force)` now skips the disagreement comparison when forced,
logs `clock FORCED from client: overriding DS3231 by N ms` on serial, and still applies the
plausibility floor (`BOOST_RTC_EPOCH_MIN_MS`) and still writes the RTC — the write clears
OSF, so the corrected time becomes the new authority. `PUT`-shaped validation on both
transports: `force` must be a bool (non-bool → 400 `invalid_force`) and must accompany an
epoch (otherwise 400 `invalid_time`). The plausibility floor is not bypassable: a forced
below-floor epoch is still 400 `time_not_set`.

**A third shipped defect surfaced while wiring it.** `route_time_post()` in
`main/boost_app_ble.c` required `epochMs` (`if (!cJSON_IsNumber(epoch) || !cJSON_IsNumber(tz))
→ 400 invalid_time`) while the HTTP handler treats it as optional. So the zone-only 409 retry
added earlier the same day answered **400 over BLE — the companion apps' primary transport** —
meaning the timezone was still lost and the user still saw a sync failure on exactly the path
the retry existed to fix. The BLE route now mirrors the HTTP semantics field for field.
`tools/tests/test_gatt_contract.py` gains a body-parity check that extracts the BLE function
body: the pre-existing "BLE routes are a subset of the HTTP control plane" check compared only
path+method, which is precisely why a body-shape divergence could not be seen.

**And a silent-downgrade class in the same handler.** A present-but-wrong-typed `epochMs`
(e.g. `true`) failed `cJSON_IsNumber`, so the request silently took the timezone-only branch —
a clock sync downgraded to a zone write with no error. Both transports now answer 400
`invalid_time` for a wrong-typed `epochMs`/`timezoneTz`, the same rule as `pressureUnit`
(a present-but-wrong-typed field is a client bug, not an absent one). The mock server mirrors
all of it (`tools/mock_server.py` `handle_time_post`), and the new contract cases assert each
shape — including that the mock's own boolean-epoch case is a 400, which is how the
silent-downgrade was caught.

Surfaces: the web Time-sync panel gains a confirmed **Force clock** button and its
`clock_rejected` message now points at it instead of telling the user to pull the battery; iOS
and Android gain the same secondary, destructive-styled **Force clock** action behind a
confirmation, and their ordinary 409 path now reports that the zone was saved but the gauge's
clock was rejected (>5 min off) and names the recovery action. `apps/PARITY.md` row 5 and the
clock guard rails carry the contract.

Evidence: `test_gatt_contract.py` 63/63, `test_web_api_contract.py` 239/239 (mock-backed, so
the shapes are exercised over HTTP, not just grepped), firmware build clean (`0x28ef30`, 36%
free, regenerated dashboard embedded — verified by decompressing the asset array out of
`main/generated_web_assets.c`), Android 121/121, host suite 15/15. iOS `ViewModelTests`: a
control run of the same class on the base commit (`origin/main` = `6960a58`) reports **exactly
the 2 known timezone failures**, while this branch reports **0 assertion failures** (63 started
vs 60 at base: +2 force tests, +1 fallback). Two of this branch's runs had a random handful of
tests "never report" because the iOS *test host* crashed mid-class (`nw_socket_connect … No
route to host` from the app process, always in the Themes/preview tests, a different set each
run, 0–5 per run, and 0 in the base control) — a load-dependent simulator flake, not a
failure: no `XCTAssert` failure in any run, and the individual tests pass in isolation. Quote
it as such rather than as a clean sweep.

**HARDWARE: not run.** The forced path's serial line and the RTC OSF-clearing write are
unverified on glass.

## 2026-10-05 — v1.1.1 release (panel rotation, the apps' timezone sync, the force-clock path)

PR #5 merged to `main` as `2034a3b` (touch-flag mapping corrected in pre-merge review,
`c6d67f5`), then the release commit: `version.txt` 1.1.1, iOS `project.yml` 1.1.1/10 with the
generated pbxproj regenerated by `xcodegen` (it was stale at 1.1.0/9 and would have shipped the
old version), Android 1.1.1/12, `apps/PARITY.md` row 9, `AGENTS.md`'s "Current release", a
`docs/release-notes.md` section and a rewritten `release/README.md`, plus fresh artifacts.

Evidence: host suite 15/15. Source version gate 20/20 — it caught `AGENTS.md` still naming
`v1.1.0` on the first run, which is the check doing its job, not a formality. Release gate
(`test_version_consistency.py --release`) 45/45 against the shipped bytes: `esp_app_desc.version
= 1.1.1` at offset `0x30` in `boost_gauge.bin` and `0x20030` in `boost_gauge_merged.bin` (the
`ota_0` offset plus the descriptor offset), the IPA's `Info.plist` 1.1.1/10 read from inside the
IPA, the APK's `versionName`/`versionCode` from `aapt2 dump badging`, and every `SHA256SUMS`
digest re-hashed. The merged image was additionally verified byte-identical to the individual
partition files over its two slices and exactly `0x20000` bytes larger than the app image.

Artifacts: app 2,682,656 B (`0x28ef20`, 36 % free), merged 2,813,728 B, bootloader 22,576 B
(unchanged), partition table 3,072 B, `ota_data` 8,192 B, IPA 1,326,417 B, `.app` zip
1,326,081 B, APK 61,392,096 B.

**HARDWARE: not run.** No board was attached, so the release ships under the explicit honesty
banner (`release/README.md`, `docs/release-notes.md`). The rotated panel's visible-window insets
at 90/180/270, touch alignment under rotation, cadence/tear under rotation, and the forced-path
serial line with the OSF-clearing RTC write all remain glass items; `v0.9.7` is still the last
hardware-verified release.

## 2026-10-05 — the settings overlay's gesture state machine (board report: "I can't swipe on the settings page")

**Report.** After flashing v1.1.1: "I can't swipe on the settings qr page?? It just takes me
out of the settings and changes themes?? Swiping in the settings pages has always been
finicky but now it's just broken?"

**Three defects, all in the overlay's gesture bookkeeping** (`main/boost_page.c`), not in the
gesture geometry and not in the rotation/touch work that shipped in v1.1.1 — `boost_page.c` is
byte-identical between v1.1.0 and v1.1.1, so the reported behaviour was reachable in both. Each
maps to a sentence of the report:

1. **A drag was dismissed as a tap unless it classified as a swipe.** `qr_click_cb()` only
   swallowed the trailing `CLICKED` when `s_qr_swipe_suppress` was set, i.e. only for a drag
   that crossed `SWIPE_MIN_PX` (48 px) *and* won one of the two axis-ratio tests. A 20-47 px
   background flick — past the 12 px tap slop, short of the swipe threshold — classified as
   neither branch, set no latch, and fell straight through to `qr_click_cb()` → `hide_qr()`:
   **"it takes me out of settings"**. (So did a 45°/ambiguous drag of any length: the two ratio
   tests leave a dead cone between 38.7° and 51.3°, and an unclassified drag dismissed.)
2. **The origin and the one-shot latch outlived the gesture.** The drag origin was seeded only
   by a `PRESSING` and only when `s_qr_press_tracking` happened to be false, and
   `s_qr_drag_classified` was cleared only by `show_qr()`/`qr_goto_page()`/`hide_qr()`. After a
   tap on a square (`qr_swipe_press_cb` seeded it and nothing cleared it) or after a vertical
   (theme) classification — which never routes through `qr_goto_page()` — both stayed set. The
   next background drag was then measured from the **previous gesture's touch-down point**
   (a 20 px flick classifying as a 200 px one, i.e. an accidental theme change: **"it changes
   themes"**) and, because `s_qr_drag_classified` was still latched, `qr_pressing_cb()` returned
   early for the rest of it and for every later gesture: the overlay stopped stepping pages and
   stopped dismissing — **"now it's just broken"**.
3. **`show_qr()` clobbered the in-flight gesture.** It cleared `s_qr_press_tracking`,
   `s_qr_drag_classified` and `s_qr_swipe_suppress`, but it is also the mid-drag rebuild path
   (`qr_step()` → `qr_goto_page()` deletes and re-creates the overlay to step a page). A swipe
   that stepped a page therefore re-armed the classifier for the remainder of the same drag
   (a slow 300 px swipe could step two pages) and dropped the latch the release needs to swallow
   its `CLICKED`.

**Fix — one rule: one gesture = one touch-down.**

- `qr_gesture_begin()` seeds origin + clears both one-shot latches; called from the overlay's own
  `PRESSED` (`qr_press_cb`, newly registered) and from every square's `PRESSED` (now registered
  once, centrally, in `qr_make_square()` instead of at four call sites; the old
  `qr_swipe_press_cb()` is deleted). The `PRESSING` fallback still seeds when a `PRESSED` was
  never delivered.
- `qr_gesture_end()` (RELEASED, via the new `qr_release_cb`) drops the origin + the
  classification latch, and the CLICKED handlers call `qr_gesture_reset()` for the two
  release-consumed latches. `qr_gesture_end()` deliberately does NOT clear them: `CLICKED`
  arrives after `RELEASED` and that callback decides whether this was a drag. (Getting that
  order wrong was the first cut of this very fix — it cleared `s_qr_drag_seen` too early and the
  harness caught it immediately.)
- A drag is not a tap by either route: `s_qr_drag_seen` is set as soon as the gesture moves past
  the 12 px tap slop (`TAP_SLOP_PX`), and `qr_click_cb()` swallows for it exactly as for
  `s_qr_swipe_suppress`. Page-0 tap semantics and the overlay now agree.
- `show_qr()` touches no gesture state; the state is reset at the gesture boundaries and when
  the overlay closes (`hide_qr()`, `boost_page_create()`, and the host open hooks).

**The documented behaviour is unchanged**: a horizontal drag still steps one page in the
direction of the drag with wraparound, a vertical drag does NOTHING on the overlay (it used to
change the theme; removed by user decision, see the subsection below), a fresh tap
still dismisses, and a drag starting on a square still feeds the same classifier: a
classified drag steps the page instead of toggling, and (after the review round below) a 12-47 px
drag no longer toggles either.

**Verification (failing before → passing after, same assertions).** The host hooks used to
bypass the classifier entirely (`boost_page_qr_swipe_left()` called `qr_step()` directly), so
`--qr-test` never exercised a single gesture. `main/boost_page.c` now exposes
`boost_page_qr_press/move/release/drag/drag_unseeded`, which call the *same* point-free
functions the LVGL callbacks call (`qr_gesture_begin`/`qr_drag_update`/`qr_release_cb`/
`qr_click_cb`) — never a copy — and the swipe hooks are routed through them. New assertions in
`./sim/build/boost_gauge_sim --qr-test DIR`: a 40 px flick must not dismiss; a vertical flick
must change NOTHING (the face captured with the overlay down must be byte-identical afterwards),
keep the overlay, and be followed by a swipe that still steps exactly one page; and a flick whose
`PRESSED` was never delivered must step one page rather than inherit the previous origin. Measured on the pre-fix
source with the same harness: **2 failures** in this first harness revision ("a 40 px drag dismissed the overlay", "overlay
lost on the unseeded flick" — 4 once the harness gained the switch and one-gesture assertions, see the review round below); post-fix: **0 failures**, alongside the pre-existing page-matrix,
wraparound, toggle-persistence and tap-dismiss assertions. Host suite 15/15
(`test_gesture_constants.py` included — the pinned thresholds and both ratio expressions are
byte-identical, only their call sites moved).

**HARDWARE: not run.** The report came from glass, so the failure is real, but the fix's own
run is host-only: the same pressure/rotation caveat as v1.1.1 applies, and the flick
classification on glass (touch sampling rate, real finger arcs) is unmeasured.

### 2026-10-05 (later) — review round on the overlay fix: the switches, the mid-drag rebuild, and the dispatch wiring

A dedicated read-only review subagent re-derived the change and its LVGL model. Verdict **ship**
with three items; all three are now closed.

**1. The switches did not apply the new rule (minor, fixed).** `qr_click_cb` (the overlay
background) swallowed a short drag, but the four square callbacks still gated on
`s_qr_swipe_suppress` alone — so a 12-47 px flick that *started* on OBD BLE / APP BLE / UNITS /
REL/ABS still toggled the setting. That was pre-existing behaviour rather than a new regression,
but it contradicted both the rule this change establishes ("a drag is not a tap, by either
route") and the sentence above, which claimed a square-origin drag never toggles. All five
dismiss/toggle sites now gate on `s_qr_swipe_suppress || s_qr_drag_seen`.

**2. The mid-drag rebuild comment was false, and the exposed hook could still double-step (nit,
fixed properly).** `qr_goto_page()` commented that "only the origin is dropped" while calling
`qr_gesture_end()`, which cleared the one-shot latch too; the protection it described actually
came from LVGL (`lv_obj_delete` of the pressed overlay runs `obj_indev_reset()` →
`lv_indev_wait_release()`, so no further `PRESSING` is dispatched — `lv_indev.c:1196`), and the
public host hook `boost_page_qr_move()` could therefore still reproduce a two-page step. The
state machine is now self-sufficient: the rebuild calls `qr_gesture_rebuild()` (origin only, latch
kept) and `qr_drag_update()` consults `s_qr_drag_classified` **before** its seeding fallback, so
one gesture = one action whatever the rebuild does. Pinned by the new `--qr-test` assertion that
sends two further move samples after a page-stepping flick and requires the page to stay put.

**3. The LVGL dispatch wiring was unverified (nit, closed).** The harness drives the production
state machine and classifier, but not the event *registrations* — the actual fix — so deleting
one would have left `--qr-test` green. `tools/tests/test_gesture_constants.py` now pins, in
source: the three gesture callbacks registered on the overlay and in `qr_make_square()`,
`qr_gesture_rebuild()` (not `qr_gesture_end()`) in `qr_goto_page()`, `show_qr()` touching no
gesture state, and the both-latch rule in all five dismiss/toggle callbacks. Doctored to prove it
bites: removing the overlay's `PRESSED` registration → 1 FAIL; reverting either `qr_click_cb` or
one switch callback to the swipe latch alone → 1 FAIL each; clean source → 25/25.

**The reviewer's LVGL-order re-derivation was a negative result, which is the useful kind:** the
patch's model is correct against the vendored LVGL 9 — `LV_EVENT_PRESSED` goes to the hit object
(and `LV_OBJ_FLAG_PRESS_LOCK`, set by default on every object with a parent, keeps
`PRESSING`/`RELEASED`/`CLICKED` on that same object for the whole gesture), which is why a press
starting on a square never reaches the overlay's own `qr_pressing_cb` and why registering the
gesture callbacks inside the square factory is the right shape.

**Refreshed evidence.** Pre-fix source with the extended harness: **4 failures** — "a 40 px drag
dismissed the overlay", "overlay lost on the unseeded flick", "a 30 px drag starting on a switch
changed the unit", "two steps' worth of movement in one gesture re-stepped". Post-fix: **0
failures** across 11 assertions (page matrix, wraparound, toggle persistence, tap dismiss, short
drag, switch short drag, switch tap still toggles, switch flick steps without toggling, vertical
flick theme change, post-flick swipe, one page per gesture). Guard 25/25 with the doctoring proof
above; host suite 15/15; firmware rebuilt clean (0x28efa0, 36 % free).

**Still HARDWARE-unverified**, and now with a named risk the review surfaced: if a real CST9217
tap commonly moves ≥12 px before release, that tap is now treated as a drag (the overlay could
only be dismissed by a still finger). That is the deliberate meaning of the 12 px tap slop — the
same rule page 0 has always used — but it is a glass measurement, not a host one.

### 2026-10-05 (later still) — user decision: a vertical drag on the settings overlay does nothing

Board follow-up after the gesture fix: "remove the changing theme while overlay is open, not sure
why that was documented behavior." Fair — the overlay's vertical→theme branch was documented as
intended in the 2026-10-04 three-page row, but it never had an affordance: the theme sits behind a
fully opaque black cover, so the only visible effect of a vertical flick was that a slightly
diagonal swipe appeared to "change themes" for no reason. That is also what made the stale-origin
defect read so badly.

`qr_drag_update()` now has no vertical branch at all: a vertical drag on the overlay is a drag (it
sets `s_qr_drag_seen`, so it neither dismisses the overlay nor toggles a switch it started on) and
it acts on nothing. The gauge's own vertical theme swipe on page 0 (`finish_press` →
`apply_theme_delta`) is unchanged — `apply_theme_delta()` is still live, just no longer reachable
from the overlay. AGENTS.md rows 188/191, `docs/gui-guide.md` and the 2026-10-04 row above carry
the correction.

Evidence, and the reason the removal is pinned rather than trusted: the harness assertion was
inverted FIRST (a vertical flick must leave the face captured with the overlay down
byte-identical) and run against the unmodified firmware, where it failed exactly once — "a
vertical flick on the overlay changed the theme face" — then passed after the branch was removed
(`--qr-test`, 11 assertions, 0 failures). `tools/tests/test_gesture_constants.py` additionally
asserts that `qr_drag_update()` never mentions `apply_theme_delta`, so a future edit cannot quietly
bring the theme swipe back: 26/26, and the new check was doctored to confirm it fails when the
branch is restored. Host suite 15/15; firmware rebuilt clean (0x28f000, 36 % free).

**HARDWARE: not run** — unchanged from the fix above.

## 2026-10-05 — v1.1.2 release: the settings overlay's gesture state machine

Firmware-only release (no dashboard or companion-app source change; the app artifacts are
re-cut because the version surfaces move together). The three defect rows and the review rounds
above are the substance; this row records the release itself.

**Version hygiene caught its own drift again.** The source gate failed 3/20 mid-bump — "every iOS
pbxproj MARKETING_VERSION matches version.txt", "project.yml and generated pbxproj agree",
"iOS build number agrees" — because the checked-in pbxproj was still 1.1.1/10 until
`xcodegen generate` regenerated it from the bumped spec. That is precisely the drift that once
shipped a downgraded app, so the failure was the guard working; after regeneration the source
gate is 20/20.

Evidence: release gate **45/45** over the shipped bytes — `esp_app_desc.version = 1.1.2` at offset
`0x30` of `boost_gauge.bin` and `0x20030` of the merged image, the IPA's `Info.plist`
(1.1.2 / build 11) read from *inside* the IPA, the APK's `versionName`/`versionCode` from
`aapt2 dump badging`, `release/README.md` naming the version, `flash.sh` agreeing with
`flash_args` on mode/freq/size, and every `SHA256SUMS` digest re-hashed over all 10 shipped
files. The merged image's four slices were verified byte-identical to the individual files and
it is exactly `0x20000` bytes larger than the app image. Host suite **15/15**; overlay harness
**0 failures / 12 assertions** (pre-fix source: 4 failures); gesture-constants contract
**26/26** with five checks doctored to prove each one fails when reverted.

Artifacts: app **2,682,816 B** (`0x28efc0`, 36 % of `ota_0` free, +160 B over v1.1.1 — a
firmware-only gesture change), merged **2,813,888 B**, `bootloader.bin` / `partition-table.bin` /
`ota_data_initial.bin` **byte-identical to v1.1.1** (checksums unchanged), IPA **1,326,418 B**,
`.app` zip **1,326,082 B**, APK **61,392,100 B**. Android unit tests were deliberately not run:
no app source changed.

**HARDWARE: not run.** No board was attached, so the release ships under the explicit honesty
banner (`release/README.md`, `docs/release-notes.md`). The glass acceptance step for this one is
the overlay itself: horizontal flick steps a page, sub-48 px flick leaves it open, a swipe after
any flick still steps, a short flick on a switch does not flip it while a tap does, and a
vertical flick on the overlay does nothing — with the named risk that a real CST9217 tap
drifting ≥12 px now reads as a drag (page 0's own tap slop). Everything v1.1.1 left open
(rotated-panel insets/touch at 90/180/270, cadence/tear under rotation, the forced-clock RTC
write) is unchanged by this release and still unmeasured on glass. `v0.9.7` remains the last
hardware-verified release.

## 2026-10-05 — the overlay's BLE squares never repainted after a tap

Board report on v1.1.2: *"The BLE buttons don't seem to respond to taps. I can tap them plenty of
times and nothing happens. Only when switching pages away and switching back do they reflect any
changes."*

Diagnosis: the toggle WAS applied (which is why a page round-trip showed it), but the overlay never
repainted. `show_qr()` bakes each square's glow, its status LED and its ON/OFF line from
`boost_obd_enabled()` / `boost_app_ble_enabled()` **at build time**, and nothing else ever repaints
the overlay — the 16 ms gauge path is gated on `s_qr_active`. The deferred applier
(`qr_toggle_apply_cb`) rebuilds the scene for the unit cycle (`req 4`) and calls
`qr_goto_page(s_qr_page)` for the reference toggle (`req 5`), but the two BLE branches simply
applied the state and returned, so the button sat stale until a page step rebuilt the overlay.
Nothing repainted the square in the meantime — the panel looked dead.

NOT a v1.1.2 regression: `git show 2a4ce13:main/boost_page.c` (v1.1.1) shows the identical applier
and the identical tap callbacks, so v1.1.0/v1.1.1 have the same behaviour. It was masked before only
because the overlay's swipe defects dominated the reports.

Fix: the applier ends every fall-through branch with `qr_goto_page(s_qr_page)` — the same in-place
turnover the reference toggle uses, on the same page (a toggle never appears to navigate).

Evidence (host):
- `--qr-test` gained three witnesses and all three reproduce the report on the unfixed source:
  `OBD square still reads "OFF" after its own tap (the overlay did not repaint)`, `the OBD tap left
  the overlay pixels unchanged (the square never repainted)` and `APP BLE square reads "OFF"
  (link 1) after its own tap` — the rendered ON/OFF line is read back from the BUILT widget and the
  frames around the tap are diffed. **3 failures before** (re-verified against origin/main's
  `main/boost_page.c` with this change's harness), 0 after; every other assertion in the run stays
  green.
- `tools/tests/test_gesture_constants.py` pins the source shape: the applier's **last statement**
  must be `qr_goto_page(s_qr_page)` and its body must hold exactly **three** early returns (the
  no-request guard and the unit/reference branches, which do their own scene rebuild) — so a BLE
  branch that grows its own `return;` cannot silently skip the repaint. Doctored both ways:
  removing the tail line → 27/28, adding an early return to the OBD branch → 28/29 (the harness
  fails the same doctored source, 2 failures), restored → 29/29.
- Host suite 15/15 after the change.

HARDWARE: not run. This is a repaint on the glass path and has not been seen on glass.

## 2026-10-05 — the overlay's real-tap harness: LVGL dispatch, not just callbacks

Every previous "the overlay is verified" claim rested on harness hooks that call the overlay's own
callbacks (`boost_page_qr_press/move/release/drag/dismiss/tap_switch`) plus a source-contract test
for the registrations. That SKIPS the layer where the wiring actually lives: hit-testing, object
ownership (square vs overlay), PRESSED/PRESSING/RELEASED/CLICKED delivery and bubbling. A `CLICKED`
that bubbled to the overlay, a registration aimed at the wrong object, or a square that never
receives `PRESSING` would all have left that harness green — and two settings-page defects reached a
release through exactly that gap.

The sim now creates a synthetic `LV_INDEV_TYPE_POINTER` indev (`setup_tap_indev()` + `real_tap()`/
`real_drag()` in `sim/main.c`) and a **real-tap section** in `--qr-test` delivers each interaction as
press/move/release samples through `lv_indev_read_timer_cb` — the same path a finger takes on the
glass. 14 assertions, all through real dispatch: both BLE squares toggle + repaint on the page they
are on; a square tap does NOT bubble to the overlay and dismiss it; a background tap dismisses; a
30 px drag neither dismisses nor steps; a long leftward flick steps exactly one page; a vertical
flick does nothing; a 30 px drag starting on a square does not toggle; a tap with 7 px of jitter
still toggles (the CST9217 drift the release notes name); UNITS cycles the unit; REL/ABS flips the
reference and repaints; a tap ON the QR code falls through and dismisses.

The harness is a genuine witness, not decoration: reverting the repaint fix makes **two of the
real-tap assertions fail as well** (5 failures in the run), and all 14 pass again with it restored.
The gesture machine still needs the injected hooks — a long `PRESSED` stream cannot be synthesised
from a 16 ms read timer (this repo's LV_DEF_REFR_PERIOD) — so the two layers are complementary, and the *registrations* stay pinned
by `tools/tests/test_gesture_constants.py`.

Known HOST limits of this section (measured by the harness review, not defects):
- No GIF is loaded, so the UNITS/REL-ABS taps exercise the *unit/reference* rebuild but not
  `qr_reassert_overlay()` — the guard for the documented "GIF playing → open overlay → tap UNITS"
  defect is only reachable with media playing, which the host sim does not have. That one stays a
  glass check.
- The synthetic indev is created after `boost_page_create()`, so it is not among the indevs that
  function subscribed `boost_page_indev_event` on: the app-level press tracking and the one-second
  hold-to-dim are not driven by these taps. The overlay's own objects register their callbacks
  themselves, which is what this section tests.

Observed, deliberately NOT pinned: a real tap in the 40 px gap BETWEEN the two squares dismisses the
overlay (the documented fresh-tap rule). With 130 px squares that is a plausible next board report;
changing it would strand the user, since a fresh tap is the only way to close the overlay. Recorded
here so the next report starts from the measurement, not from a guess.

## 2026-10-05 — v1.1.2 re-cut: the BLE repaint fix, and the harness gap that let it ship

The first v1.1.2 artifact set shipped the BLE repaint defect (the row above). The user's call was to
**delete the release and its tag and re-cut the same version** rather than spend a version number on
it. Recorded consequence, accepted deliberately: `v1.1.2` now names two different firmware images,
so the version is not a unique build identifier — anything that downloaded the first cut must
re-download, and `SHA256SUMS` is the only reliable identity.

Artifacts rebuilt from `b3ec5e5` (the merged fix + real-tap harness), verified from each artifact's
own metadata: app **2,682,832 B** (`0x28efd0`, `9bdf88e4…`, descriptor 1.1.2 at `0x30`), merged
**2,813,904 B** (`56da903d…`, `1.1.2` at `0x20030`, four slices byte-identical, exactly `0x20000`
larger than the app); `bootloader.bin` (22,576 B `b9647bf7…`), `partition-table.bin` (3,072 B
`87f8356f…`) and `ota_data_initial.bin` (8,192 B `7d2c7ac4…`) byte-identical to the first cut, as
nothing in their inputs changed; iOS IPA **1,326,431 B** (`851ee064…`, `CFBundleVersion 11` read
from inside the IPA), `.app` zip **1,326,095 B** (`292708d7…`); Android APK **61,392,100 B**
(`cde571a1…`, `versionCode 13` via `aapt2 dump badging`). Release gate **45/45** over the shipped
bytes; host suite **15/15**. Both app artifacts were rebuilt even though no app source changed, so
every shipped file comes from the same commit.

The root cause of the *process* failure is not the repaint line — it is that two settings-overlay
defects reached releases while the harness reported green. The hook-driven harness called the
overlay's own callbacks and so never exercised hit-testing, ownership, CLICKED delivery or bubbling;
a defect that only shows up in the *rendered* result of a tap (this one) or in a *latched* gesture
(the previous one) could pass. The real-tap section (`setup_tap_indev()` + 14 assertions through
`lv_indev_read_timer_cb`) and the "a toggle MUST repaint its square" guard are the corrections, and
they are what made the re-cut defensible: reverting the fix now fails 5 assertions, two of them
through LVGL's real dispatch.

HARDWARE: still not run. The re-cut does not change that — the glass acceptance step is the tap
check in `release/README.md`.

## 2026-10-05 — The OBD2 BLE toggle never reconnected mid-drive (NimBLE EDONE phantom link)

**On-glass report.** "After toggling the obd2 ble off and back on again mid drive to test the buttons
function, it never reconnected to the obd2 scanner." No recovery for the rest of the drive. The code
is identical in v1.1.1, v1.1.2 and the v1.1.2 re-cut — `main/boost_obd_ble.c` had not changed since
2026-08-28 — so this is a long-standing latent defect, not a regression from the overlay work.

**Root cause, in NimBLE's terms.** `ble_gap_connect()` refuses a peer it is already connected to:
`if (ble_hs_conn_find_by_addr(peer_addr) != NULL) rc = BLE_HS_EDONE;` (ESP-IDF 5.5.1
`components/bt/host/nimble/nimble/nimble/host/src/ble_gap.c`, the connect path) — and `EDONE` never
clears by itself. A connection record is freed only by `ble_gap_terminate()` (or a real link loss);
**NimBLE does nothing for a `BLE_GAP_EVENT_CONNECT` the application ignores**, so the link stays
live. `ble_gap_conn_cancel()` is not a substitute: `if (!ble_gap_conn_active()) rc =
BLE_HS_EALREADY;` (ble_gap.c, `ble_gap_conn_cancel_no_lock`) — it cancels the *procedure* and never
touches an established connection.

Two app-side defects turned that into a permanent stall:

1. `case OBD_EV_CONNECTED:` began `if (!s_enabled) break;` — a connection that completed in the
   enabled→disabled window was **ignored**, leaving a live connection record with
   `s_conn_handle == BLE_HS_CONN_HANDLE_NONE`. `OBD_EV_STOP` tears down only the handle it can name
   (`s_conn_handle != NONE ? terminate : disc_cancel + conn_cancel`), so the phantom survived the
   disable — and each further toggle leaked another record out of the 3-connection pool
   (`CONFIG_BT_NIMBLE_MAX_CONNECTIONS=3`).
2. Every subsequent `try_connect(&s_peer)` therefore returned `BLE_HS_EDONE`, which the driver
   queued as `OBD_EV_CONNECT_FAIL`; the 60 s startup fast-retry window retried every 2 s and got
   EDONE again. EDONE cannot clear while the phantom record lives, so no retry can ever succeed —
   which is the whole permanence. Serial signature: `connect failed: status=0x000e`
   (14 = `BLE_HS_EDONE`) repeating until reboot. **The scan path is not the mechanism:**
   `ble_gap_disc_ext_validate()` returns EBUSY only for an in-flight connect **procedure**
   (`ble_gap_conn_active()`, i.e. `ble_gap_master.op == BLE_GAP_OP_M_CONN`) — an established
   connection does not block a scan at the host level, and `ble_gap_disc()` never consults
   `ble_hs_conn_find_by_addr()`. Whether this controller then rejects `LE Set Scan Enable` with
   Command Disallowed is unmeasured (it would surface on serial, not in the host source). The
   harness's fake originally modelled EBUSY-on-live-link and was corrected to the source.

A second, independent ordering reaches the same EDONE loop without any phantom: a stale
`OBD_EV_CONNECT_FAIL` (queued by the `OBD_EV_START` handler's `try_connect` while the
`OBD_EV_DISCONNECTED` handler's in-flight `try_connect` — behind its own 10 s `vTaskDelay` — was
still running) is handled *after* the link is established, re-enters `try_connect`, and hits EDONE.

**Fix** (`main/boost_obd_ble.c`, two edits, 39 lines changed):
`case OBD_EV_CONNECTED` records `s_conn_handle = ev.conn_handle` **before** the enabled check and,
when `!s_enabled`, immediately `ble_gap_terminate()`s that link and clears the handle; `try_connect()`
now treats `rc == BLE_HS_EDONE` as **already connected** — `ble_gap_conn_find_by_addr(addr, &desc)`
(public API, `host/ble_gap.h`) and post `OBD_EV_CONNECTED` instead of `OBD_EV_CONNECT_FAIL`. The
comparator is self-consistent: `ble_hs_conn_find_by_addr()` is exactly the function that produced the
EDONE, so a found handle is guaranteed. The second ordering above is fixed by the same EDONE branch
(the stale CONNECT_FAIL becomes an adopt instead of an infinite retry).

**Verification — a fake-NimBLE host harness, `tools/test_obd_ble_lifecycle.c` + `tools/nimble_fake/`.**
It compiles and drives the **real** `main/boost_obd_ble.c` (no copy, no reimplementation) against a
shim that models the behaviours above from primary source: EDONE for an existing connection,
EALREADY for `conn_cancel`, no cleanup for an ignored CONNECT, EBUSY for `ble_gap_disc()` only while
a connect *procedure* is in flight, and GAP callbacks delivered asynchronously on a controller
thread. Four invariants: (1) a plain enable→disable→enable reaches READY again; (2) a connect that
completes **in the disabled window** still reaches READY; (3) no connection survives
`boost_obd_ble_stop()` (both the plain and the disabled-window stop) *and* the scenario must actually
have had a procedure in flight and completed; (4) **the EDONE adopt** — the harness plants a live
connection record with no CONNECT event delivered (exactly what an ignored CONNECT leaves), and the
next enable must reach READY, which requires the refusal to have really been EDONE
(`fake_last_connect_rc() == BLE_HS_EDONE`). None can pass vacuously.

Inverted-first, each half doctored on its own:

| Source under the harness | result |
|---|---|
| `origin/main` (both edits reverted) | invariant-2 FAIL, invariant-3 FAIL, invariant-4 FAIL, exit 1 |
| edit 2 reverted faithfully (EDONE adopt kept) | invariant-2 FAIL, invariant-3 FAIL (the phantom survives), **invariant-4 OK** — with the adopt branch still present it rescues the surviving phantom, which is exactly why invariant-4 exists as that branch's own guard — exit 1 |
| edit 1 reverted (record/terminate kept) | **invariant-4 FAIL, invariants 1-3 OK** |
| the fix | 5/5 assertions OK, exit 0, `last_connect_rc=EDONE` adopted to READY |

That third row is why invariant-4 exists: the first harness (three invariants) passed with the
EDONE-adopt half removed, so the half that actually rescues the on-glass ordering had no guard. On
the fixed source the disabled-window link is terminated inside `OBD_EV_CONNECTED`
(`link dropped (reason 19)`) and the planted phantom is adopted after the EDONE refusal. The wrapper
`tools/tests/test_obd_ble_lifecycle.py` (registered **slow**, ~40 s) builds and runs it and fails on
a non-zero exit, a `FAIL` line, a missing `PASS` line, or fewer than 5 `: OK` assertions; doctored
against an unfixed binary it reports FAILED, and against a missing binary it reports SKIP.
Authoritative firmware compile check: `idf.py build` rebuilt `boost_obd_ble.c.obj` and linked
(app `0x28f060`, 36 % free).

**Not verified.** No board was attached: this is host-only. The acceptance step on glass is the
reported scenario itself — drive with the OBD2 link up, toggle OBD2 BLE OFF then ON from the settings
overlay, and confirm the link comes back (the app/web OBD card returns to a live link within ~10 s,
the driver's post-disconnect delay). Also unmeasured: a toggle during an in-flight connect (the race
the harness reproduces) on a real CST9217 tap, and whether a disable ever leaves the adapter
advertising again promptly. `v0.9.7` remains the last hardware-verified release.

## 2026-10-05 — v1.1.3 release (the OBD2 BLE toggle reconnect)

A new version rather than a third re-cut of v1.1.2: v1.1.2 already names two different firmware
images (the first cut and the same-day re-cut), so a third would make the version meaningless. This
is a distinct defect (a long-standing OBD2 lifecycle bug, `main/boost_obd_ble.c` unchanged since
2026-08-28) reported after v1.1.2 was published, so it gets its own tag. Firmware-only; the app
sources are unchanged and the IPA/APK are rebuilt only because the version surfaces move together.

Artifacts, each verified from its own metadata (`version.txt` = 1.1.3, source gate 20/20, release
gate 45/45 over the shipped bytes, host suite 16/16): app **2,682,976 B** (`0x28f060`, `a3ba25d6…`,
descriptor `1.1.3` read back at `0x30` as bytes `31 2e 31 2e 33 00`), merged **2,814,048 B**
(`0x2af060`, `a7e3b781…`, `1.1.3` at `0x20030`, exactly `0x20000` larger than the app, all four
slices byte-identical to the individual partition files); bootloader (22,576 B), partition table
(3,072 B) and `ota_data_initial.bin` (8,192 B) **byte-identical to v1.1.1/v1.1.2**
(`b9647bf7…`/`87f8356f…`/`7d2c7ac4…`); iOS IPA **1,326,439 B** (`6c2dd06c…`, `CFBundleShortVersionString`
1.1.3 / `CFBundleVersion` 12 / `MinimumOSVersion` 17.0 read from INSIDE the IPA), app zip
**1,326,103 B** (`be5187a2…`); Android APK **61,392,100 B** (`d57f1cd9…`, `aapt2 dump badging`
`versionName='1.1.3' versionCode='14'`, minSdk 29 / targetSdk 34). Every copied artifact's mtime was
asserted to advance, and the APK was verified a byte-identical copy of the Gradle output.

The fix and its guard are the rows above (`## 2026-10-05 — The OBD2 BLE toggle never reconnected
mid-drive`); `tools/tests/test_obd_ble_lifecycle.py` is the shipped guard and is registered in the
host suite (slow, ~40 s).

HARDWARE: **not run**. No board was attached, so nothing about the glass path is measured: the
acceptance step is the report itself (drive with the OBD2 link up, toggle OBD2 BLE OFF then ON from
the settings overlay, confirm the link returns without a reboot), plus the still-open v1.1.1/v1.1.2
items (rotated-panel insets and touch at 90/180/270, cadence under rotation, the forced-clock RTC
write, the overlay's flick classification against a real CST9217 tap) and
`tools/check_hardware_gates.py` on the dyno-cell face in demo mode. `v0.9.7` remains the last
hardware-verified release.

## 2026-12-14 — Android BLE discovery and first pairing

A head unit showed an unfamiliar name in the app's Connection page with APP BLE
on. The old scanner accepted the gauge service UUID, then displayed Android's
cached device name even when it disagreed with the scan response. A fresh row
with a different name therefore matched the service UUID. A saved row can
outlive the scan and even a failed connection attempt.

Android now matches the live service UUID or the exact local name in the scan
record and labels matches BoostGauge. Keep broad scanning because the firmware
sends the UUID and name in separate packets. A rescan can correct the label on
a saved address. Settings also shows the last retry error and distinguishes a
failed scan from a successful scan with no results.

After an accepted `createBond()`, an immediate `BOND_NONE` could end the wait
before pairing had begun. The app also tried to create another bond if one was
in progress. The receiver now registers before sampling, waits for success or
an actual transition back to unpaired, and cleans up on timeout or cancellation.
The encrypted subscription check and single stale-key recovery still apply.

Five new pairing cases failed against the original Android source at `7361480`
and passed with the patch, including simulated Android 10 and 13 broadcasts.
The Android suite passed 138/138 and the host suite passed 16/16. An Android
11 emulator accepted the test APK over the shipped APK and showed the Location
guidance after permission denial. No physical head unit or gauge was attached.
Verify a fresh connection on the head unit,
then disconnect and reconnect using the saved address. Check for encrypted
Control traffic on the gauge before attributing the field failure to this race.

## 2026-12-16 — Android head-unit Themes and companion appearance

The user confirmed a successful connection with the pairing patch. On the
Themes tab, each Neon edit then started its own request, set page-wide loading
and accepted an entire response over newer edits. The automatic status poll
also held the same BLE slot for the transport retry ladder on a lost reply.
The APK's preview omitted default-valued options such as Tube (0), leaving
the renderer on Segments or a previous selection. The initial canvas size
could survive a resize, including when an inline error changed the preview area.

- Keep automatic Neon writes sparse. Coalesce edits per field behind one
  request. Reserve time for a confirming GET within the 10 s operation limit.
  Keep unconfirmed changes for Apply. An unchanged preset must stay out of
  Apply because firmware reapplies all preset colors when the key is present.
- Limit the automatic status request to 3 s. The next poll retries. Keep
  foreground request policy and the single BLE Control slot intact.
- Draw the expanded editor's draft using the canonical renderer. Serialize
  zero and false explicitly in preview snapshots only. Let the CSS viewport
  set the canvas dimensions and redraw on resize. The Android 11 image's
  WebView 83 threw on replaceChildren(), so use textContent and appendChild().
- Align Themes and Logs with the other titles. Leave room for the longest
  menu labels even with Tube selected. Both companion apps store a local
  System, Light or Dark preference above the Settings menu.

Four new view-model tests failed before the state changes and passed afterward.
Android tests passed 145/145, including a dropped status notification followed
by a successful foreground request in about 3 s using a simulated GATT stack.
The host suite passed 16/16. An Android 11 emulator at 1920 × 720, 280 dpi
with simulated BLE showed the three distinct Neon layouts, a centered cyan
Big Digit face, aligned headers and persistent dark mode. The iOS simulator
target built successfully. Actual BLE response times on the car head unit
and iOS appearance on a device remain unmeasured.

## 2026-12-16 — iOS BLE request ownership and Neon edits

A successful Control request left a timer that could fail whichever request was
pending when it fired. Match each deadline to the original pending object.
The debug wire in `BleRequestFramerTests` captures the actual expiration
closure and injects notifications through the production parser. It drops a
status response, expires the timer of a completed request and sends an old
response during a Tube write. Only the matching reply may finish the write.
The fake reconnect test now waits for the continuation to be installed before
releasing it. Concurrent GETs record their requests under one lock.

Background status polls get one 3 s attempt. The editor allows one 6 s BLE
write and a 4 s readback for a lost Neon reply. These bounds start when each
request reaches the front of the queue. Keep the latest value per field while
a write is pending. Apply sends edited colors and unconfirmed options only.
The firmware reapplies the palette whenever it receives a preset, even if the
index is unchanged. An expanded editor drives the preview while the checkmark
tracks the board. A stale load must never reverse a later selection (H4).

The Mac host suite runs `test_ios_ble.py` with Xcode. It uses a disposable iOS
simulator. Radio discovery, pairing and real gauge timing still need hardware.


## 2026-12-23 — GitHub release build automation

Release builds now stage fresh firmware, Android, and unsigned iOS artifacts in
separate jobs. The verification job runs `python3 tools/test_suite.py` and
`python3 tools/tests/test_version_consistency.py --release --release-dir <stage>`
against the consolidated bundle. A release tag must agree with `version.txt`.
The Actions bundle can be tested before publication. When the Android signing
secret is used, CI checks that the APK carries the existing published certificate.
Physical verification stays in the release gates.

The initial Linux build resolved LVGL 9.4.0, then selected LVGL 9.6.1 as
well when ESP-IDF resolved Kconfig-dependent components. The newer package
replaced the 9.4.0 headers the project's GIF wrapper expects. Track the
v1.1.6 build's component lock and use IDF Component Manager 2.5.0 on the
hosted runner. The workflow checks for lockfile drift after the build.

Android's GATT timeout test now drives the real timeout on the same dispatcher
used by the other lifecycle tests. Its former virtual clock could expire before
the real BLE executor assigned the test GATT, so the teardown assertion depended
on thread scheduling. The test still checks the timeout message, disconnect
and close calls, and down link state.

## 2026-12-24 — Android upgrades from GitHub-built APKs

The [first build with the release signing secret](https://github.com/ZiadAbdelati/waveshare-boost-gauge/actions/runs/51541427847)
passed the signer and release artifact gates. After downloading the bundle,
`shasum -a 256 -c SHA256SUMS` matched all ten files. The bundled APK had the
same package ID and signing certificate as the published v1.1.5 and v1.1.6
APKs, checked with `aapt2 dump badging` and `apksigner verify --print-certs`.

On an isolated API 31 emulator, install the v1.1.5 APK with `adb install` and
write a test file with `adb shell run-as com.boostgauge.app`. Upgrade to the
CI APK with `adb install -r`, then install the released v1.1.6 APK and replace
it with the CI APK again using the same command. Both paths reached version
1.1.6 build 18 and preserved the file in the app data directory. Use the
[release workflow](maintenance/releases.md) for subsequent packaging.
