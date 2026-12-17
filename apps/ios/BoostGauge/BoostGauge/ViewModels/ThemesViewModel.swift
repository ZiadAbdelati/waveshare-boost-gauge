import Foundation

/// `@MainActor`: every `@Published` mutation is main-actor-isolated (r9 F1).
@MainActor
final class ThemesViewModel: ObservableObject {
    @Published var themes: [Theme] = []
    @Published var activeThemeID: String?
    @Published var configuration: ThemeList?
    @Published private(set) var gaugeConfiguration: [String: Any] = [:]
    /// Pressure-display unit from the last `/themes` payload; injected into the
    /// web preview so the bundled renderer draws the selected unit.
    @Published private(set) var pressureUnit = PressureUnit.psi
    /// Pressure reference from the last `/themes` payload; injected into the
    /// web preview so the bundled renderer draws the selected reference
    /// (reference contract). `false` = relative (gauge), `true` = absolute.
    @Published private(set) var pressureAbsolute = false
    /// LIVE ambient reference (`/state.sensors.ambientKpa`) for the preview's
    /// Absolute-mode numeral. The canonical `web/app.js` reads
    /// `state.ambientKpa`; this mirror never runs `renderState()`, so the value
    /// is snapshotted from `/state` on each themes load (the same best-effort
    /// GET Android's themes load performs) and injected into the payload.
    /// `nil` leaves the renderer's standard-atmosphere fallback intact.
    @Published private(set) var ambientKpa: Double?
    @Published var isLoading = false
    @Published var errorMessage: String?

    @Published var arcGradient = false
    @Published var hudGradient = false
    @Published var hudTrueBlack = false
    @Published var dynoTrueBlack = false
    @Published var bigDigitStaticBg = false
    @Published var bigDigitColorText = false
    @Published var bigDigitStaticColor = "#000000"
    @Published var bigDigitTextColor = "#ffffff"
    @Published var vaultFace = "#05281a"
    @Published var vaultVignette = 60
    @Published var vaultNeedleRed = false
    @Published var vaultNeedleTail = false
    @Published var neonLayout = 1
    @Published var neonFont = 0
    @Published var neonPreset = 0
    @Published var neonMarqueeSpin = false
    @Published private(set) var themeColorEdits: [String: [String: String]] = [:]
    /// Server-reported palette per theme (USER EDITS live in
    /// `themeColorEdits`). Rebuilt from every applied ThemeList; the fallback
    /// behind `colorHex`, so an unedited save never echoes the server palette
    /// back onto the wire (field bug 2026-09-09).
    private var serverColorBaselines: [String: [String: String]] = [:]

    private weak var transport: GaugeTransport?
    /// Shared session; the unit decoded from `/themes` is mirrored app-wide.
    weak var appSession: AppSession?
    private var isFetching = false
    private var connectionRevision = 0
    private var writeRevision = 0
    private var lastWrite: Task<Void, Never>?
    private var neonDrain: Task<Void, Never>?
    private var pendingNeon: [String: AnyHashable] = [:]
    private var queuedNeon: Set<String> = []

    func reset(transport: GaugeTransport?) {
        assertMainThread()
        guard self.transport !== transport else { return }
        connectionRevision += 1
        isLoading = false
        isFetching = false
        lastWrite?.cancel()
        neonDrain?.cancel()
        lastWrite = nil
        neonDrain = nil
        pendingNeon = [:]
        queuedNeon = []
        self.transport = transport
        themes = []
        activeThemeID = nil
        configuration = nil
        errorMessage = nil
        ambientKpa = nil
        themeColorEdits = [:]
        serverColorBaselines = [:]
    }

    func resyncActiveTheme() async {
        await fetch(includePreviewInputs: false)
    }

