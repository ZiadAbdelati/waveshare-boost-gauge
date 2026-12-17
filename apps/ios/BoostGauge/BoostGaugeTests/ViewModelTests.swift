import XCTest
@testable import BoostGauge

/// View models mutate `@Published` on the main thread (the app funnels
/// transport callbacks through `MainActor.run`; `assertMainThread` enforces it
/// in DEBUG). XCTest async methods are not MainActor by default, so the class
/// must be main actor-isolated for the tests to exercise that contract.
@MainActor
final class ViewModelTests: XCTestCase {
    func testStatusViewModelLoadsFromStream() async throws {
        let transport = FakeTransport()
        let stateJSON = Fixtures.stateJSON
        transport.stream = AsyncStream { continuation in
            continuation.yield(.success(Data(stateJSON.utf8)))
            continuation.finish()
        }
        let vm = StatusViewModel()
        vm.reset(transport: transport)
        let state = try await waitForState(vm)
        XCTAssertEqual(state.psi, 3.24)
        XCTAssertEqual(state.zone, .boost)
        XCTAssertEqual(state.tpms?.wheels.count, 4)
        XCTAssertEqual(state.obd?.rpm, 900.0)
    }

    func testStatusViewModelForceRefresh() async throws {
        let transport = FakeTransport()
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        let vm = StatusViewModel()
        vm.reset(transport: transport)
        await vm.forceRefresh()
        let state = try XCTUnwrap(vm.state)
        XCTAssertEqual(state.activeThemeId, "dyno-cell")
        XCTAssertEqual(state.uptimeMs, 1_234_000)
    }

    func testStatusViewModelReadsPersistedTPMSBLEFlag() async throws {
        let transport = FakeTransport()
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = StatusViewModel()
        vm.reset(transport: transport)
        await vm.forceRefresh()
        await vm.loadThemeNames(transport)
        XCTAssertEqual(vm.tpmsBleEnabled, true)
    }

    func testLogPressureChartSeriesIsOneValuePerColumn() {
        // 100 samples into 4 columns must reduce to a SINGLE series (one value
        // per column), never a min/max envelope pair. Regression: the old
        // envelope stroked both extrema as separate lines, which drew two
        // distinct squiggles on a dense sweep.
        let values = (0..<100).map { Double($0) }
        let series = LogPressureChart.series(values, columns: 4)
        XCTAssertEqual(series.count, 4)
        XCTAssertEqual(series, [24, 49, 74, 99])
    }

    func testLogPressureChartSeriesFlatSingleSample() {
        let series = LogPressureChart.series([3.5], columns: 5)
        XCTAssertEqual(series, [3.5, 3.5, 3.5, 3.5, 3.5])
    }

    func testLogPressureChartSeriesPreservesFastSweepExtremes() {
        // The board's demo fast-sweep triangle is the fixture behind the
        // two-line bug: per-column minima and maxima sat ~6 psi apart. The
        // single series must hold the FULL raw extent (peaks/vacuum not
        // rounded off) and contain no second value track.
        let columns = 350
        var values = [Double]()
        let period = 25.0
        for index in 0..<1500 {
            let phase = (Double(index).truncatingRemainder(dividingBy: period) / period) * 2 - 1
            values.append(phase * 12.0)
        }
        let series = LogPressureChart.series(values, columns: columns)
        XCTAssertEqual(series.count, columns)
        XCTAssertEqual(series.min(), values.min())
        XCTAssertEqual(series.max(), values.max())
    }

    func testLogPressureChartDomainUsesNiceStepAndSpansData() {
        // Board fixture extent: -14.49..9.98 psi. The plot domain must be
        // snapped to round gridlines (5 psi steps) while still containing the
        // raw data, and always include 0 so the dashed zero line is meaningful.
        let domain = LogPressureChart.chartDomain(minimum: -14.49, maximum: 9.98)
        XCTAssertLessThanOrEqual(domain.min, -14.49)
        XCTAssertGreaterThanOrEqual(domain.max, 9.98)
        XCTAssertEqual(domain.min.truncatingRemainder(dividingBy: domain.step), 0)
        XCTAssertEqual(domain.max.truncatingRemainder(dividingBy: domain.step), 0)
        XCTAssertLessThanOrEqual(domain.min, 0)
        XCTAssertGreaterThanOrEqual(domain.max, 0)
        let ticks = LogPressureChart.psiTicks(domain: domain)
        XCTAssertGreaterThanOrEqual(ticks.count, 4)
        XCTAssertEqual(ticks.first, domain.min)
        XCTAssertEqual(ticks.last, domain.max)
    }

    func testLogPressureChartNiceStepAndTickLabels() {
        XCTAssertEqual(LogPressureChart.niceStep(0.3), 0.5)
        XCTAssertEqual(LogPressureChart.niceStep(1.0), 1.0)
        XCTAssertEqual(LogPressureChart.niceStep(4.9), 5.0)
        XCTAssertEqual(LogPressureChart.niceStep(6.2), 10.0)
        XCTAssertEqual(LogPressureChart.tickLabel(0), "0")
        XCTAssertEqual(LogPressureChart.tickLabel(-15), "-15")
        XCTAssertEqual(LogPressureChart.tickLabel(2.5), "2.5")
    }

    func testLogPressureChartTickLabelAppliesReferenceInAbsoluteMode() {
        // Gauge (default) labels are byte-identical to the pre-reference build.
        XCTAssertEqual(LogPressureChart.tickLabel(0), "0")
        XCTAssertEqual(LogPressureChart.tickLabel(-15), "-15")
        // Absolute mode adds the atmospheric reference to the NUMERAL; tick
        // positions stay gauge psi (covered by the domain tests above).
        XCTAssertEqual(LogPressureChart.tickLabel(0, absolute: true, ambientKpa: 101.325), "14.7")
        XCTAssertEqual(LogPressureChart.tickLabel(-15, absolute: true, ambientKpa: nil), "-0.3")
        // Unit conversion still applies after the reference, at contract precision.
        XCTAssertEqual(LogPressureChart.tickLabel(0, unit: "kPa", absolute: true, ambientKpa: 101.325), "101")
    }

    func testLogPressureChartSampleIndexMapsColumnToRawSample() {
        // Column → the raw sample it represents (the column's last), so the
        // crosshair reads the exact psi + timestamp the line draws.
        XCTAssertEqual(LogPressureChart.sampleIndex(column: 0, count: 100, columns: 4), 24)
        XCTAssertEqual(LogPressureChart.sampleIndex(column: 3, count: 100, columns: 4), 99)
        XCTAssertEqual(LogPressureChart.sampleIndex(column: 0, count: 1, columns: 5), 0)
    }

    func testLogPressureChartSampleIndexClampsBelowRange() {
        // Below-range columns clamp to the first column's last sample
        // (column 0 → index 24 for 100/4; column 0 → index 1 for 10/5).
        XCTAssertEqual(LogPressureChart.sampleIndex(column: -5, count: 100, columns: 4), 24)
        XCTAssertEqual(LogPressureChart.sampleIndex(column: -1, count: 10, columns: 5), 1)
    }

    func testLogPressureChartSampleIndexClampsAboveRange() {
        XCTAssertEqual(LogPressureChart.sampleIndex(column: 99, count: 100, columns: 4), 99)
        XCTAssertEqual(LogPressureChart.sampleIndex(column: 10, count: 10, columns: 5), 9)
    }

    func testLogPressureChartSampleIndexEmptyArray() {
        XCTAssertEqual(LogPressureChart.sampleIndex(column: 0, count: 0, columns: 4), 0)
        XCTAssertEqual(LogPressureChart.sampleIndex(column: 5, count: 0, columns: 0), 0)
        XCTAssertEqual(LogPressureChart.sampleIndex(column: -1, count: 0, columns: 5), 0)
        XCTAssertTrue(LogPressureChart.series([], columns: 4).isEmpty)
    }

    func testLogPressureChartRelativeTimeLabels() {
        XCTAssertEqual(LogPressureChart.relativeTime(10_000, newestMs: 10_200), "now")
        XCTAssertEqual(LogPressureChart.relativeTime(10_000, newestMs: 240_000), "-3:50")
        XCTAssertEqual(LogPressureChart.relativeTime(10_000, newestMs: 310_000), "-5:00")
        XCTAssertEqual(LogPressureChart.relativeTime(nil, newestMs: 310_000), "")
    }

    func testThemesViewModelLoadsAndSelects() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        XCTAssertEqual(vm.themes.count, 2)
        XCTAssertEqual(vm.activeThemeID, "dyno-cell")
        XCTAssertEqual(vm.themes.first?.name, "Dyno Cell")

