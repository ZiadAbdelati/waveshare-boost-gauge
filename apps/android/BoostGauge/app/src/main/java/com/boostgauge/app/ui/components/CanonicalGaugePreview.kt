package com.boostgauge.app.ui.components

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView
import com.boostgauge.app.data.api.ApiJson
import com.boostgauge.app.data.api.Config
import com.boostgauge.app.data.api.Status
import com.boostgauge.app.data.api.ThemeInfo
import com.boostgauge.app.data.api.ThemesPayload
import java.io.ByteArrayInputStream
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

/**
 * Runs the repository's canonical web/app.js canvas renderer unchanged. The
 * Android layer only supplies the live API payloads and crops the web cockpit
 * down to its 466 x 466 gauge face.
 */
@Composable
fun CanonicalGaugePreview(
    status: Status,
    config: Config,
    themes: ThemesPayload?,
    theme: ThemeInfo? = null,
    forceTpmsPage: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val json = ApiJson.json
    val selected = theme ?: themes?.themes?.firstOrNull { it.id == status.activeThemeId }
    val script = """
        (() => {
          if (typeof drawGauge !== 'function' || !window.__androidPreviewReady) return;
          const sample = ${json.encodeToString(status)};
          const config = ${json.encodeToString(config)};
          const themesPayload = ${themes?.let(::encodePreviewThemes) ?: "null"};
          const selectedTheme = ${selected?.let { json.encodeToString(it) } ?: "null"};
          state.config = config;
          if (themesPayload) applyThemePayload(themesPayload);
          if (selectedTheme) {
            // The canonical renderer looks up style in the theme list.
            state.themes = [selectedTheme, ...state.themes.filter(t => t.id !== selectedTheme.id)];
            setTheme(selectedTheme);
          }
          state.activePage = ${if (forceTpmsPage) 1 else 0};
          state.tpms = sample.tpms || { status: 2, wheels: [] };
          /* Absolute-mode reference: the live ambient from the injected /state
             sample, sourced exactly as the canonical renderState() does. A
             missing/non-positive value stays null so pressureRefPsi() applies
             the standard-atmosphere fallback — a zero-ambient sample must not
             change what is drawn. Relative mode never reads it. */
          const ambientKpa = Number(sample?.sensors?.ambientKpa);
          state.ambientKpa = Number.isFinite(ambientKpa) && ambientKpa > 0 ? ambientKpa : null;
          state.gaugeTarget = sample;
          state.gaugePsi = Number(sample.psi || 0);
          drawGauge(sample);
        })();
    """.trimIndent()

    AndroidView(
        modifier = modifier,
        factory = { CanonicalGaugeWebView(it) },
        update = { it.updatePreview(script) },
        onRelease = { it.destroy() },
    )
}

// Omitted fields in a canonical /themes patch retain their previous value.
// A preview snapshot must include defaults such as the Tube layout (0) and false toggles.
private val previewThemeJson = Json(ApiJson.json) { encodeDefaults = true }
internal fun encodePreviewThemes(payload: ThemesPayload): String = previewThemeJson.encodeToString(payload)

@SuppressLint("SetJavaScriptEnabled")
private class CanonicalGaugeWebView(context: Context) : WebView(context) {
    private var pageReady = false
    private var latestScript = ""

    init {
        setBackgroundColor(Color.BLACK)
        settings.javaScriptEnabled = true
        settings.allowFileAccess = true
        settings.allowContentAccess = false
        settings.blockNetworkLoads = true
        settings.useWideViewPort = true
        isVerticalScrollBarEnabled = false
        isHorizontalScrollBarEnabled = false
        webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(
                view: WebView,
                request: WebResourceRequest,
            ): WebResourceResponse? {
                val name = request.url.pathSegments.lastOrNull() ?: return null
                if (name !in CANONICAL_ASSETS) return null
                val mime = when {
                    name.endsWith(".css") -> "text/css"
                    name.endsWith(".js") -> "application/javascript"
                    name.endsWith(".png") -> "image/png"
                    name.endsWith(".ttf") -> "font/ttf"
                    else -> "text/html"
                }
                val stream = if (name == "app.js") {
                    val offline = context.assets.open(name).bufferedReader().use { it.readText() }
                        .replace(
                            "refreshAll(ERR_LIVE).finally(connectEvents);",
                            "/* Native offline mirror: no API or WebSocket bootstrap. */",
                        )
                        .replace(
                            "const TPMS_POWERTRAIN_SRC = \"/tpms_powertrain.png\";",
                            "const TPMS_POWERTRAIN_SRC = \"tpms_powertrain.png\";",
                        )
                    ByteArrayInputStream(offline.toByteArray())
                } else {
                    context.assets.open(name)
                }
                return WebResourceResponse(mime, null, stream)
            }

            override fun onPageFinished(view: WebView, url: String) {
                pageReady = true
                view.evaluateJavascript("$PREPARE_CANONICAL_CANVAS\n$latestScript", null)
            }
        }
        loadUrl("file:///android_asset/index.html")
    }

    fun updatePreview(script: String) {
        if (script == latestScript) return
        latestScript = script
        if (pageReady) evaluateJavascript(script, null)
    }
}

private val CANONICAL_ASSETS = setOf(
    "index.html", "app.js", "styles.css", "tpms_powertrain.png", "doto.ttf",
)

private const val PREPARE_CANONICAL_CANVAS = """
(() => {
  if (window.__androidPreviewReady) return;
  const device = document.getElementById('gaugeDevice');
  const canvas = document.getElementById('gaugeCanvas');
  if (!device || !canvas) return;
  document.body.textContent = "";
  document.body.appendChild(device);
  /* Use the WebView's actual CSS viewport, which stays current through layout
     changes and fractional native densities. The canonical renderer owns DPR. */
  document.documentElement.style.cssText = 'margin:0;background:#000;overflow:hidden';
  document.body.style.cssText = 'position:fixed;top:0;left:0;width:100%;height:100%;margin:0;background:#000;overflow:hidden';
  device.style.cssText = 'position:absolute;top:0;left:0;width:100%;height:100%;max-width:none;aspect-ratio:auto;border:0;border-radius:0;box-shadow:none';
  canvas.style.cssText = 'display:block;position:absolute;top:0;left:0;width:100%;height:100%';
  new ResizeObserver(() => {
    if (state.themeReady) drawGauge(state.gaugeTarget);
  }).observe(canvas);
  /* Native code owns transport. Stop the canonical diagnostic timers at load
     and when the page tries to restart them as it returns to the foreground. */
  const stopNativeOwnedPolling = () => {
    if (typeof stopPolling === 'function') stopPolling();
    if (state.reconnectTimer) { clearTimeout(state.reconnectTimer); state.reconnectTimer = null; }
    if (state.heartbeatTimer) { clearInterval(state.heartbeatTimer); state.heartbeatTimer = null; }
    if (typeof calUi !== 'undefined' && calUi.pollTimer) { clearInterval(calUi.pollTimer); calUi.pollTimer = null; }
    if (typeof ambientUi !== 'undefined' && ambientUi.pollTimer) { clearInterval(ambientUi.pollTimer); ambientUi.pollTimer = null; }
  };
  stopNativeOwnedPolling();
  document.addEventListener('visibilitychange', stopNativeOwnedPolling);
  window.__androidPreviewReady = true;
})();
"""