    // Last confirmed theme list, so tab re-entry renders instantly instead of
    // waiting a BLE round-trip for the fetch.
    private static let themeCacheKey = "themes.cachedPayload"
    private static func cacheThemeList(_ list: ThemeList) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        UserDefaults.standard.set(data, forKey: themeCacheKey)
    }
    private static func cachedThemeList() -> ThemeList? {
        guard let data = UserDefaults.standard.data(forKey: themeCacheKey) else { return nil }
        return try? JSONDecoder().decode(ThemeList.self, from: data)
    }

    func load() async {
        await fetch(includePreviewInputs: true)
    }

    private func fetch(includePreviewInputs: Bool) async {
        guard !isFetching else { return }
        guard let transport else {
            errorMessage = "No active transport — connect in Settings."
            return
        }
        let connection = connectionRevision
        let writes = writeRevision
        let writeInProgress = lastWrite != nil
        isFetching = true
        defer {
            if connection == connectionRevision {
                isFetching = false
                isLoading = false
            }
        }
        if configuration == nil, let cached = Self.cachedThemeList() {
            apply(cached)
        }
        isLoading = themes.isEmpty

        do {
            async let themeResp = Self.get("themes", through: transport, timeout: 6)
            async let configResp: Resp? = includePreviewInputs
                ? try? Self.get("config", through: transport, timeout: 3) : nil
            async let stateResp: Resp? = includePreviewInputs
                ? try? Self.get("state", through: transport, timeout: 3) : nil
            let response = try await themeResp
            guard connection == connectionRevision, !Task.isCancelled else { return }
            isLoading = false
            guard response.status == 200 else {
                errorMessage = APIErrorText.from(response)
                return
            }
            let list = try JSONDecoder().decode(ThemeList.self, from: response.body)
            if writes == writeRevision, !writeInProgress {
                apply(list)
                if pendingNeon.isEmpty { errorMessage = nil }
            }
            let gaugeConfig = (await configResp).flatMap { try? $0.jsonObject() }
            let ambient = (await stateResp)
                .flatMap { try? JSONDecoder().decode(GaugeState.self, from: $0.body) }?
                .sensors?.ambientKpa
            guard connection == connectionRevision, !Task.isCancelled else { return }
            if includePreviewInputs {
                gaugeConfiguration = gaugeConfig ?? [:]
                ambientKpa = ambient
            }
        } catch {
            guard connection == connectionRevision, !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    private static func get(_ path: String, through transport: GaugeTransport, timeout: TimeInterval) async throws -> Resp {
        if let ble = transport as? BleTransport {
            return try await ble.send("GET", path: path, body: [:], timeout: timeout, maxRetries: 0)
        }
        return try await transport.get(path)
    }

    func previewPayload(for theme: Theme) -> [String: Any] {
        var colors: [String: Any] = [:]
        for key in Self.paletteKeys {
            if let value = colorHex(for: theme, key: key) { colors[key] = value }
        }
        let themeObject: [String: Any] = [
            "id": theme.id,
            "name": theme.name,
            "style": theme.style ?? "arc",
            "colors": colors,
            "customized": theme.customized ?? false,
        ]
        var payload: [String: Any] = [
            "theme": themeObject,
            "config": gaugeConfiguration,
            "settings": [
                "pressureUnit": pressureUnit,
                "pressureAbsolute": pressureAbsolute,
                "arcGradient": arcGradient,
                "hudGradient": hudGradient,
                "hudTrueBlack": hudTrueBlack,
                "dynoTrueBlack": dynoTrueBlack,
                "bigDigitStaticBg": bigDigitStaticBg,
                "bigDigitColorText": bigDigitColorText,
                "bigDigitStaticColor": bigDigitStaticColor,
                "bigDigitTextColor": bigDigitTextColor,
                "vaultFace": vaultFace,
                "vaultVignette": vaultVignette,
                "vaultNeedleRed": vaultNeedleRed,
                "vaultNeedleTail": vaultNeedleTail,
                "neonLayout": neonLayout,
                "neonFont": neonFont,
                "neonPreset": neonPreset,
                "neonMarqueeSpin": neonMarqueeSpin,
            ],
        ]
        // Live reference for the preview's Absolute-mode numeral. Omitted when
        // no /state read is available: the canonical renderer then falls back
        // to the standard atmosphere, exactly as the dashboard does for a
        // missing ambient. Relative mode ignores the key either way.
        if let ambientKpa { payload["ambientKpa"] = ambientKpa }
        return payload
    }

    func select(_ id: String) async {
        await enqueueWrite {
            await self.put("themes/active", body: ["id": id], reconcileActivation: true)
        }.value
    }

    func saveOptions(for themeID: String) async {
        var body: [String: Any]
        switch themeID {
        case "dyno-cell":
            body = ["arcGradient": arcGradient, "dynoTrueBlack": dynoTrueBlack]
        case "vault-tec":
            body = [
                "vaultFace": vaultFace,
                "vaultVignette": vaultVignette,
                "vaultNeedleRed": vaultNeedleRed,
                "vaultNeedleTail": vaultNeedleTail,
            ]
        case "night-city":
            body = ["hudGradient": hudGradient, "hudTrueBlack": hudTrueBlack]
        case "big-digit":
            body = [
                "bigDigitStaticBg": bigDigitStaticBg,
                "bigDigitColorText": bigDigitColorText,
                "bigDigitStaticColor": bigDigitStaticColor,
                "bigDigitTextColor": bigDigitTextColor,
            ]
        case "neon":
            let edits = themeColorEdits[themeID] ?? [:]
            if edits.isEmpty, neonDrain != nil { return }
            await enqueueWrite {
                let fields = self.pendingNeon
                guard !fields.isEmpty || !edits.isEmpty else { return }
                var patch = fields.mapValues { $0.base }
                patch["id"] = themeID
                if !edits.isEmpty { patch["colors"] = edits }
                await self.put("themes/config", body: patch, neonFields: fields, colorEdits: edits)
            }.value
            return
        default:
            return
        }
        // Only USER-EDITED zone colors ride along. An always-sent palette
        // (field bug 2026-09-09) overwrote the zones a neonPreset had just
        // repainted — the firmware parses neonPreset first, then the id+colors
        // branch. The web UI sends the options alone for the same flow. The
        // firmware seeds colors from current values and only overwrites named
        // keys, so a partial dict is correct.
        let edited = themeColorEdits[themeID] ?? [:]
        if !edited.isEmpty {
            body["colors"] = edited
        }
        body["id"] = themeID
        let patch = body
        await enqueueWrite {
            await self.put("themes/config", body: patch, colorEdits: edited)
        }.value
    }

    func resetColors(for themeID: String) async {
        let edits = themeColorEdits[themeID] ?? [:]
        await enqueueWrite {
            await self.put("themes/config", body: ["id": themeID, "reset": true], colorEdits: edits)
        }.value
    }

    /// Both unsaved edits and committed customized colors can be reset.
    func showsResetColors(for themeID: String) -> Bool {
        if let edits = themeColorEdits[themeID], !edits.isEmpty { return true }
        return themes.first { $0.id == themeID }?.customized == true
    }

    // MARK: - Neon immediate applies

    func setNeonPreset(_ value: Int) {
        guard (0...3).contains(value), value != neonPreset else { return }
        neonPreset = value
        queueNeonField("neonPreset", value: value)
    }

    func setNeonLayout(_ value: Int) {
        guard (0...2).contains(value) else { return }
        neonLayout = value
        queueNeonField("neonLayout", value: value)
    }

    func setNeonFont(_ value: Int) {
        guard (0...1).contains(value) else { return }
        neonFont = value
        queueNeonField("neonFont", value: value)
    }

    func setNeonMarqueeSpin(_ value: Bool) {
        neonMarqueeSpin = value
        queueNeonField("neonMarqueeSpin", value: value)
    }

    private func queueNeonField(_ key: String, value: AnyHashable) {
        pendingNeon[key] = value
        queuedNeon.insert(key)
        guard neonDrain == nil else { return }
        neonDrain = enqueueWrite {
            // Keep only the newest value per control queued during a round trip.
            while !self.queuedNeon.isEmpty {
                let fields = self.pendingNeon.filter { self.queuedNeon.contains($0.key) }
                self.queuedNeon.removeAll()
                await self.put("themes/config", body: fields.mapValues { $0.base }, neonFields: fields)
                guard !Task.isCancelled else { return }
            }
            self.neonDrain = nil
        }
    }

    @discardableResult
    private func enqueueWrite(_ operation: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = lastWrite
        let connection = connectionRevision
        writeRevision += 1
        let revision = writeRevision
        let task = Task {
            await previous?.value
            guard connection == connectionRevision else { return }
            await operation()
            guard connection == connectionRevision else { return }
            if revision == writeRevision { lastWrite = nil }
        }
        lastWrite = task
        return task
    }

    private func put(
        _ path: String,
        body: [String: Any],
        reconcileActivation: Bool = false,
        neonFields: [String: AnyHashable] = [:],
        colorEdits: [String: String] = [:]
    ) async {
        guard let transport else { return }
        let connection = connectionRevision
        let id = body["id"] as? String
        do {
            let response = try await transport.send("PUT", path: path, body: body)
            guard connection == connectionRevision else { return }
            if response.status == 200 {
                let list = try JSONDecoder().decode(ThemeList.self, from: response.body)
                confirmWrite(list, id: id, neonFields: neonFields, colorEdits: colorEdits)
                return
            }
            errorMessage = APIErrorText.from(response)
        } catch {
            guard connection == connectionRevision else { return }
            errorMessage = error.localizedDescription
            if (!neonFields.isEmpty || id == "neon" && !colorEdits.isEmpty),
               let readback = try? await Self.get("themes", through: transport, timeout: 4),
               connection == connectionRevision, readback.status == 200,
               let list = try? JSONDecoder().decode(ThemeList.self, from: readback.body),
               confirmsNeon(list, fields: neonFields, colors: colorEdits) {
                confirmWrite(list, id: id, neonFields: neonFields, colorEdits: colorEdits)
                return
            }
        }
        if reconcileActivation {
            await reconcileAfterLostEcho(requested: id)
        }
    }

    private func confirmsNeon(_ list: ThemeList, fields: [String: AnyHashable], colors: [String: String]) -> Bool {
        let board: [String: AnyHashable?] = [
            "neonLayout": list.neonLayout.map(AnyHashable.init),
            "neonFont": list.neonFont.map(AnyHashable.init),
            "neonPreset": list.neonPreset.map(AnyHashable.init),
            "neonMarqueeSpin": list.neonMarqueeSpin.map(AnyHashable.init),
        ]
        guard fields.allSatisfy({ board[$0.key].flatMap { $0 } == $0.value }) else { return false }
        if colors.isEmpty { return true }
        guard let theme = list.themes?.first(where: { $0.id == "neon" }) else { return false }
        return colors.allSatisfy {
            colorHexFromPayload(theme, key: $0.key)?.caseInsensitiveCompare($0.value) == .orderedSame
        }
    }

    private func confirmWrite(
        _ list: ThemeList, id: String?, neonFields: [String: AnyHashable], colorEdits: [String: String]
    ) {
        for (key, value) in neonFields where pendingNeon[key] == value {
            pendingNeon.removeValue(forKey: key)
            queuedNeon.remove(key)
        }
        if let id, let edits = themeColorEdits[id] {
            let remaining = edits.filter { colorEdits[$0.key] != $0.value }
            themeColorEdits[id] = remaining.isEmpty ? nil : remaining
        }
        apply(list)
        if pendingNeon.isEmpty { errorMessage = nil }
    }

    private func reconcileAfterLostEcho(requested: String?) async {
        guard let transport else { return }
        let connection = connectionRevision
        do {
            let response = try await Self.get("themes", through: transport, timeout: 4)
            guard connection == connectionRevision, response.status == 200 else { return }
            let list = try JSONDecoder().decode(ThemeList.self, from: response.body)
            apply(list)
            if list.activeThemeId == requested, pendingNeon.isEmpty { errorMessage = nil }
        } catch { /* reconcile best-effort; the error message stands */ }
    }

    func colorHex(for theme: Theme, key: String) -> String? {
        if let edited = themeColorEdits[theme.id]?[key] { return edited }
        return serverColorBaselines[theme.id]?[key]
    }

    func setColor(_ hex: String, for themeID: String, key: String) {
        var colors = themeColorEdits[themeID] ?? [:]
        colors[key] = hex
        themeColorEdits[themeID] = colors
    }

    static let paletteKeys = ["face", "track", "text", "muted", "vacuum", "boost", "overboost", "zero"]
    static let zoneKeys = ["vacuum", "boost", "overboost"]

    private func apply(_ list: ThemeList) {
        assertMainThread()
        Self.cacheThemeList(list)
        configuration = list
        themes = list.themes ?? themes
        if let unit = list.pressureUnit {
            pressureUnit = PressureUnit.normalized(unit)
            appSession?.applyPressureUnit(pressureUnit)
        }
        if let absolute = list.pressureAbsolute {
            pressureAbsolute = absolute
            appSession?.applyPressureAbsolute(absolute)
        }
        activeThemeID = list.activeThemeId ?? activeThemeID
        if let value = list.arcGradient { arcGradient = value }
        if let value = list.hudGradient { hudGradient = value }
        if let value = list.hudTrueBlack { hudTrueBlack = value }
        if let value = list.dynoTrueBlack { dynoTrueBlack = value }
        if let value = list.bigDigitStaticBg { bigDigitStaticBg = value }
        if let value = list.bigDigitColorText { bigDigitColorText = value }
        if let value = list.bigDigitStaticColor { bigDigitStaticColor = value }
        if let value = list.bigDigitTextColor { bigDigitTextColor = value }
        if let value = list.vaultFace { vaultFace = value }
        if let value = list.vaultVignette { vaultVignette = value }
        if let value = list.vaultNeedleRed { vaultNeedleRed = value }
        if let value = list.vaultNeedleTail { vaultNeedleTail = value }
        if pendingNeon["neonLayout"] == nil, let value = list.neonLayout { neonLayout = value }
        if pendingNeon["neonFont"] == nil, let value = list.neonFont { neonFont = value }
        if pendingNeon["neonPreset"] == nil, let value = list.neonPreset { neonPreset = value }
        if pendingNeon["neonMarqueeSpin"] == nil, let value = list.neonMarqueeSpin { neonMarqueeSpin = value }
        guard let payloadThemes = list.themes else { return }
        serverColorBaselines = [:]
        for theme in payloadThemes {
            var colors: [String: String] = [:]
            for key in Self.paletteKeys {
                if let value = colorHexFromPayload(theme, key: key) { colors[key] = value }
            }
            serverColorBaselines[theme.id] = colors
        }
    }

    private func colorHexFromPayload(_ theme: Theme, key: String) -> String? {
        switch key {
        case "face": return theme.colors?.face
        case "track": return theme.colors?.track
        case "text": return theme.colors?.text
        case "muted": return theme.colors?.muted
        case "vacuum": return theme.colors?.vacuum
        case "boost": return theme.colors?.boost
        case "overboost": return theme.colors?.overboost
        case "zero": return theme.colors?.zero
        default: return nil
        }
    }
}
