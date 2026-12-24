package com.boostgauge.app.ui.viewmodels

import android.content.ContentResolver
import android.net.Uri
import android.os.SystemClock
import android.provider.OpenableColumns
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.boostgauge.app.AppContainer
import com.boostgauge.app.data.FirmwareImage
import com.boostgauge.app.data.FirmwareRelease
import com.boostgauge.app.data.hexDigest
import com.boostgauge.app.data.transport.runningFirmwareDigest
import com.boostgauge.app.data.LocalFirmware
import com.boostgauge.app.data.readLocalFirmware
import com.boostgauge.app.data.sameFirmwareVersion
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
    val local: LocalFirmware? = null,
    val readingFile: Boolean = false,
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
    private var operation = 0L

    private fun runUpdate(start: FirmwareState, action: suspend () -> String) {
        if (current.value.busy) return
        current.value = start.copy(busy = true)
        val ticket = ++operation
        job = viewModelScope.launch {
            val message = try {
                action()
            } catch (e: CancellationException) {
                "Update cancelled"
            } catch (e: Exception) {
                e.message ?: "Update failed. Please try again."
            }
            if (ticket == operation) {
                current.value = FirmwareState(
                    release = current.value.release,
                    local = current.value.local,
                    downloaded = image != null,
                    message = message,
                )
            }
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

    fun selectFile(resolver: ContentResolver, uri: Uri) {
        if (current.value.installing) return
        operation++
        job?.cancel()
        runUpdate(current.value.copy(
            local = null, busy = false, readingFile = true, message = "Reading firmware file…",
        )) {
            val selection = withContext(Dispatchers.IO) {
                val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst()) it.getString(0) else null }
                    ?: error("Cannot determine the firmware filename")
                val input = resolver.openInputStream(uri) ?: error("Cannot open the firmware file")
                readLocalFirmware(name, input)
            }
            current.value = current.value.copy(local = selection)
            ""
        }
    }

    fun clearFile() {
        if (!current.value.busy) current.value = current.value.copy(local = null, message = "")
    }

    fun cancel() {
        if (current.value.cancellable) job?.cancel()
    }

    fun install(container: AppContainer, local: LocalFirmware? = null, approvedVersion: String? = null) =
        runUpdate(current.value.copy(installing = true, message = "Preparing Bluetooth…")) {
            check(current.value.local === local) { "Firmware selection changed. Review it and try again." }
            val transport = container.transportController.transport.value as? BleTransport
                ?: error("Connect the gauge over Bluetooth first.")
            val tag = local?.tag ?: requireNotNull(current.value.release).tag
            val selectedImage = local?.image ?: requireNotNull(image)
            val size = selectedImage.bytes.size
            val api = GaugeApi { transport }
            val generation = transport.linkGeneration.value
            val before = api.getState()
            val sameVersion = sameFirmwareVersion(tag, before.firmwareVersion)
            if (local == null) {
                check(newerRelease(tag, before.firmwareVersion)) { "Gauge is already up to date." }
            } else {
                check(before.firmwareVersion == approvedVersion) {
                    "Gauge version changed. Review the firmware and confirm again."
                }
            }
            val targetDigest = selectedImage.digest.hexDigest()
            val baseDigest = optionalDeviceInfo { transport.readDeltaBaseDigest() }
            val base = if (baseDigest != null && baseDigest != targetDigest) {
                withContext(Dispatchers.IO) {
                    container.firmwareBaseCache.resolve(before.firmwareVersion, baseDigest)
                }
            } else null
            check(container.transportController.transport.value === transport &&
                transport.linkGeneration.value == generation) {
                "Gauge connection changed. Review the firmware and try again."
            }
            var finalWriteAt = 0L
            val acknowledged = transport.installFirmware(selectedImage, base, generation) { count ->
                val fraction = count.toFloat() / size
                if (count == size) finalWriteAt = SystemClock.elapsedRealtime()
                current.value = current.value.copy(
                    cancellable = count < size,
                    progress = fraction.takeIf { count >= 0 },
                    message = when (count) {
                        -1 -> "Tap the gauge with two fingers within 15 seconds to approve."
                        size -> "Verifying on gauge…"
                        else -> "Sending $tag · ${(fraction * 100).toInt()}%"
                    },
                )
            }
            if (local == null) image = null
            current.value = current.value.copy(message = "Waiting for the gauge to restart…")
            val verified = withTimeoutOrNull(60_000) {
                transport.linkGeneration.first { it > generation }
                val restartedGeneration = transport.linkGeneration.value
                val after = try {
                    api.getState()
                } catch (e: CancellationException) {
                    throw e
                } catch (_: Exception) {
                    return@withTimeoutOrNull false
                }
                val rebooted = after.uptimeMs > 0 &&
                    after.uptimeMs <= SystemClock.elapsedRealtime() - finalWriteAt + 1_000
                val runningDigest = optionalDeviceInfo { runningFirmwareDigest(transport.readDeviceInfo()) }
                container.transportController.transport.value === transport &&
                    transport.linkGeneration.value == restartedGeneration &&
                    (runningDigest == null || runningDigest == targetDigest) &&
                    confirmsFirmwareInstall(tag, after.firmwareVersion, rebooted, sameVersion,
                        acknowledged || (baseDigest != null && baseDigest != targetDigest &&
                            runningDigest == targetDigest))
            }
            if (verified == true) {
                withContext(Dispatchers.IO) { container.firmwareBaseCache.store(selectedImage) }
                "Installed $tag"
            } else "Installation unconfirmed. Reconnect to check the firmware version."
        }
}

internal fun confirmsFirmwareInstall(
    tag: String,
    runningVersion: String,
    rebooted: Boolean,
    sameVersion: Boolean,
    acknowledged: Boolean,
): Boolean = rebooted && (!sameVersion || acknowledged) &&
    sameFirmwareVersion(tag, runningVersion)

private suspend fun <T> optionalDeviceInfo(read: suspend () -> T): T? = try {
    read()
} catch (e: CancellationException) {
    throw e
} catch (_: Exception) {
    null
}