        transport.responses["themes/active"] = FakeTransport.resp(200, Fixtures.themesObjectActiveNeon)
        await vm.select("neon")
        XCTAssertEqual(vm.activeThemeID, "neon")
        XCTAssertEqual(transport.recordedMethods.last, "PUT")
        XCTAssertEqual(transport.recordedPaths.last, "themes/active")
        XCTAssertEqual(transport.recordedBodies.last?["id"] as? String, "neon")
    }

    func testThemesViewModelDecodesThemeEditorFields() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        // New editor fields must decode from /themes and reach the published flags.
        XCTAssertTrue(vm.bigDigitStaticBg)
        XCTAssertFalse(vm.bigDigitColorText)
        XCTAssertEqual(vm.bigDigitStaticColor, "#000000")
        XCTAssertEqual(vm.bigDigitTextColor, "#ffffff")
        XCTAssertEqual(vm.vaultVignette, 60)
        XCTAssertEqual(vm.neonLayout, 1)
        XCTAssertEqual(vm.neonFont, 1)
        XCTAssertEqual(vm.neonPreset, 2)
    }

    func testThemesViewModelPreviewPayloadCarriesAllPaletteRolesAndSettings() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        let theme = try XCTUnwrap(vm.themes.first)
        let payload = vm.previewPayload(for: theme)
        let themeObject = try XCTUnwrap(payload["theme"] as? [String: Any])
        let colors = try XCTUnwrap(themeObject["colors"] as? [String: String])
        // The canonical mirror needs every palette role so the web renderer can
        // build the exact firmware face; all eight must be present.
        for key in ThemesViewModel.paletteKeys {
            XCTAssertNotNil(colors[key], "missing palette role \(key) in preview payload")
        }
        XCTAssertEqual(colors["boost"], "#B8F35A")
        let settings = try XCTUnwrap(payload["settings"] as? [String: Any])
        XCTAssertNotNil(settings["bigDigitStaticColor"])
        XCTAssertNotNil(settings["bigDigitTextColor"])
        XCTAssertNotNil(settings["neonFont"])
        XCTAssertNotNil(settings["neonPreset"])
        // Pressure presentation travels with the preview settings so the
        // bundled renderer draws the selected unit AND reference.
        XCTAssertEqual(settings["pressureUnit"] as? String, "psi")
        XCTAssertEqual(settings["pressureAbsolute"] as? Bool, true)
        XCTAssertEqual(vm.pressureUnit, "psi")
        XCTAssertTrue(vm.pressureAbsolute)
    }

    func testThemesViewModelPreviewCarriesLiveAmbientForAbsoluteReference() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        let theme = try XCTUnwrap(vm.themes.first)
        // Absolute mode folds gauge + ambientKpa*0.145037738 at display time.
        // The preview's bundled renderer reads the ambient from the payload, so
        // seeding it with the live /state read makes the preview numeral equal
        // the dashboard hero numeral for the same sample.
        XCTAssertEqual(vm.ambientKpa, 101.3)
        let payload = vm.previewPayload(for: theme)
        XCTAssertEqual(payload["ambientKpa"] as? Double, 101.3)
    }

    func testThemesViewModelPreviewOmitsAmbientWhenStateUnavailable() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        let theme = try XCTUnwrap(vm.themes.first)
        // No live ambient → the canonical renderer keeps its standard-atmosphere
        // fallback (the same fallback the hero uses for a missing read), so the
        // payload must not fabricate a reference.
        XCTAssertNil(vm.ambientKpa)
        XCTAssertNil(vm.previewPayload(for: theme)["ambientKpa"])
    }

    func testThemesViewModelSaveOptionsSendsNoColorsWhenUnedited() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        transport.responses["themes/config"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        // An unedited save must carry NO colors block at all (web parity):
        // the board already holds its palette, and an echoed one raced the
        // neonPreset branch in the firmware (preset parsed first, id+colors
        // second — the stale palette clobbered the fresh one).
        await vm.saveOptions(for: "dyno-cell")
        XCTAssertEqual(transport.recordedPaths.last, "themes/config")
        let body = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertEqual(body["id"] as? String, "dyno-cell")
        XCTAssertEqual(body["arcGradient"] as? Bool, false)
        XCTAssertNil(body["colors"], "unedited save must not echo the server palette")
    }

    func testThemesViewModelSaveOptionsSendsOnlyEditedColorKeys() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        transport.responses["themes/config"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        // A user edit sends a colors dict containing ONLY the edited key with
        // the edited value (the firmware seeds from current values and only
        // overwrites named keys, so a partial dict is correct).
        vm.setColor("#112233", for: "dyno-cell", key: "boost")
        await vm.saveOptions(for: "dyno-cell")
        let body = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertEqual(body["id"] as? String, "dyno-cell")
        let colors = try XCTUnwrap(body["colors"] as? [String: String])
        XCTAssertEqual(colors, ["boost": "#112233"])
    }

    func testThemesViewModelSetNeonPresetSendsSingleKeyPutWithoutColors() async throws {
        let transport = FakeTransport()
        var initial = Fixtures.themesObject
        initial["neonPreset"] = 1
        transport.responses["themes"] = FakeTransport.resp(200, initial)
        transport.responses["themes/config"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        XCTAssertEqual(vm.neonPreset, 1)
        vm.setNeonPreset(1) // Reselecting the current preset would reset custom colors.
        // Web parity: picking a preset applies IMMEDIATELY with a single-key
        // PUT — no colors block, no id (either would feed the firmware's
        // id+colors branch AFTER the preset and clobber the fresh palette).
        vm.setNeonPreset(2)
        try await waitUntilPutRecorded(transport)
        XCTAssertEqual(transport.recordedPaths.last, "themes/config")
        let body = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertEqual(body["neonPreset"] as? Int, 2)
        XCTAssertNil(body["colors"])
        XCTAssertNil(body["id"])
        XCTAssertEqual(transport.recordedBodies.count, 1)
        XCTAssertEqual(vm.neonPreset, 2)
    }

    func testThemesViewModelSetNeonControlsRejectOutOfRangeValues() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        transport.responses["themes/config"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        // Firmware validation mirrored client-side: preset 0..3, layout 0..2,
        // font 0..1 — out-of-range values are never sent (the board would
        // answer 400 invalid_neon_preset/invalid_neon_layout/invalid_neon_font).
        vm.setNeonPreset(4)
        vm.setNeonPreset(-1)
        vm.setNeonLayout(3)
        vm.setNeonFont(2)
        XCTAssertFalse(transport.recordedPaths.contains("themes/config"),
                       "out-of-range Neon values must never reach the wire")
        XCTAssertEqual(vm.neonPreset, 2)
        XCTAssertEqual(vm.neonLayout, 1)
        XCTAssertEqual(vm.neonFont, 1)

        // In-range values pass and PUT their single key.
        vm.setNeonLayout(2)
        try await waitUntilPutRecorded(transport)
        let body = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertEqual(body["neonLayout"] as? Int, 2)
        XCTAssertNil(body["colors"])
        XCTAssertNil(body["id"])
    }


    func testThemesViewModelSaveOptionsBigDigitSendsColorsAndReflectsEdit() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        transport.responses["themes/config"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        // An edited per-theme color must win over the server value.
        vm.setColor("#112233", for: "big-digit", key: "vacuum")
        await vm.saveOptions(for: "big-digit")
        let body = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertEqual(body["id"] as? String, "big-digit")
        XCTAssertTrue(body["bigDigitStaticBg"] as? Bool ?? false)
        XCTAssertEqual(body["bigDigitStaticColor"] as? String, "#000000")
        XCTAssertEqual(body["bigDigitTextColor"] as? String, "#ffffff")
        let colors = try XCTUnwrap(body["colors"] as? [String: String])
        XCTAssertEqual(colors["vacuum"], "#112233")
    }

    func testThemesViewModelResetColorsSendsResetFlag() async throws {
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        transport.responses["themes/config"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        await vm.resetColors(for: "dyno-cell")
        XCTAssertEqual(transport.recordedMethods.last, "PUT")
        XCTAssertEqual(transport.recordedPaths.last, "themes/config")
        let body = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertEqual(body["id"] as? String, "dyno-cell")
        XCTAssertEqual(body["reset"] as? Bool, true)
    }

    // MARK: - Reset-to-default-colors visibility (bug 2026-09-09)

    func testShowsResetColorsTrueWithUnsavedEditsEvenWhenServerNotCustomized() async throws {
        // (a) The bug: the button keyed on the server `customized` flag alone,
        // which only flips once Apply writes the edited colors — so unsaved
        // edits never revealed it. Local edits alone must light the button.
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        XCTAssertFalse(vm.showsResetColors(for: "neon"), "pristine theme: no edits, not customized")
        vm.setColor("#112233", for: "neon", key: "boost")
        XCTAssertTrue(vm.showsResetColors(for: "neon"),
                      "unsaved local edits must reveal Reset BEFORE Apply")
    }

    func testShowsResetColorsTrueWhenServerCustomizedWithNoEdits() async throws {
        // (b) A board-committed customized palette still shows the button with
        // zero local edits (e.g. customized by the web UI or another phone).
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObjectNeonCustomized)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        XCTAssertTrue(vm.showsResetColors(for: "neon"),
                      "server-customized palette must reveal Reset with no local edits")
    }

    func testShowsResetColorsFalseWhenPristine() async throws {
        // (c) Neither edits nor server customization → no button.
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        XCTAssertFalse(vm.showsResetColors(for: "neon"))
        XCTAssertFalse(vm.showsResetColors(for: "dyno-cell"))
    }

    func testShowsResetColorsIsPerTheme() async throws {
        // Edits are scoped per theme: an unsaved Neon edit must not light the
        // button inside the Dyno Cell editor (or vice versa).
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        vm.setColor("#112233", for: "neon", key: "boost")
        XCTAssertTrue(vm.showsResetColors(for: "neon"))
        XCTAssertFalse(vm.showsResetColors(for: "dyno-cell"),
                       "another theme's edits must not leak into this editor")
    }

    func testResetColorsEchoClearsEditsSoButtonHides() async throws {
        // (d) Reset re-seeds from the server echo: the PUT response carries the
        // reverted (non-customized) list, apply() rebuilds baselines and CLEARS
        // themeColorEdits, so the button hides again.
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObjectNeonCustomized)
        transport.responses["themes/config"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        vm.setColor("#112233", for: "neon", key: "boost")
        XCTAssertTrue(vm.showsResetColors(for: "neon"))
        await vm.resetColors(for: "neon")
        XCTAssertEqual(transport.recordedPaths.last, "themes/config")
        // The echo (pristine fixture) has been applied: edits cleared AND the
        // server flag reverted.
        XCTAssertFalse(vm.showsResetColors(for: "neon"),
                       "after a successful reset the button must hide again")
        XCTAssertTrue(vm.themeColorEdits.isEmpty, "reset echo clears unsaved edits")
        let baseline = vm.colorHex(for: neonTheme, key: "boost")
        XCTAssertEqual(baseline, "#FF2BD6", "pickers re-seed from the echoed server palette")
    }

    func testApplyOfPresetMatchingEditsClearsEditsAndHidesButton() async throws {
        // Flow (task item 4): after Apply the server decides. The echo here
        // reports the preset baseline (customized false) — edits were applied
        // and match the preset, so the server flag went false AND apply()
        // cleared the local edits → button hides. (If the board HAD accepted a
        // divergent palette it would echo customized true and the button would
        // stay via the server half — the OR in the visibility covers both.)
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        transport.responses["themes/config"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        vm.setColor("#112233", for: "neon", key: "boost")
        XCTAssertTrue(vm.showsResetColors(for: "neon"))
        await vm.saveOptions(for: "neon")
        XCTAssertFalse(vm.showsResetColors(for: "neon"),
                       "applied-and-echoed state clears edits; server flag false → button hides")
        XCTAssertTrue(vm.themeColorEdits.isEmpty)
    }

    /// The Neon fixture theme, for baseline reads after an echo.
    private var neonTheme: Theme {
        Theme(id: "neon", name: "Neon", style: "neon", colors: nil, customized: nil)
    }

    func testSettingsViewModelLoadsConfigThemeFlagsAndTPMS() async throws {
        let transport = FakeTransport()
        transport.responses["config"] = FakeTransport.resp(200, Fixtures.configObject)
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        transport.responses["tpms/config"] = FakeTransport.resp(200, Fixtures.tpmsConfigObject)
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.loadAll()
        XCTAssertEqual(vm.brightnessHigh, 100)
        XCTAssertEqual(vm.psiMax, 10.0)
        XCTAssertTrue(vm.demoMode)
        XCTAssertTrue(vm.tpmsBle)
        XCTAssertFalse(vm.appBle)
        XCTAssertEqual(vm.tpmsLowPsi, 32.5, accuracy: 0.01)
        XCTAssertEqual(vm.tpmsStaleAfterMs, 15_000)
    }

    func testSettingsViewModelSavesConfig() async throws {
        let transport = FakeTransport()
        transport.responses["config"] = FakeTransport.resp(200, Fixtures.configObject)
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.loadAll()
        vm.brightnessHigh = 80
        transport.responses["config"] = FakeTransport.resp(200, Fixtures.configObjectSaved)
        await vm.saveConfig()
        XCTAssertEqual(transport.recordedMethods.last, "PUT")
        XCTAssertEqual(transport.recordedPaths.last, "config")
        let body = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertEqual(body["brightnessHigh"] as? Int, 80)
        XCTAssertEqual((body["dimSchedule"] as? [String: Any])?["enabled"] as? Bool, true)
    }

    func testSettingsViewModelRoundTripsAppBle() async throws {
        // appBle is still decoded from GET /config for backward compat, but the
        // app no longer exposes it — toggling via BLE would trap the app with no
        // UI to re-enable, so saveConfig/display must not echo appBle.
        let transport = FakeTransport()
        var enabledConfig = Fixtures.configObject
        enabledConfig["appBle"] = true
        transport.responses["config"] = FakeTransport.resp(200, enabledConfig)
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.loadAll()
        XCTAssertTrue(vm.appBle)

        transport.responses["config"] = FakeTransport.resp(200, Fixtures.configObject)
        transport.responses["themes/config"] = FakeTransport.resp(200, Fixtures.themesObject)
        vm.brightnessHigh = 80
        await vm.saveDisplay()
        XCTAssertTrue(transport.recordedBodies.contains { $0["brightnessHigh"] as? Int == 80 })
        XCTAssertFalse(transport.recordedBodies.contains { $0["appBle"] != nil }, "Display save must not echo appBle")
    }

    func testSettingsViewModelSelectPressureReferencePutsFlagAndAdoptsEcho() async throws {
        let session = AppSession(defaults: UserDefaults(suiteName: "pressure.ref.\(UUID().uuidString)")!)
        let transport = FakeTransport()
        var initial = Fixtures.themesObject
        initial["pressureAbsolute"] = false
        transport.responses["themes"] = FakeTransport.resp(200, initial)
        var echo = Fixtures.themesObject
        echo["pressureAbsolute"] = true
        transport.responses["themes/config"] = FakeTransport.resp(200, echo)
        let vm = SettingsViewModel()
        vm.appSession = session
        vm.reset(transport: transport)
        await vm.loadAll()
        XCTAssertFalse(session.pressureAbsolute)

        await vm.selectPressureReference(true)
        XCTAssertEqual(transport.recordedMethods.last, "PUT")
        XCTAssertEqual(transport.recordedPaths.last, "themes/config")
        let body = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertEqual(body["pressureAbsolute"] as? Bool, true)
        XCTAssertTrue(session.pressureAbsolute, "the PUT echo is the authority for the reference")
    }

    func testPressureReferenceAddsReferenceToBoostNumeralsOnly() {
        let session = AppSession(defaults: UserDefaults(suiteName: "pressure.ref.\(UUID().uuidString)")!)
        // Relative (default): gauge values pass through untouched.
        XCTAssertFalse(session.pressureAbsolute)
        XCTAssertEqual(session.displayPsi(3.24, ambientKpa: 101.3), 3.24, accuracy: 0.0001)

        session.applyPressureAbsolute(true)
        XCTAssertTrue(session.pressureAbsolute)
        // absolute = gauge + ambientKpa * 0.145037738 (contract factor).
        XCTAssertEqual(session.displayPsi(3.24, ambientKpa: 101.3),
                       3.24 + 101.3 * 0.145037738, accuracy: 0.0005)
        // A folded-flat sample (0.0 gauge) reads the reference: 101.325 kPa -> 14.696 psi.
        XCTAssertEqual(session.displayPsi(0, ambientKpa: 101.325), 14.6959, accuracy: 0.001)
        // Missing / non-positive ambient falls back to the standard atmosphere.
        XCTAssertEqual(session.displayPsi(0, ambientKpa: nil), 14.6959, accuracy: 0.001)
        XCTAssertEqual(session.displayPsi(0, ambientKpa: 0), 14.6959, accuracy: 0.001)
        XCTAssertEqual(session.displayPsi(0, ambientKpa: -5), 14.6959, accuracy: 0.001)
    }

    func testStatusViewModelAdoptsPressureAbsoluteFromStateOverThemes() async throws {
        let session = AppSession(defaults: UserDefaults(suiteName: "pressure.ref.\(UUID().uuidString)")!)
        let transport = FakeTransport()
        var themes = Fixtures.themesObject
        themes["pressureAbsolute"] = false
        transport.responses["themes"] = FakeTransport.resp(200, themes)
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        let vm = StatusViewModel()
        vm.appSession = session
        vm.reset(transport: transport)
        // Cancel the auto-started loops so this test owns the ordering.
        vm.stop()
        try? await Task.sleep(nanoseconds: 50_000_000)
        await vm.loadThemeNames(transport)
        XCTAssertFalse(session.pressureAbsolute, "/themes is the initial config source")

        await vm.forceRefresh()
        XCTAssertTrue(session.pressureAbsolute,
                      "a /state sample carrying the flag wins (live panel change / cold-start recovery)")
    }

    func testSettingsViewModelLoadsOBDStateFromState() async throws {
        let transport = FakeTransport()
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.refreshOBDState()
        XCTAssertEqual(vm.obdState?.state, 3)
        XCTAssertEqual(vm.obdPeerName, "vlinker fd+")
        XCTAssertEqual(vm.obdPeerAddr, "11:22:33:44:55:66")
    }

    func testSettingsViewModelForgetOBDPeerSendsObdForget() async throws {
        let transport = FakeTransport()
        transport.responses["obd/forget"] = FakeTransport.resp(200, ["ok": true])
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        vm.obdPeerName = "vlinker fd+"
        vm.obdPeerAddr = "11:22:33:44:55:66"
        await vm.forgetOBDPeer()
        XCTAssertEqual(transport.recordedMethods.last, "POST")
        XCTAssertEqual(transport.recordedPaths.last, "obd/forget")
        XCTAssertNil(vm.obdPeerName, "a successful forget clears the stored peer locally")
        XCTAssertNil(vm.obdPeerAddr)
        XCTAssertFalse(vm.isForgettingOBDPeer)
    }

    func testSettingsViewModelForgetOBDPeerSurfacesFailure() async throws {
        let transport = FakeTransport()
        transport.responses["obd/peer"] = FakeTransport.resp(404, ["error": "not found"])
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        vm.obdPeerName = "vlinker fd+"
        await vm.forgetOBDPeer()
        XCTAssertNotNil(vm.errorMessage, "an unsupported/absent firmware route must not silently clear the peer")
        XCTAssertEqual(vm.obdPeerName, "vlinker fd+")
    }

    func testOBDPhaseMapping() {
        func summary(_ state: Int?, peer: String? = nil) -> OBDSummary {
            OBDSummary(state: state, lastError: 0, peer: peer, peerAddr: "aa:bb:cc:dd:ee:ff",
                       uptimeMs: nil, ageMs: nil, valid: nil,
                       rpm: nil, coolantC: nil, batteryV: nil)
        }
        XCTAssertEqual(summary(nil).phase, .idle)
        XCTAssertEqual(summary(0).phase, .idle)
        XCTAssertEqual(summary(1).phase, .scanning)
        XCTAssertEqual(summary(2, peer: "vlinker fd+").phase, .connecting(name: "vlinker fd+"))
        XCTAssertEqual(summary(3, peer: "vlinker fd+").phase, .connecting(name: "vlinker fd+"))
        XCTAssertEqual(summary(4).phase, .connected)
        XCTAssertEqual(summary(5, peer: "vlinker fd+").phase, .connecting(name: "vlinker fd+"))
        XCTAssertEqual(summary(5).phase, .scanning)
    }

    func testSettingsViewModelSyncTimezoneSendsEpoch() async throws {
        let transport = FakeTransport()
        transport.responses["time"] = FakeTransport.resp(200, ["ok": true])
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.syncTimezone()
        XCTAssertEqual(transport.recordedMethods.last, "POST")
        XCTAssertEqual(transport.recordedPaths.last, "time")
        let body = try XCTUnwrap(transport.recordedBodies.last)
        // epochMs is optional on the firmware side, but sending it lets the gauge
        // calibrate its DS3231 from the phone clock; a 409 clock_rejected then
        // falls back to the same body without it.
        XCTAssertNotNil(body["epochMs"], "the phone epoch is sent so the gauge can calibrate its clock")
        XCTAssertNotNil(body["timezoneOffsetMinutes"])
        XCTAssertNotNil(body["timezoneTz"])
        XCTAssertEqual(vm.savedMessage, "Device timezone synced")
        XCTAssertNil(vm.errorMessage)
    }

    func testSettingsViewModelSyncTimezoneFallsBackWhenClockRejected() async throws {
        let transport = FakeTransport()
        // A valid DS3231 more than 5 minutes off the phone epoch rejects the
        // calibration with 409 clock_rejected; the timezone must still land.
        transport.responseQueues["time"] = [
            FakeTransport.resp(409, ["error": "clock_rejected"]),
            FakeTransport.resp(200, ["ok": true]),
        ]
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.syncTimezone()

        XCTAssertEqual(transport.recordedPaths, ["time", "time"],
                       "a 409 clock_rejected must be retried once")
        let first = try XCTUnwrap(transport.recordedBodies.first)
        XCTAssertNotNil(first["epochMs"], "the first attempt calibrates from the phone epoch")
        let retry = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertNil(retry["epochMs"], "the retry drops the epoch and saves the zone alone")
        XCTAssertEqual(retry["timezoneOffsetMinutes"] as? Int, first["timezoneOffsetMinutes"] as? Int)
        XCTAssertEqual(retry["timezoneTz"] as? String, first["timezoneTz"] as? String)
        XCTAssertEqual(vm.savedMessage, SettingsViewModel.clockRejectedMessage,
                       "the rescued sync must surface the clock rejection, not a plain success")
        XCTAssertNil(vm.errorMessage, "a rescued 409 must not leave an error set")
    }

    func testSettingsViewModelForceClockSendsForceAndEpoch() async throws {
        let transport = FakeTransport()
        transport.responses["time"] = FakeTransport.resp(200, ["ok": true])
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.forceClock()

        XCTAssertEqual(transport.recordedMethods, ["POST"])
        XCTAssertEqual(transport.recordedPaths, ["time"])
        let body = try XCTUnwrap(transport.recordedBodies.last)
        XCTAssertEqual(body["force"] as? Bool, true, "the forced action must set force: true")
        XCTAssertNotNil(body["epochMs"], "force: true requires the phone epoch")
        XCTAssertNotNil(body["timezoneOffsetMinutes"])
        XCTAssertNotNil(body["timezoneTz"])
        XCTAssertEqual(vm.savedMessage, "Gauge clock forced")
        XCTAssertNil(vm.errorMessage)
    }

    func testSettingsViewModelForceClockDoesNotRetryARejectedClock() async throws {
        let transport = FakeTransport()
        // A forced request is a deliberate override: if the gauge still rejects
        // it, that is a hard error, never the epoch-less zone-only retry.
        transport.responseQueues["time"] = [FakeTransport.resp(409, ["error": "clock_rejected"])]
        transport.responses["time"] = FakeTransport.resp(200, ["ok": true])
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.forceClock()

        XCTAssertEqual(transport.recordedPaths, ["time"],
                       "a forced request must not issue the epoch-less retry")
        XCTAssertEqual(vm.errorMessage, "Device: clock_rejected")
        XCTAssertNil(vm.savedMessage)
    }

    func testSettingsViewModelApplyTimezoneOptionPostsTimeThenSavesConfig() async throws {
        let transport = FakeTransport()
        transport.responses["config"] = FakeTransport.resp(200, Fixtures.configObject)
        transport.responses["time"] = FakeTransport.resp(200, ["ok": true])
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.loadAll()
        // The device config PUT echoes the saved values, so the fake must echo
        // the pacific timezone or applyConfig would reset the fields.
        var saved = Fixtures.configObject
        saved["timezoneOffsetMinutes"] = -480
        saved["timezoneTz"] = "PST8PDT,M3.2.0/2,M11.1.0/2"
        transport.responses["config"] = FakeTransport.resp(200, saved)
        // Selecting a curated option only updates the local fields; the explicit
        // save is what POSTs the timezone then persists the config.
        await vm.applyTimezoneOption("pacific")
        XCTAssertEqual(vm.timezoneSelection, "pacific")
        XCTAssertEqual(vm.timezoneOffset, -480)
        XCTAssertEqual(vm.timezoneTZ, "PST8PDT,M3.2.0/2,M11.1.0/2")

        await vm.saveTimezoneCustom()

        // The timezone POST carries the phone epoch (a clock calibration
        // attempt), immediately before the normal config save.
        XCTAssertTrue(transport.recordedPaths.contains("time"), "timezone POST should be recorded")
        let timeBody = try XCTUnwrap(
            transport.recordedBodies.first { $0["epochMs"] != nil },
            "timezone POST should be recorded"
        )
        XCTAssertNotNil(timeBody["epochMs"])
        XCTAssertEqual(timeBody["timezoneOffsetMinutes"] as? Int, -480)
        XCTAssertEqual(timeBody["timezoneTz"] as? String, "PST8PDT,M3.2.0/2,M11.1.0/2")
        XCTAssertEqual(transport.recordedMethods.last, "PUT")
        XCTAssertEqual(transport.recordedPaths.last, "config")
        XCTAssertEqual(transport.recordedBodies.last?["timezoneOffsetMinutes"] as? Int, -480)
    }

    func testSettingsViewModelTimezoneSelectionMapsFromLoadedConfig() async throws {
        let transport = FakeTransport()
        var eastern = Fixtures.configObject
        eastern["timezoneOffsetMinutes"] = -300
        eastern["timezoneTz"] = "EST5EDT,M3.2.0/2,M11.1.0/2"
        transport.responses["config"] = FakeTransport.resp(200, eastern)
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.loadAll()
        XCTAssertEqual(vm.timezoneSelection, "eastern")

        // An unlisted POSIX string falls back to the Custom path.
        var custom = Fixtures.configObject
        custom["timezoneTz"] = "MyZone5"
        transport.responses["config"] = FakeTransport.resp(200, custom)
        await vm.loadAll()
        XCTAssertEqual(vm.timezoneSelection, SettingsViewModel.customTimezoneID)
    }

    func testSettingsViewModelReportsLoadFailure() async {
        let transport = FakeTransport()
        let vm = SettingsViewModel()
        vm.reset(transport: transport)
        await vm.loadAll()
        XCTAssertFalse(vm.isLoading)
        XCTAssertNil(vm.config)
        XCTAssertNotNil(vm.errorMessage)
    }

    func testCalibrationViewModelLoadsAndCalibrates() async throws {
        let transport = FakeTransport()
        transport.responses["sensors/calibration"] = FakeTransport.resp(200, Fixtures.calibrationObject)
        let vm = CalibrationViewModel()
        vm.reset(transport: transport)
        await vm.load()
        XCTAssertEqual(vm.calibration?.live?.mapVolts, 2.4180)
        XCTAssertEqual(vm.calibration?.calibration?.offsetPsi, 0.290)

        transport.responses["sensors/calibration"] = FakeTransport.resp(200, Fixtures.calibrationObjectCalibrated)
        await vm.calibrate()
        XCTAssertEqual(transport.recordedMethods.last, "POST")
        XCTAssertEqual(transport.recordedPaths.last, "sensors/calibration")
        XCTAssertNotNil(vm.calibration?.calibration?.valid)
        XCTAssertNotNil(vm.successMessage)
    }

    func testCalibrationViewModelSavesSupplyVolts() async throws {
        let transport = FakeTransport()
        transport.responses["sensors/calibration"] = FakeTransport.resp(200, Fixtures.calibrationObject)
        let vm = CalibrationViewModel()
        vm.reset(transport: transport)
        await vm.load()
        XCTAssertEqual(vm.calibration?.calibration?.supplyVolts, 5.2)

        transport.responses["sensors/supply"] = FakeTransport.resp(200, Fixtures.calibrationObjectSupplySaved)
        await vm.setSupplyVolts(5.1)
        XCTAssertEqual(transport.recordedMethods.last, "PUT")
        XCTAssertEqual(transport.recordedPaths.last, "sensors/supply")
        XCTAssertEqual(transport.recordedBodies.last?["supplyVolts"] as? Double, 5.1)
        XCTAssertEqual(vm.calibration?.calibration?.supplyVolts, 5.1)
        XCTAssertNotNil(vm.successMessage)
        XCTAssertFalse(vm.isSavingSupply)
    }

    func testCalibrationViewModelRejectsOutOfRangeSupply() async throws {
        let transport = FakeTransport()
        transport.responses["sensors/calibration"] = FakeTransport.resp(200, Fixtures.calibrationObject)
        let vm = CalibrationViewModel()
        vm.reset(transport: transport)
        await vm.load()

        await vm.setSupplyVolts(6.0)
        XCTAssertFalse(transport.recordedPaths.contains("sensors/supply"))
        XCTAssertNotNil(vm.supplyFieldError)
        XCTAssertNil(vm.errorMessage)
        XCTAssertNil(vm.successMessage)
        XCTAssertFalse(vm.isSavingSupply)
    }

    func testLogsViewModelLoadsAndBuildsCSV() async throws {
        let transport = FakeTransport()
        transport.responses["logs?limit=1500"] = FakeTransport.resp(200, Fixtures.logsObject)
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        let vm = LogsViewModel()
        vm.reset(transport: transport)
        await vm.load(limit: 1500)
        XCTAssertEqual(vm.samples.count, 2)
        XCTAssertEqual(vm.samples[0].zone, "BOOST")
        XCTAssertEqual(vm.scopeLabel, "Last 5 minutes · 2 samples")

        let csv = vm.csvText()
        let lines = csv.split(separator: "\n")
        XCTAssertEqual(lines[0], "timestamp_local,utc_offset_minutes,epoch_ms,uptime_ms,psi,peakPsi,zone,demo")
        XCTAssertTrue(lines[1].contains(",1.50,2.00,BOOST,0"))
    }

    func testLogsViewModelFallsBackToBGL1Window() async throws {
        // The 5-minute /logs?limit=1500 window is the primary fetch; when it is
        // unavailable over a capped BLE link (no HTTP host), the 8-sample BGL1
        // diagnostic window is the last-resort error state.
        let transport = BleLogFallbackTransport()
        let vm = LogsViewModel()
        vm.reset(transport: transport)
        await vm.load(limit: 1500)
        XCTAssertEqual(vm.samples.count, 8)
        XCTAssertTrue(vm.scopeLabel.hasPrefix("BLE diagnostic window"))
        XCTAssertNotNil(vm.errorMessage, "degraded fallback must be reported as an error state")
    }

    func testLogsViewModelReusesDecodeCacheForUnchangedPayload() async throws {
        // Switching chips back to a window whose device payload is byte-identical
        // must skip the JSON decode: only the raw-body fetch happens again.
        let transport = FakeTransport()
        transport.responses["logs?limit=1500"] = FakeTransport.resp(200, Fixtures.logsObject)
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        let vm = LogsViewModel()
        vm.reset(transport: transport)
        await vm.load(limit: 1500)
        XCTAssertFalse(vm.lastLoadUsedCache, "first load must decode")
        XCTAssertEqual(vm.dataRevision, 1)
        await vm.load(limit: 1500)
        XCTAssertTrue(vm.lastLoadUsedCache, "identical payload must reuse the previous decode")
        XCTAssertEqual(vm.dataRevision, 3, "revision bumps on the stale cache publish AND the fresh publish so the chart invalidates")
        XCTAssertEqual(vm.samples.count, 2)
    }

    func testLogsViewModelInvalidatesDecodeCacheWhenPayloadChanges() async throws {
        // A changed payload for the same limit must re-decode (fresh data wins).
        let transport = FakeTransport()
        transport.responses["logs?limit=1500"] = FakeTransport.resp(200, Fixtures.logsObject)
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        let vm = LogsViewModel()
        vm.reset(transport: transport)
        await vm.load(limit: 1500)
        XCTAssertFalse(vm.lastLoadUsedCache)
        var changed = Fixtures.logsObject
        var samples = changed["samples"] as! [[String: Any]]
        samples.append(["tMs": 3000, "psi": 1.1, "peakPsi": 2.0, "zone": "BOOST", "demo": false])
        changed["samples"] = samples
        transport.responses["logs?limit=1500"] = FakeTransport.resp(200, changed)
        await vm.load(limit: 1500)
        XCTAssertFalse(vm.lastLoadUsedCache, "changed payload must invalidate the cache")
        XCTAssertEqual(vm.samples.count, 3)
    }

    func testLogsViewModelClearsDecodeCacheOnTransportChange() async throws {
        // A different transport/device is a different identity: the cache must
        // not survive reset even for a byte-identical payload.
        let transport = FakeTransport()
        transport.responses["logs?limit=1500"] = FakeTransport.resp(200, Fixtures.logsObject)
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        let vm = LogsViewModel()
        vm.reset(transport: transport)
        await vm.load(limit: 1500)
        let second = FakeTransport()
        second.responses["logs?limit=1500"] = FakeTransport.resp(200, Fixtures.logsObject)
        second.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        vm.reset(transport: second)
        await vm.load(limit: 1500)
        XCTAssertFalse(vm.lastLoadUsedCache, "transport change must clear the decode cache")
    }

    func testLogsViewModelWindowSwitchPublishesCachedSamplesWhileRevalidating() async throws {
        // Stale-while-revalidate: switching the window chip must put the
        // cached decoded samples for the TARGET limit on screen immediately,
        // while the fresh fetch is still in flight, then replace them in place.
        let transport = SlowLogTransport()
        transport.responses["logs?limit=1500"] = FakeTransport.resp(200, Fixtures.logsObject)
        transport.responses["logs?limit=300"] = FakeTransport.resp(200, Fixtures.logs300Object)
        transport.responses["state"] = FakeTransport.resp(200, Fixtures.stateObject)
        let vm = LogsViewModel()
        vm.reset(transport: transport)

        await vm.load(limit: 1500)
        XCTAssertEqual(vm.samples.count, 2)
        await vm.load(limit: 300)
        XCTAssertEqual(vm.samples.count, 1)

        transport.logDelay = 0.5
        let loadTask = Task { await vm.load(limit: 1500) }
        try await Task.sleep(nanoseconds: 150_000_000)

        XCTAssertTrue(vm.isLoading, "revalidation is still in flight")
        XCTAssertEqual(vm.window.limit, 1500, "chip switch targets the new window immediately")
        XCTAssertEqual(vm.samples.count, 2, "cached 5m samples are on screen before the fetch completes")
        XCTAssertEqual(vm.scopeLabel, "Last 5 minutes · 2 samples")
        XCTAssertTrue(vm.lastLoadUsedCache, "the on-screen publish is served from the decode cache")

        await loadTask.value
        XCTAssertFalse(vm.isLoading)
        XCTAssertEqual(vm.window.limit, 1500)
        XCTAssertEqual(vm.samples.count, 2)
    }

    func testLogPressureChartColumnCacheRebuildsOnlyOnKeyChange() {
        // The crosshair path must read the cached columns: a drag re-render with
        // an unchanged (revision, column count) must not rebuild the series.
        let cache = LogPressureChart.ColumnCache()
        let samples = (0..<100).map { index in
            LogSample(tMs: Int64(index), epochTs: nil, psi: Double(index), peakPsi: nil, zone: "BOOST", demo: true)
        }
        cache.update(revision: 1, samples: samples, columns: 10)
        XCTAssertEqual(cache.rebuildCount, 1)
        XCTAssertEqual(cache.series.count, 10)
        XCTAssertEqual(cache.series, LogPressureChart.series(samples.map(\.psi), columns: 10))

        cache.update(revision: 1, samples: samples, columns: 10)
        XCTAssertEqual(cache.rebuildCount, 1, "unchanged key must reuse cached columns")

        cache.update(revision: 2, samples: samples, columns: 10)
        XCTAssertEqual(cache.rebuildCount, 2, "revision bump (fresh data) must rebuild at the same column count")

        cache.update(revision: 2, samples: samples, columns: 5)
        XCTAssertEqual(cache.rebuildCount, 3, "column count change (rotation/width) must rebuild")
        XCTAssertEqual(cache.series.count, 5)
    }

    func testLogPressureChartColumnCacheTracksDomainExtrema() {
        let cache = LogPressureChart.ColumnCache()
        cache.update(revision: 1, samples: [
            LogSample(tMs: 0, epochTs: nil, psi: -12.5, peakPsi: nil, zone: "VAC", demo: true),
            LogSample(tMs: 1, epochTs: nil, psi: 9.5, peakPsi: nil, zone: "BOOST", demo: true),
        ], columns: 4)
        XCTAssertEqual(cache.minimum, -12.5)
        XCTAssertEqual(cache.maximum, 9.5)
    }

    func testCSVUsesDeviceOffset() {
        let state = try! JSONDecoder().decode(GaugeState.self, from: Data(Fixtures.stateJSON.utf8))
        let sample = LogSample(tMs: 10_000, epochTs: nil, psi: 1.5, peakPsi: 2.0, zone: "BOOST", demo: false)
        let csv = LogsViewModel.csv(from: [sample], anchor: state)
        let lines = csv.split(separator: "\n")
        XCTAssertTrue(lines[1].contains("2026-"))
        XCTAssertTrue(lines[1].contains("1.50,2.00,BOOST,0"))
        let columns = lines[1].split(separator: ",")
        XCTAssertGreaterThan(Int64(columns[2]) ?? 0, 0)
    }

    // MARK: - Theme switch failure paths (H1/H2/H4)

    func testH1_CACHE_STALE_SILENT_NOTHING_TELLS_USER() async throws {
        // Real-device probe: on-disk cache seeded with theme A (dyno-cell),
        // then the link degrades so GET /themes fails/times out. The board may
        // have moved (a lost PUT echo earlier switched it) but the app cannot
        // see it. resyncActiveTheme() re-applies the cache on EVERY launch
        // BEFORE the fetch, and its `catch { /* keep current state */ }` is
        // silent — nothing anywhere tells the user the preview is stale.
        defer { UserDefaults.standard.removeObject(forKey: "themes.cachedPayload") }
        UserDefaults.standard.removeObject(forKey: "themes.cachedPayload")

        // Seed the on-disk cache via a healthy resync.
        let good = FakeTransport()
        good.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: good)
        await vm.resyncActiveTheme()
        XCTAssertEqual(vm.activeThemeID, "dyno-cell")
        XCTAssertNotNil(UserDefaults.standard.data(forKey: "themes.cachedPayload"),
                        "resync success persists the ThemeList to disk")

        // Link degrades: GET /themes times out, exactly the real-device
        // "response silently vanishes" window.
        let failing = FailingThemesTransport()
        vm.reset(transport: failing)
        await vm.resyncActiveTheme()

        // FIXED (H1): the stale cache still applies (it is all we have), but
        // the fetch failure is now surfaced — the user is told the preview
        // may be stale instead of nothing.
        XCTAssertEqual(vm.activeThemeID, "dyno-cell",
                       "the cached state still applies when the fetch fails — it is the last known state")
        XCTAssertNotNil(vm.errorMessage,
                        "FIXED: resyncActiveTheme surfaces the fetch failure instead of swallowing it")

        // The failed fetch does NOT invalidate the cache, so the same stale
        // payload re-applies on every subsequent launch: survives restart.
        let data = try XCTUnwrap(UserDefaults.standard.data(forKey: "themes.cachedPayload"))
        let cached = try JSONDecoder().decode(ThemeList.self, from: data)
        XCTAssertEqual(cached.activeThemeId, "dyno-cell",
                       "KNOWN-BUG DEMO: a failed fetch leaves the stale cache in place for the next launch")

        // Second "launch" (fresh VM, same disk): the stale cache wins again,
        // and the failure is surfaced on the fresh VM too.
        // (The VM holds its transport weakly, so keep a strong local reference.)
        let relaunch = ThemesViewModel()
        let relaunchFailing = FailingThemesTransport()
        relaunch.reset(transport: relaunchFailing)
        await relaunch.resyncActiveTheme()
        XCTAssertEqual(relaunch.activeThemeID, "dyno-cell")
        XCTAssertNotNil(relaunch.errorMessage,
                        "FIXED: the surfaced failure survives relaunch while the fetch keeps failing")
    }

    func testH2_LOST_PUT_ECHO_boardSwitchesPreviewFrozen() async throws {
        // Real-device probe: tapping a theme row sends PUT /themes/active which
        // ALWAYS reaches the board (firmware serial confirms every switch) but
        // the echoed ThemeList response is lost — the BLE response-notification
        // path is down (stale CCCD after a board reboot). The board applies
        // neon; the app never learns.
        let transport = FakeTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        await vm.load()
        XCTAssertEqual(vm.activeThemeID, "dyno-cell")
        XCTAssertNil(vm.errorMessage)

        // No response registered for PUT themes/active → the echo never arrives.
        // After the fix, the lost echo triggers a reconcile GET, which succeeds
        // (registered) and reports the board's real state.
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObjectActiveNeon)
        await vm.select("neon")
        XCTAssertEqual(transport.recordedPaths.last, "themes",
                       "FIXED: the lost echo triggers a reconcile GET after the PUT")
        XCTAssertEqual(vm.activeThemeID, "neon",
                       "FIXED: the app adopts the board's authoritative theme — preview unfreezes")
        XCTAssertNil(vm.errorMessage,
                     "FIXED: the switch actually succeeded, so the transient error is cleared")
    }

    func testFailedThemeLoadReleasesApplyAndAllowsReload() async {
        let transport = FakeTransport()
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        transport.responses["themes"] = FakeTransport.resp(503, [:])
        await vm.load()
        XCTAssertFalse(vm.isLoading)
        XCTAssertNotNil(vm.errorMessage)
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        await vm.load()
        XCTAssertNil(vm.errorMessage)
        XCTAssertEqual(vm.activeThemeID, "dyno-cell")
    }

    func testMissingNeonReplyRequiresMatchingReadbackBeforeClearingDraft() async throws {
        let transport = FakeTransport()
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObjectActiveNeon)
        await vm.resyncActiveTheme()
        let neon = try XCTUnwrap(vm.themes.first(where: { $0.id == "neon" }))
        let confirmed = try XCTUnwrap(vm.colorHex(for: neon, key: "boost"))
        vm.setColor("#123456", for: "neon", key: "boost")
        // No PUT response. The first readback still has the old color.
        await vm.saveOptions(for: "neon")
        XCTAssertNotNil(vm.errorMessage)
        XCTAssertEqual(vm.themeColorEdits["neon"]?["boost"], "#123456")
        // Now a missing PUT echo is followed by a matching board snapshot.
        vm.setColor(confirmed, for: "neon", key: "boost")
        await vm.saveOptions(for: "neon")
        XCTAssertNil(vm.errorMessage)
        XCTAssertNil(vm.themeColorEdits["neon"])
        XCTAssertEqual(transport.recordedPaths, ["themes", "themes/config", "themes", "themes/config", "themes"])
    }

    func testNeonEditsSurviveEarlierReplyAndApplyOmitsConfirmedPreset() async throws {
        let transport = HeldThemeWrites()
        let vm = ThemesViewModel()
        vm.reset(transport: transport)
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObjectActiveNeon)
        await vm.resyncActiveTheme()
        var writes = transport.writes.stream.makeAsyncIterator()
        defer { transport.writes.continuation.finish() }
        vm.setNeonLayout(2)
        let first = await writes.next()
        let marquee = try XCTUnwrap(first)
        XCTAssertEqual(marquee.body["neonLayout"] as? Int, 2)
        vm.setNeonLayout(1)
        vm.setNeonLayout(0)
        vm.setColor("#123456", for: "neon", key: "boost")
        marquee.reply(layout: 2)
        let second = await writes.next()
        let tube = try XCTUnwrap(second)
        XCTAssertEqual(tube.body["neonLayout"] as? Int, 0)
        XCTAssertEqual(vm.neonLayout, 0)
        XCTAssertEqual(vm.themeColorEdits["neon"]?["boost"], "#123456")
        tube.reply(layout: 0)
        let save = Task { await vm.saveOptions(for: "neon") }
        let last = await writes.next()
        let apply = try XCTUnwrap(last)
        XCTAssertNil(apply.body["neonPreset"])
        XCTAssertEqual(apply.body["colors"] as? [String: String], ["boost": "#123456"])
        apply.reply(layout: 0)
        await save.value
        XCTAssertNil(vm.themeColorEdits["neon"])
    }

    func testH4_StaleLoadDoesNotClobberNewerSelect() async throws {
        // Real-device probe: `.task { load() }` fires a GET /themes that is
        // enqueued on the serialized BLE link ahead of the user's tap. The GET
        // captures the PRE-switch activeThemeId; when it finally lands, load()'s
        // apply() — which carries NO activationSeq — overwrites the newer
        // select() result, and the preview silently snaps back to the old theme.
        let transport = GateThemesTransport()
        transport.responses["themes"] = FakeTransport.resp(200, Fixtures.themesObject)
        transport.responses["themes/active"] = FakeTransport.resp(200, Fixtures.themesObjectActiveNeon)
        let vm = ThemesViewModel()
        vm.reset(transport: transport)

        let loadTask = Task { await vm.load() }
        defer { transport.release() }
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline && !transport.getInFlight {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(transport.getInFlight, "load()'s GET /themes must be in flight on the serialized link")

        await vm.select("neon")
        XCTAssertEqual(vm.activeThemeID, "neon", "select's echo applied — board and app briefly agree")
        XCTAssertNil(vm.errorMessage)

        // The stale GET (captured before the PUT) returns dyno-cell. Its
        // response must not overwrite the newer activation.
        transport.release()
        await loadTask.value
        XCTAssertEqual(vm.activeThemeID, "neon",
                       "a stale load response must not overwrite the newer selection")
        XCTAssertNil(vm.errorMessage)
    }

    // MARK: - Helpers

    /// The Neon setters are synchronous (they spawn their PUT as an internal
    /// Task so the SwiftUI binding's `set` never awaits); yield the main actor
    /// until the spawned task's PUT lands on the fake transport.
    private func waitUntilPutRecorded(
        _ transport: FakeTransport, timeout: TimeInterval = 2, file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline && !transport.recordedPaths.contains("themes/config") {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(
            transport.recordedPaths.contains("themes/config"),
            "the setter's PUT task must reach the transport", file: file, line: line
        )
    }

    private func waitForState(_ vm: StatusViewModel) async throws -> GaugeState {
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            if let state = await MainActor.run(body: { vm.state }) {
                return state
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        let unwrapped = await MainActor.run(body: { vm.state })
        return try XCTUnwrap(unwrapped)
    }
}

private final class BleLogFallbackTransport: FakeTransport {
    override func get(_ path: String) async throws -> Resp {
        if path.hasPrefix("logs") { throw TransportError.badLogFormat }
        return try await super.get(path)
    }

    override func readLogSamples(limit: Int) async throws -> [LogSample] {
        // The capped BLE Log characteristic: the last 8 BGL1 samples.
        (0..<8).map { index in
            LogSample(tMs: Int64(index) * 200, epochTs: nil, psi: 2.0, peakPsi: 3.0, zone: "BOOST", demo: true)
        }
    }
}

/// Delays only the /logs fetch so tests can observe the stale-while-revalidate
/// publish while a refresh is still in flight.
private final class SlowLogTransport: FakeTransport {
    var logDelay: TimeInterval = 0

    override func get(_ path: String) async throws -> Resp {
        if path.hasPrefix("logs"), logDelay > 0 {
            try? await Task.sleep(nanoseconds: UInt64(logDelay * 1_000_000_000))
        }
        return try await super.get(path)
    }
}

/// GET /themes always fails (the real-device "responses silently vanish"
/// window). Everything else falls through to the fake.
private final class FailingThemesTransport: FakeTransport {
    override func get(_ path: String) async throws -> Resp {
        if path == "themes" { throw URLError(.timedOut) }
        return try await super.get(path)
    }
}

/// Holds load()'s GET /themes in flight until the test releases it, modelling
/// the serialized BLE link queuing a read ahead of the user's tap.
private final class GateThemesTransport: FakeTransport {
    private let lock = NSLock()
    private var _getInFlight = false
    private var _releaseGET = false

    var getInFlight: Bool {
        lock.lock(); defer { lock.unlock() }
        return _getInFlight
    }

    func release() {
        lock.lock(); defer { lock.unlock() }
        _releaseGET = true
    }

    override func get(_ path: String) async throws -> Resp {
        if path == "themes" {
            lock.lock(); _getInFlight = true; lock.unlock()
            while true {
                lock.lock()
                let release = _releaseGET
                lock.unlock()
                if release { break }
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
        }
        return try await super.get(path)
    }
}

enum Fixtures {
    static let stateObject: [String: Any] = [
        "psi": 3.24,
        "peakPsi": 4.5,
        "zone": "BOOST",
        "demo": false,
        "brightness": 100,
        "firmwareVersion": "v0.8.0",
        "uptimeMs": 1_234_000,
        "epochMs": 1_784_000_000_000,
        "timezoneOffsetMinutes": -240,
        "activeThemeId": "dyno-cell",
        "activePage": 0,
        "pressureAbsolute": true,
        "display": [
            "renderFps": 60,
            "gaugeDemandPerSecond": 62,
            "worstRenderUs": 8000,
        ],
        "sensors": [
            "adsPresent": true,
            "bmpPresent": true,
            "fault": false,
            "mapVolts": 1.4180,
            "mapAbsKpa": 123.4,
            "ambientKpa": 101.3,
        ],
        "tpms": [
            "status": 0,
            "lowPsi": 32.0,
            "wheels": [
                ["psi": 32.5, "valid": true],
                ["psi": 33.0, "valid": true],
                ["psi": 31.8, "valid": true],
                ["psi": 32.8, "valid": true],
            ],
        ],
        "obd": [
            "state": 3,
            "lastError": 0,
            "peer": "vlinker fd+",
            "peerAddr": "11:22:33:44:55:66",
            "uptimeMs": 9000,
            "ageMs": 120,
            "valid": true,
            "lastReply": "41 0C 58",
            "protocol": "ISO 15765-4",
            "rpm": 900.0,
            "speedKph": 0.0,
            "coolantC": 88.0,
            "mapKpa": 33.0,
            "iatC": 31.0,
            "throttlePct": 18.0,
            "mafGps": 5.2,
            "fuelPct": 62.0,
            "batteryV": 12.4,
        ],
    ]

    static let stateJSON = """
    {"psi":3.24,"peakPsi":4.5,"zone":"BOOST","demo":false,"brightness":100,"firmwareVersion":"v0.8.0","uptimeMs":1234000,"epochMs":1784000000000,"timezoneOffsetMinutes":-240,"activeThemeId":"dyno-cell","activePage":0,"display":{"renderFps":60,"gaugeDemandPerSecond":62,"worstRenderUs":8000},"sensors":{"adsPresent":true,"bmpPresent":true,"fault":false,"mapVolts":1.418,"mapAbsKpa":123.4,"ambientKpa":101.3},"tpms":{"status":0,"lowPsi":32.0,"wheels":[{"psi":32.5,"valid":true},{"psi":33.0,"valid":true},{"psi":31.8,"valid":true},{"psi":32.8,"valid":true}]},"obd":{"state":3,"lastError":0,"peer":"vlinker fd+","peerAddr":"11:22:33:44:55:66","uptimeMs":9000,"ageMs":120,"valid":true,"lastReply":"41 0C 58","protocol":"ISO 15765-4","rpm":900.0,"speedKph":0.0,"coolantC":88.0,"mapKpa":33.0,"iatC":31.0,"throttlePct":18.0,"mafGps":5.2,"fuelPct":62.0,"batteryV":12.4}}
    """

    static let themesObject: [String: Any] = [
        "activeThemeId": "dyno-cell",
        "demoMode": true,
        "demoFastSweep": false,
        "tpmsBle": true,
        "pressureUnit": "psi",
        "pressureAbsolute": true,
        "rotation": 0,
        "regionDBuf": true,
        "bigDigitStaticBg": true,
        "bigDigitColorText": false,
        "bigDigitStaticColor": "#000000",
        "bigDigitTextColor": "#ffffff",
        "arcGradient": false,
        "hudGradient": false,
        "hudTrueBlack": false,
        "dynoTrueBlack": false,
        "vaultFace": "#05281a",
        "vaultVignette": 60,
        "vaultNeedleRed": false,
        "vaultNeedleTail": false,
        "neonLayout": 1,
        "neonFont": 1,
        "neonPreset": 2,
        "neonMarqueeSpin": false,
        "themes": [
            [
                "id": "dyno-cell",
                "name": "Dyno Cell",
                "style": "arc",
                "colors": [
                    "face": "#090A0D", "track": "#20242C", "text": "#F5F7FA",
                    "muted": "#8C95A3", "vacuum": "#4DD2FF", "boost": "#B8F35A",
                    "overboost": "#FF4F6D", "zero": "#FFFFFF",
                ],
                "customized": false,
            ],
            [
                "id": "neon",
                "name": "Neon",
                "style": "neon",
                "colors": [
                    "face": "#000000", "track": "#241038", "text": "#FFFFFF",
                    "muted": "#5A3A7A", "vacuum": "#8B3DFF", "boost": "#FF2BD6",
                    "overboost": "#FF6A00", "zero": "#FFFFFF",
                ],
                "customized": false,
            ],
        ],
    ]

    static let themesObjectActiveNeon: [String: Any] = {
        var object = themesObject
        object["activeThemeId"] = "neon"
        return object
    }()

    /// Same list with Neon's board-committed palette flagged customized
    /// (`boost_theme_is_customized()` reports the COMMITTED colors against the
    /// preset baseline) — the server half of the reset-button visibility.
    static let themesObjectNeonCustomized: [String: Any] = {
        var object = themesObject
        var themes = object["themes"] as! [[String: Any]]
        themes = themes.map { theme in
            var theme = theme
            if theme["id"] as? String == "neon" { theme["customized"] = true }
            return theme
        }
        object["themes"] = themes
        return object
    }()

    /// Neon reverted to the preset baseline (`customized` false) — the echo
    /// after Apply-of-preset-matching-edits or a reset.
    static let themesObjectNeonPristine: [String: Any] = themesObject

    static let configObject: [String: Any] = [
        "brightnessHigh": 100,
        "brightnessLow": 12,
        "dimSchedule": ["enabled": true, "startMinutes": 1260, "endMinutes": 420],
        "timezoneOffsetMinutes": -240,
        "timezoneTz": "EST5EDT,M3.2.0/2,M11.1.0/2",
        "activeThemeId": "dyno-cell",
        "psiMin": -15.0,
        "psiMax": 10.0,
        "psiOverboost": 8.0,
        "zeroAngle": 236.25,
        "appBle": false,
    ]

    static let configObjectSaved: [String: Any] = {
        var object = configObject
        object["brightnessHigh"] = 80
        return object
    }()

    static let tpmsConfigObject: [String: Any] = [
        "lowKpa": 224.0,
        "lowPsi": 32.5,
        "staleAfterMs": 15_000,
    ]

    static let calibrationObject: [String: Any] = [
        "supplyVolts": 5.2,
        "live": [
            "adsPresent": true,
            "bmpPresent": true,
            "fault": false,
            "mapVolts": 2.4180,
            "mapAgeMs": 12,
            "nominalKpa": 153.2,
            "correctedKpa": 155.2,
            "bmpKpa": 101.3,
            "bmpAgeMs": 45,
            "bmpUpdates": 4000,
            "ambientIsFallback": false,
        ],
        "calibration": [
            "valid": true,
            "version": 1,
            "offsetKpa": 2.0,
            "offsetPsi": 0.290,
            "supplyVolts": 5.2,
            "refMapVolts": 1.2250,
            "refNominalKpa": 99.3,
            "refBmpKpa": 101.3,
            "samples": 120,
            "epochMs": 1_784_000_000_000,
        ],
    ]

    static let calibrationObjectCalibrated: [String: Any] = {
        var object = calibrationObject
        var cal = object["calibration"] as! [String: Any]
        cal["version"] = 2
        object["calibration"] = cal
        return object
    }()

    static let calibrationObjectSupplySaved: [String: Any] = {
        var object = calibrationObject
        object["supplyVolts"] = 5.1
        var cal = object["calibration"] as! [String: Any]
        cal["supplyVolts"] = 5.1
        object["calibration"] = cal
        return object
    }()

    static let logsObject: [String: Any] = [
        "samples": [
            ["tMs": 1000, "psi": 1.5, "peakPsi": 2.0, "zone": "BOOST", "demo": false],
            ["tMs": 2000, "psi": -0.5, "peakPsi": 2.0, "zone": "VAC", "demo": false],
        ],
    ]

    static let logs300Object: [String: Any] = [
        "samples": [
            ["tMs": 500, "psi": 2.5, "peakPsi": 3.0, "zone": "BOOST", "demo": false],
        ],
    ]
}

/// Let the test choose exactly when each simulated gauge reply arrives.
private final class HeldThemeWrites: FakeTransport {
    struct Write {
        let body: [String: Any]
        let completion: CheckedContinuation<Resp, Never>
        func reply(layout: Int) {
            var echo = Fixtures.themesObjectActiveNeon
            echo["neonLayout"] = layout
            completion.resume(returning: FakeTransport.resp(200, echo))
        }
    }
    let writes = AsyncStream<Write>.makeStream()
    override init() {
        super.init()
        let wire = writes.continuation
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) { wire.finish() }
    }

    override func send(_ method: String, path: String, body: [String: Any]) async throws -> Resp {
        await withCheckedContinuation { completion in
            writes.continuation.yield(Write(body: body, completion: completion))
        }
    }
}
