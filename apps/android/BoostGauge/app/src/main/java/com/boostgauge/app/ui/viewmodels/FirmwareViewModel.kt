package com.boostgauge.app.ui.viewmodels

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.boostgauge.app.AppContainer
import com.boostgauge.app.data.FirmwareImage
import com.boostgauge.app.data.FirmwareRelease
import com.boostgauge.app.data.api.GaugeApi
import com.boostgauge.app.data.newerRelease
import com.boostgauge.app.data.transport.BleTransport
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

internal data class FirmwareState(
    val release: FirmwareRelease? = null,
    val downloaded: Boolean = false,
    val busy: Boolean = false,
    val installing: Boolean = false,
    val cancellable: Boolean = false,
    val progress: Float? = null,
    val message: String = "",
)

internal class FirmwareViewModel : ViewModel() {
    private val current = MutableStateFlow(FirmwareState())
    val state = current.asStateFlow()
    private var image: FirmwareImage? = null
    private var job: Job? = null

    private fun runUpdate(start: FirmwareState, action: suspend () -> String) {
        if (current.value.busy) return
        current.value = start.copy(busy = true)
        job = viewModelScope.launch {
            val message = try {
                action()
            } catch (e: CancellationException) {
                "Update cancelled"
            } catch (e: Exception) {
                e.message ?: "Update failed. Please try again."
            }
            current.value = FirmwareState(current.value.release, image != null, message = message)
        }
    }

    fun checkLatest(installed: String?) = runUpdate(current.value.copy(message = "Checking GitHub…")) {
        val latest = withContext(Dispatchers.IO) { FirmwareRelease.latest() }
        image = null
        current.value = FirmwareState(release = latest, busy = true)
        if (installed != null && newerRelease(latest.tag, installed)) fetchImage(latest) else ""
    }

    fun download() = runUpdate(current.value) { fetchImage(requireNotNull(current.value.release)) }

    private suspend fun fetchImage(release: FirmwareRelease): String {
        current.value = current.value.copy(message = "Downloading and verifying firmware…")
        image = withContext(Dispatchers.IO) { release.download() }
        return "Verified download"
    }

    fun cancel() {
        if (current.value.cancellable) job?.cancel()
    }

    fun install(container: AppContainer) = runUpdate(current.value.copy(installing = true, message = "Preparing Bluetooth…")) {
        val transport = container.transportController.transport.value as? BleTransport
            ?: error("Connect the gauge over Bluetooth first.")
        val release = requireNotNull(current.value.release)
        val api = GaugeApi { transport }
        check(newerRelease(release.tag, api.getState().firmwareVersion)) { "Gauge is already up to date." }
        transport.installFirmware(requireNotNull(image)) { count ->
            val fraction = count.toFloat() / release.size
            current.value = current.value.copy(
                cancellable = count < release.size,
                progress = fraction.takeIf { count >= 0 },
                message = when (count) {
                    -1 -> "Tap the gauge with two fingers within 15 seconds to approve."
                    release.size -> "Verifying on gauge…"
                    else -> "Sending ${release.tag} · ${(fraction * 100).toInt()}%"
                },
            )
        }
        image = null
        current.value = current.value.copy(message = "Waiting for the gauge to restart…")
        val verified = withTimeoutOrNull(60_000) {
            transport.linkUp.first { !it }
            transport.linkUp.first { it }
            api.getState().firmwareVersion.removePrefix("v") == release.tag.removePrefix("v")
        }
        if (verified == true) "Installed ${release.tag}" else "Installation unconfirmed. Reconnect to check the firmware version."
    }
}
