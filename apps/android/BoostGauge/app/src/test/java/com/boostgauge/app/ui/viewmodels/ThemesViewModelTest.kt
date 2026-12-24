package com.boostgauge.app.ui.viewmodels

import com.boostgauge.app.data.ConnectionStatus
import com.boostgauge.app.data.api.ApiJson
import com.boostgauge.app.ui.components.encodePreviewThemes
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import com.boostgauge.app.data.api.ApiFixtures
import com.boostgauge.app.data.api.GaugeApi
import com.boostgauge.app.data.transport.FakeBleTransport
import com.boostgauge.app.data.transport.GaugeTransport
import com.boostgauge.app.data.transport.Resp
import com.boostgauge.app.data.transport.TransportException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class ThemesViewModelTest {

    private val dispatcher = StandardTestDispatcher()

    @Before
    fun setUp() {
        Dispatchers.setMain(dispatcher)
    }

    @After
    fun tearDown() {
        Dispatchers.resetMain()
    }

    @Test
    fun activateSucceedsWhileReconnectingWithoutBlocking() = runTest(dispatcher) {
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/active" -> {
                    assertEquals("PUT", method)
                    assertTrue(body!!.contains("\"id\":\"neon\""))
                    Resp(200, ApiFixtures.THEMES.replace("\"activeThemeId\": \"dyno-cell\"", "\"activeThemeId\": \"neon\""))
                }
                else -> Resp(404, "{}")
            }
        }
        // The reconnect loop is actively retrying: the theme apply must still
        // complete promptly (bounded, never queued behind the reconnect path).
        val viewModel = ThemesViewModel(
            GaugeApi { transport },
            MutableStateFlow(ConnectionStatus.Reconnecting),
        )
        viewModel.state.first { !it.loading }

        viewModel.activate("neon")
        // Completes without blocking: spinner clears and the theme applies.
        viewModel.state.first { it.activatingId == null && it.activeThemeId == "neon" }
        assertEquals("neon", viewModel.state.value.activeThemeId)
        assertNull(viewModel.state.value.error)
        assertTrue(transport.requests.any { it.path == "themes/active" && it.method == "PUT" })
    }

    @Test
    fun activateDoesNotSpinForeverOnHangingLink() = runTest(dispatcher) {
        // A half-dead BLE link would otherwise hold the request for the
        // transport's full retry ladder (~20s × 5): the ViewModel must bound it.
        // Load paths answer fast; the activation PUT hangs indefinitely.
        val hanging = object : GaugeTransport {
            override suspend fun get(path: String): Resp = when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                else -> Resp(404, "{}")
            }

            override suspend fun send(method: String, path: String, bodyJson: String?): Resp =
                if (path == "themes/active") {
                    delay(100_000L)
                    Resp(404, "{}")
                } else {
                    get(path)
                }
        }
        val viewModel = ThemesViewModel(
            GaugeApi { hanging },
            MutableStateFlow(ConnectionStatus.Reconnecting),
        )
        viewModel.state.first { !it.loading }

        viewModel.activate("neon")
        runCurrent()
        assertTrue("spinner must be visible while the request is in flight", viewModel.state.value.activatingId == "neon")

        // The 10s bound fires and clears the spinner with an error — never 30s+.
        advanceTimeBy(ThemesViewModel.THEME_OP_TIMEOUT_MS + 1_000L)
        runCurrent()

        assertNull(viewModel.state.value.activatingId)
        assertTrue(viewModel.state.value.error != null)
    }

    @Test
    fun staleActivationResponseCannotOverwriteNewerSelection() = runTest(dispatcher) {
        // Tap big-digit then neon; the newer neon request answers first and its
        // selection is applied. The stale big-digit response lands late, after
        // activatingId has cleared — it must be dropped, never accepted through
        // the `activatingId == null` branch.
        val stale = ApiFixtures.THEMES.replace("\"activeThemeId\": \"dyno-cell\"", "\"activeThemeId\": \"big-digit\"")
        val newest = ApiFixtures.THEMES.replace("\"activeThemeId\": \"dyno-cell\"", "\"activeThemeId\": \"neon\"")
        val outOfOrder = object : GaugeTransport {
            override suspend fun get(path: String): Resp = when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                else -> Resp(404, "{}")
            }

            override suspend fun send(method: String, path: String, bodyJson: String?): Resp = when {
                path == "themes/active" && bodyJson?.contains("\"id\":\"big-digit\"") == true -> {
                    delay(1_000L)
                    Resp(200, stale)
                }
                path == "themes/active" && bodyJson?.contains("\"id\":\"neon\"") == true -> {
                    delay(100L)
                    Resp(200, newest)
                }
                else -> get(path)
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { outOfOrder })
        viewModel.activate("big-digit")
        viewModel.activate("neon")
        testScheduler.advanceUntilIdle()

        assertEquals("neon", viewModel.state.value.activeThemeId)
        assertNull(viewModel.state.value.activatingId)
    }

    @Test
    fun staleLoadCannotClobberNewerSelection() = runTest(dispatcher) {
        // Real-device probe: the initial load's GET /themes is held in flight
        // (a slow BLE read queued ahead of the user's tap). The tap activates
        // neon and its echo applies; when the stale GET finally lands it still
        // carries the PRE-switch activeThemeId (dyno-cell). load()'s apply must
        // not overwrite the newer selection.
        val gate = CompletableDeferred<Unit>()
        val newest = ApiFixtures.THEMES.replace("\"activeThemeId\": \"dyno-cell\"", "\"activeThemeId\": \"neon\"")
        val gated = object : GaugeTransport {
            override suspend fun get(path: String): Resp = when (path) {
                "themes" -> {
                    gate.await()
                    Resp(200, ApiFixtures.THEMES)
                }
                "config" -> Resp(200, ApiFixtures.CONFIG)
                "state" -> Resp(200, ApiFixtures.STATE)
                else -> Resp(404, "{}")
            }

            override suspend fun send(method: String, path: String, bodyJson: String?): Resp = when (path) {
                "themes/active" -> Resp(200, newest)
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { gated })
        runCurrent()
        // load() is suspended on the gate; nothing has applied yet.
        viewModel.activate("neon")
        runCurrent()
        assertEquals("neon", viewModel.state.value.activeThemeId)

        // The stale GET (captured before the PUT) returns dyno-cell. The
        // seq-guarded load apply must drop it, keeping the newer selection.
        gate.complete(Unit)
        runCurrent()

        assertEquals("neon", viewModel.state.value.activeThemeId)
    }

    @Test
    fun lostActivationEchoReconcilesBoardState() = runTest(dispatcher) {
        // Real-device probe: the PUT always reaches the board, but the echoed
        // ThemeList response is lost (BLE response-notification path down). The
        // board applies neon; the app must reconcile with a fresh GET and adopt
        // the board's real state instead of freezing on the old theme.
        var putReachedBoard = false
        val neonActive = ApiFixtures.THEMES.replace("\"activeThemeId\": \"dyno-cell\"", "\"activeThemeId\": \"neon\"")
        val transport = object : GaugeTransport {
            override suspend fun get(path: String): Resp = when (path) {
                "themes" -> Resp(200, if (putReachedBoard) neonActive else ApiFixtures.THEMES)
                else -> Resp(404, "{}")
            }

            override suspend fun send(method: String, path: String, bodyJson: String?): Resp {
                if (path == "themes/active") {
                    putReachedBoard = true
                    throw TransportException("response lost")
                }
                return get(path)
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.activate("neon")
        testScheduler.advanceUntilIdle()

        assertEquals("neon", viewModel.state.value.activeThemeId)
        assertNull(viewModel.state.value.error)
        assertNull(viewModel.state.value.activatingId)
    }

    @Test
    fun failedActivationKeepsErrorWhenBoardDidNotSwitch() = runTest(dispatcher) {
        // The PUT never reached the board (link dropped). The reconcile GET
        // confirms the board is still on the old theme: the failure stands and
        // the row reflects the board's real state.
        val transport = object : GaugeTransport {
            override suspend fun get(path: String): Resp = when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                else -> Resp(404, "{}")
            }

            override suspend fun send(method: String, path: String, bodyJson: String?): Resp =
                throw TransportException("not connected")
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.activate("neon")
        testScheduler.advanceUntilIdle()

        assertEquals("dyno-cell", viewModel.state.value.activeThemeId)
        assertNull(viewModel.state.value.activatingId)
        assertTrue(viewModel.state.value.error != null)
    }

    @Test
    fun loadsThemeListFromFirmwareShape() = runTest(dispatcher) {
        val transport = FakeBleTransport { _, path, _ ->
            assertEquals("themes", path)
            Resp(200, ApiFixtures.THEMES)
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })

        viewModel.state.first { !it.loading }

        val state = viewModel.state.value
        assertEquals(5, state.themes.size)
        assertEquals("Dyno Cell", state.themes.first().name)
        assertEquals("Neon", state.themes.last().name)
        assertEquals("dyno-cell", state.activeThemeId)
    }

    @Test
    fun activatePutsActiveThemeAndRefreshesState() = runTest(dispatcher) {
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/active" -> {
                    assertEquals("PUT", method)
                    assertTrue(body!!.contains("\"id\":\"neon\""))
                    Resp(200, ApiFixtures.THEMES.replace("\"activeThemeId\": \"dyno-cell\"", "\"activeThemeId\": \"neon\""))
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.activate("neon")

        viewModel.state.first { it.activatingId == null && !it.loading && it.activeThemeId == "neon" }
        assertEquals("neon", viewModel.state.value.activeThemeId)
        assertTrue(transport.requests.any { it.path == "themes/active" && it.method == "PUT" })
    }

    @Test
    fun loadFailureSurfacesError() = runTest(dispatcher) {
        val transport = FakeBleTransport { _, _, _ ->
            Resp(500, """{"error":"themes_truncated"}""")
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })

        viewModel.state.first { !it.loading }

        assertTrue(viewModel.state.value.error != null)
        assertTrue(viewModel.state.value.themes.isEmpty())
    }

    @Test
    fun updateThemeOptionsPutsConfigAndRefreshesState() = runTest(dispatcher) {
        var updatedConfigJson = ""
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    assertEquals("PUT", method)
                    updatedConfigJson = body ?: ""
                    Resp(200, ApiFixtures.THEMES)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.updateVaultNeedleTail(true)
        viewModel.updateVaultFace("green")
        viewModel.saveOptions("vault-tec")

        testScheduler.advanceUntilIdle()

        assertTrue(updatedConfigJson.contains("\"id\":\"vault-tec\""))
        assertTrue(updatedConfigJson.contains("\"vaultNeedleTail\":true"))
        assertTrue(updatedConfigJson.contains("\"vaultFace\":\"green\""))
    }

    @Test
    fun resetColorsCallsThemesConfigWithReset() = runTest(dispatcher) {
        var resetBody = ""
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    assertEquals("PUT", method)
                    resetBody = body ?: ""
                    Resp(200, ApiFixtures.THEMES)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.resetColors("dyno-cell")

        testScheduler.advanceUntilIdle()

        assertTrue(resetBody.contains("\"id\":\"dyno-cell\""))
        assertTrue(resetBody.contains("\"reset\":true"))
    }

    // ---------------------------------------------------------------------------
    // Field report 2026-09-09: stale colors must never ride along with a neon
    // preset change, and neon controls apply immediately (web parity).
    // ---------------------------------------------------------------------------

    @Test
    fun uneditedSaveOptionsSendsNoColorsKey() = runTest(dispatcher) {
        var putBody = ""
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    assertEquals("PUT", method)
                    putBody = body ?: ""
                    Resp(200, ApiFixtures.THEMES)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        // No color edits at all — the request must carry no colors object.
        viewModel.saveOptions("neon")

        testScheduler.advanceUntilIdle()

        assertTrue(putBody.contains("\"id\":\"neon\""))
        assertTrue(
            "unedited save must not send colors",
            !putBody.contains("\"colors\""),
        )
    }

    @Test
    fun editedColorSendsOnlyEditedKeys() = runTest(dispatcher) {
        var putBody = ""
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    assertEquals("PUT", method)
                    putBody = body ?: ""
                    Resp(200, ApiFixtures.THEMES)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.setColor("neon", "boost", "#00FF66")
        viewModel.saveOptions("neon")

        testScheduler.advanceUntilIdle()

        val colorsIdx = putBody.indexOf("\"colors\":")
        assertTrue("colors object must be present after an edit", colorsIdx >= 0)
        val edited = putBody.substring(colorsIdx)
        assertTrue(edited.contains("\"boost\":\"#00FF66\""))
        // Only the edited key: the server palette must not ride along.
        assertFalse(
            "unedited keys must not be sent: $putBody",
            edited.contains("\"vacuum\"") || edited.contains("\"overboost\"") ||
                edited.contains("\"face\"") || edited.contains("\"track\"") ||
                edited.contains("\"text\"") || edited.contains("\"muted\"") ||
                edited.contains("\"zero\""),
        )
    }

    @Test
    fun setNeonPresetSendsPresetOnlyBody() = runTest(dispatcher) {
        var putBody = ""
        // The firmware echoes the full themes payload with the applied value,
        // like the real handler does for every accepted field.
        val applied = ApiFixtures.THEMES.replace("\"neonPreset\": 0", "\"neonPreset\": 2")
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    assertEquals("PUT", method)
                    putBody = body ?: ""
                    Resp(200, applied)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.setNeonPreset(2)

        testScheduler.advanceUntilIdle()

        // Exactly one PUT, body {"neonPreset":2} — no colors, no id.
        assertEquals(1, transport.requests.count { it.path == "themes/config" && it.method == "PUT" })
        assertEquals("""{"neonPreset":2}""", putBody)
        // The echoed payload folds back into state without dropping the value.
        assertEquals(2, viewModel.state.value.neonPreset)
    }

    @Test
    fun stalledNeonLayoutPutsCoalesceAndKeepLatestEditorValue() = runTest(dispatcher) {
        val firstPutGate = CompletableDeferred<Unit>()
        val putBodies = mutableListOf<String>()
        val firstEcho = ApiFixtures.THEMES.replace("\"neonLayout\": 0", "\"neonLayout\": 1")
        val newestEcho = ApiFixtures.THEMES
        val transport = object : GaugeTransport {
            override suspend fun get(path: String): Resp = when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                else -> Resp(404, "{}")
            }

            override suspend fun send(method: String, path: String, bodyJson: String?): Resp {
                if (path != "themes/config") return Resp(404, "{}")
                putBodies += bodyJson.orEmpty()
                if (putBodies.size == 1) {
                    firstPutGate.await()
                    return Resp(200, firstEcho)
                }
                return Resp(200, newestEcho)
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.setNeonLayout(1)
        runCurrent()
        assertEquals(1, putBodies.size)
        viewModel.setNeonLayout(2)
        viewModel.setNeonLayout(0)
        runCurrent()

        assertEquals(0, viewModel.state.value.previewPayload()?.neonLayout)
        assertFalse("a pending BLE write must not block the editor", viewModel.state.value.loading)
        assertEquals(1, putBodies.size)

        firstPutGate.complete(Unit)
        testScheduler.advanceUntilIdle()

        assertEquals("only the newest pending layout is sent", 2, putBodies.size)
        assertTrue(putBodies[0].contains("\"neonLayout\":1"))
        assertTrue(putBodies[1].contains("\"neonLayout\":0"))
        assertEquals(0, viewModel.state.value.neonLayout)
        assertFalse(viewModel.state.value.loading)
    }

    @Test
    fun applyingNeonColorDoesNotSendUnchangedPreset() = runTest(dispatcher) {
        var putBody = ""
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    assertEquals("PUT", method)
                    putBody = body.orEmpty()
                    Resp(200, ApiFixtures.THEMES)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.setColor("neon", "boost", "#00FF66")
        viewModel.saveOptions("neon")
        testScheduler.advanceUntilIdle()

        assertTrue(putBody.contains("\"colors\""))
        assertTrue(putBody.contains("\"boost\":\"#00FF66\""))
        assertFalse("unchanged preset can reset the customized colors", putBody.contains("\"neonPreset\""))
    }

    @Test
    fun lostLayoutEchoReconcilesDesiredValueWithoutRetryingPut() = runTest(dispatcher) {
        var putCount = 0
        var boardLayout = 0
        fun payload(layout: Int) = ApiFixtures.THEMES.replace("\"neonLayout\": 0", "\"neonLayout\": $layout")
        val transport = object : GaugeTransport {
            override suspend fun get(path: String): Resp = when (path) {
                "themes" -> Resp(200, payload(boardLayout))
                else -> Resp(404, "{}")
            }

            override suspend fun send(method: String, path: String, bodyJson: String?): Resp {
                if (path == "themes/config") {
                    putCount++
                    boardLayout = 2
                    throw TransportException("response lost")
                }
                return Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.setNeonLayout(2)
        testScheduler.advanceUntilIdle()

        assertEquals(1, putCount)
        assertEquals(2, viewModel.state.value.neonLayout)
        assertNull(viewModel.state.value.error)
        assertFalse(viewModel.state.value.loading)
    }

    @Test
    fun activeThemeResyncRefreshesNeonLayoutEditorValue() = runTest(dispatcher) {
        var boardLayout = 0
        fun payload(layout: Int) = ApiFixtures.THEMES.replace("\"neonLayout\": 0", "\"neonLayout\": $layout")
        val transport = object : GaugeTransport {
            override suspend fun get(path: String): Resp = when (path) {
                "themes" -> Resp(200, payload(boardLayout))
                else -> Resp(404, "{}")
            }

            override suspend fun send(method: String, path: String, bodyJson: String?): Resp = Resp(404, "{}")
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }
        assertEquals(0, viewModel.state.value.neonLayout)

        boardLayout = 2
        viewModel.resyncActiveTheme()
        runCurrent()

        assertEquals(2, viewModel.state.value.neonLayout)
    }

    @Test
    fun previewIncludesTubeAndDisabledOptionsDuringEdits() = runTest(dispatcher) {
        val old = ApiFixtures.THEMES.replace("\"neonLayout\": 0", "\"neonLayout\": 2")
        val viewModel = ThemesViewModel(GaugeApi { FakeBleTransport { _, _, _ -> Resp(200, old) } })
        viewModel.state.first { !it.loading }
        viewModel.setNeonLayout(0)
        viewModel.setNeonMarqueeSpin(false)
        viewModel.updateBigDigitStaticBg(false)
        viewModel.setColor("neon", "boost", "#112233")
        val state = viewModel.state.value
        assertEquals(2, state.payload?.neonLayout)
        val snapshot = encodePreviewThemes(requireNotNull(state.previewPayload()))
        val json = ApiJson.json.parseToJsonElement(snapshot).jsonObject
        assertEquals("0", json.getValue("neonLayout").jsonPrimitive.content)
        assertEquals("false", json.getValue("neonMarqueeSpin").jsonPrimitive.content)
        assertEquals("false", json.getValue("bigDigitStaticBg").jsonPrimitive.content)
        assertEquals("#112233", state.previewTheme(state.themes.first { it.id == "neon" }).colors.boost)
        testScheduler.advanceUntilIdle()
    }

    @Test
    fun unconfirmedLayoutRemainsEditableAndApplyRetriesOnlyThatField() = runTest(dispatcher) {
        var offline = false
        val bodies = mutableListOf<String>()
        val transport = object : GaugeTransport {
            override suspend fun get(path: String): Resp {
                if (offline) delay(100_000L)
                return if (path == "themes") Resp(200, ApiFixtures.THEMES) else Resp(404, "{}")
            }
            override suspend fun send(method: String, path: String, bodyJson: String?): Resp {
                bodies += requireNotNull(bodyJson)
                if (offline) delay(100_000L)
                return Resp(200, ApiFixtures.THEMES.replace("\"neonLayout\": 0", "\"neonLayout\": 2"))
            }
        }
        val vm = ThemesViewModel(GaugeApi { transport })
        vm.state.first { !it.loading }
        offline = true
        vm.setNeonLayout(2)
        runCurrent()
        assertTrue(vm.state.value.syncingNeon)
        assertFalse(vm.state.value.loading)
        advanceTimeBy(ThemesViewModel.THEME_OP_TIMEOUT_MS + 1)
        assertFalse(vm.state.value.syncingNeon)
        assertTrue(vm.state.value.error.orEmpty().contains("Apply"))
        assertEquals(2, vm.state.value.previewPayload()?.neonLayout)
        offline = false
        vm.saveOptions("neon")
        testScheduler.advanceUntilIdle()
        assertNull(vm.state.value.error)
        assertEquals(2, bodies.size)
        assertTrue(bodies.last().contains("\"neonLayout\":2"))
        assertFalse(bodies.last().contains("neonPreset"))
    }

    @Test
    fun setNeonOutOfRangeValueIsNeverSent() = runTest(dispatcher) {
        var putCount = 0
        val transport = FakeBleTransport { method, path, _ ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    if (method == "PUT") putCount++
                    Resp(200, ApiFixtures.THEMES)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.setNeonPreset(7)
        viewModel.setNeonLayout(9)
        viewModel.setNeonFont(-1)

        testScheduler.advanceUntilIdle()

        assertEquals(0, putCount)
    }

    @Test
    fun editedColorsSurviveActivateAndApplyOnSave() = runTest(dispatcher) {
        // Edit boost, activate another theme (echo refreshes server colors),
        // then apply: the edit must still go out under its own key only.
        var putBody = ""
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/active" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    assertEquals("PUT", method)
                    putBody = body ?: ""
                    Resp(200, ApiFixtures.THEMES)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        val neon = viewModel.state.value.themes.first { it.id == "neon" }
        viewModel.setColor("neon", "boost", "#3388FF")
        viewModel.activate("vault-tec")
        testScheduler.advanceUntilIdle()

        // The live swatch reads the edit (and still does after the activation
        // echo refreshed the server colors).
        assertEquals("#3388FF", viewModel.colorHex(neon, "boost"))

        viewModel.saveOptions("neon")
        testScheduler.advanceUntilIdle()

        val colorsIdx = putBody.indexOf("\"colors\":")
        assertTrue(colorsIdx >= 0)
        val edited = putBody.substring(colorsIdx)
        assertTrue(edited.contains("\"boost\":\"#3388FF\""))
        assertFalse(edited.contains("\"vacuum\"") || edited.contains("\"overboost\""))
    }

    // ---------------------------------------------------------------------------
    // Field report 2026-09-14: "Reset to default colors" must appear as soon as
    // unsaved color edits exist, not only after Apply commits them. The server
    // `customized` flag alone cannot drive the button (firmware compares
    // COMMITTED colors to the preset baseline), so the VM exposes one derived
    // decision over edits + the server flag.
    // ---------------------------------------------------------------------------

    private fun themesOnlyTransport() = FakeBleTransport { _, path, _ ->
        when (path) {
            "themes" -> Resp(200, ApiFixtures.THEMES)
            else -> Resp(404, "{}")
        }
    }

    @Test
    fun showsResetColorsTrueWithUnsavedEditsBeforeApply() = runTest(dispatcher) {
        val viewModel = ThemesViewModel(GaugeApi { themesOnlyTransport() })
        viewModel.state.first { !it.loading }

        // Neon is NOT server-customized in the fixture: before the fix the
        // reset button only appeared after Apply committed the edits.
        assertFalse(viewModel.showsResetColors("neon"))

        viewModel.setColor("neon", "boost", "#00FF66")

        assertTrue(viewModel.showsResetColors("neon"))
    }

    @Test
    fun showsResetColorsTrueWhenServerCustomizedWithoutEdits() = runTest(dispatcher) {
        val viewModel = ThemesViewModel(GaugeApi { themesOnlyTransport() })
        viewModel.state.first { !it.loading }

        // night-city carries "customized": true in the fixture; no edits made.
        assertTrue(viewModel.showsResetColors("night-city"))
        // And the no-edit, non-customized theme stays hidden — one decision,
        // driven by either input alone.
        assertFalse(viewModel.showsResetColors("neon"))
    }

    @Test
    fun showsResetColorsFalseWithoutEditsOrCustomization() = runTest(dispatcher) {
        val viewModel = ThemesViewModel(GaugeApi { themesOnlyTransport() })
        viewModel.state.first { !it.loading }

        // Fresh load, untouched palette: every theme the board does not report
        // customized stays without the reset affordance.
        val uncustomized = viewModel.state.value.themes.filter { !it.customized }
        assertTrue("fixture must cover uncustomized themes", uncustomized.isNotEmpty())
        for (theme in uncustomized) {
            assertFalse("theme ${theme.id} must not offer reset yet", viewModel.showsResetColors(theme.id))
        }
    }

    @Test
    fun resetColorsClearsUnsavedEditsAndHidesReset() = runTest(dispatcher) {
        var resetBody = ""
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    assertEquals("PUT", method)
                    resetBody = body ?: ""
                    Resp(200, ApiFixtures.THEMES)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.setColor("neon", "boost", "#00FF66")
        assertTrue(viewModel.showsResetColors("neon"))

        viewModel.resetColors("neon")
        testScheduler.advanceUntilIdle()

        assertTrue(resetBody.contains("\"id\":\"neon\""))
        assertTrue(resetBody.contains("\"reset\":true"))
        // The reset echo is authoritative: edits cleared and the baseline
        // reseeded from the echo, so the button hides again and the picker
        // re-seeds from the server (default) color.
        assertFalse(viewModel.showsResetColors("neon"))
        val neon = viewModel.state.value.themes.first { it.id == "neon" }
        assertEquals("#ff2bd6", viewModel.colorHex(neon, "boost"))
    }

    @Test
    fun applyClearsUnsavedEditsAndHidesResetWhenEchoNotCustomized() = runTest(dispatcher) {
        // The firmware recomputes `customized` on every echo: applying edits
        // that match the preset baseline echoes customized:false. The saved
        // edits become server state, the local edit set is cleared, and the
        // reset button must hide again (OR of both inputs is false).
        var putBody = ""
        val transport = FakeBleTransport { method, path, body ->
            when (path) {
                "themes" -> Resp(200, ApiFixtures.THEMES)
                "themes/config" -> {
                    assertEquals("PUT", method)
                    putBody = body ?: ""
                    Resp(200, ApiFixtures.THEMES)
                }
                else -> Resp(404, "{}")
            }
        }
        val viewModel = ThemesViewModel(GaugeApi { transport })
        viewModel.state.first { !it.loading }

        viewModel.setColor("neon", "boost", "#00FF66")
        assertTrue(viewModel.showsResetColors("neon"))

        viewModel.saveOptions("neon")
        testScheduler.advanceUntilIdle()

        assertTrue(putBody.contains("\"boost\":\"#00FF66\""))
        assertFalse(viewModel.showsResetColors("neon"))
    }
}
