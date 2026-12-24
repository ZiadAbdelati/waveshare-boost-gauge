package com.boostgauge.app.data.transport

import com.boostgauge.app.data.FirmwareImage
import com.boostgauge.app.data.api.ApiJson
import com.boostgauge.app.data.firmwareDigestPattern
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.zip.Deflater
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull

private const val OTA_WINDOW = 8192
private const val OTA_V2_MIN_WRITE = 137

private fun otaWriteCapacity(mtu: Int): Int = minOf(244, mtu - 3)

internal fun supportsCompressedOta(deviceInfo: String, mtu: Int): Boolean {
    if (otaWriteCapacity(mtu) < OTA_V2_MIN_WRITE) return false
    val version = otaInfo(deviceInfo)?.get("ota") as? JsonPrimitive
    return version != null && !version.isString && version.intOrNull == 2
}

private fun otaInfo(deviceInfo: String): JsonObject? =
    runCatching { ApiJson.json.parseToJsonElement(deviceInfo) as? JsonObject }.getOrNull()

internal fun runningFirmwareDigest(deviceInfo: String): String? =
    (otaInfo(deviceInfo)?.get("sha256") as? JsonPrimitive)?.takeIf { it.isString }
        ?.content?.takeIf(firmwareDigestPattern::matches)

internal fun deltaBaseDigest(deviceInfo: String, mtu: Int): String? {
    if (!supportsCompressedOta(deviceInfo, mtu)) return null
    val delta = otaInfo(deviceInfo)?.get("delta") as? JsonPrimitive
    if (delta == null || delta.isString || delta.intOrNull != 1) return null
    return runningFirmwareDigest(deviceInfo)
}

private class DeltaSource(private val bytes: ByteArray) {
    private val words = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
    // Ignore repeated words so padding and common instructions cannot dominate the votes.
    private val offsets = HashMap<Long, Int>().apply {
        for (offset in 0..bytes.size - 8 step 32) {
            val word = words.getLong(offset)
            put(word, if (containsKey(word)) -1 else offset)
        }
    }

    fun encode(target: ByteArray, offset: Int, size: Int, limit: Int): ByteArray? {
        if (limit <= 4) return null
        val last = bytes.size - size
        val votes = HashMap<Int, Int>()
        val targetWords = ByteBuffer.wrap(target).order(ByteOrder.LITTLE_ENDIAN)
        for (anchor in 0 until size - 7 step 257) {
            // Scanning 32 positions covers every alignment to the sampled source.
            for (position in anchor until minOf(anchor + 32, size - 7)) {
                val match = offsets[targetWords.getLong(offset + position)] ?: continue
                if (match < 0) continue
                val source = match - position
                if (source in 0..last && source != offset) {
                    votes[source] = (votes[source] ?: 0) + 1
                }
            }
        }
        val candidates = buildList {
            if (offset <= last) add(offset)
            votes.entries.sortedWith(compareByDescending<Map.Entry<Int, Int>> { it.value }.thenBy { it.key })
                .take(2).forEach { add(it.key) }
        }
        var best: ByteArray? = null
        val difference = ByteArray(size)
        for (source in candidates) {
            for (index in difference.indices) {
                difference[index] = (target[offset + index].toInt() xor bytes[source + index].toInt()).toByte()
            }
            val encoded = compressWindow(difference, 0, size) ?: continue
            if (encoded.size + 4 < (best?.size ?: limit)) {
                best = ByteBuffer.allocate(encoded.size + 4).order(ByteOrder.LITTLE_ENDIAN)
                    .putInt(source).put(encoded).array()
            }
        }
        return best
    }
}

private fun compressWindow(image: ByteArray, offset: Int, size: Int): ByteArray? {
    if (size <= 1) return null
    val deflater = Deflater(Deflater.DEFAULT_COMPRESSION, true)
    return try {
        deflater.setInput(image, offset, size)
        deflater.finish()
        val output = ByteArray(size - 1)
        val encodedSize = deflater.deflate(output)
        if (deflater.finished()) output.copyOf(encodedSize) else null
    } catch (_: RuntimeException) {
        null
    } finally {
        deflater.end()
    }
}

/** One window per ACK. V2 grants the next window before flash completes, except at EOF. */
internal suspend fun transferFirmware(
    image: FirmwareImage,
    mtu: Int,
    write: suspend (ByteArray) -> Unit,
    receive: suspend () -> ByteArray,
    progress: (Int) -> Unit,
    compressedOta: Boolean = false,
    deltaBase: FirmwareImage? = null,
): Boolean {
    val capacity = otaWriteCapacity(mtu)
    val useV2 = compressedOta && capacity >= OTA_V2_MIN_WRITE
    check(capacity >= 37) { "Bluetooth packet size too small. Reconnect and retry." }
    fun packet(type: Byte, position: Int, length: Int) =
        ByteBuffer.allocate(5 + length).order(ByteOrder.LITTLE_ENDIAN).put(type).putInt(position)
    suspend fun expect(type: Int, position: Int) {
        val bytes = withTimeoutOrNull(if (position == 0) 30_000L else 20_000L) { receive() } ?: throw TransportException("Gauge update timed out")
        check(bytes.size == 5) { "Invalid gauge reply" }
        val reply = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        val code = reply.get().toInt()
        val value = reply.int
        check(code != 2) { "Gauge rejected update (code $value)" }
        check(code == type && value == position) { "Unexpected update acknowledgement" }
    }

    val base = deltaBase?.takeIf { useV2 && !it.digest.contentEquals(image.digest) }
    val source = base?.let { withContext(Dispatchers.Default) { DeltaSource(it.bytes) } }
    val size = image.bytes.size
    try {
        val begin = packet(when {
            base != null -> 8
            useV2 -> 5
            else -> 1
        }, size, if (base != null) 64 else 32).put(image.digest)
        if (base != null) begin.put(base.digest)
        write(begin.array())
        progress(-1)
        expect(0, 0)
        progress(0)
        var offset = 0
        while (offset < size) {
            val windowSize = minOf(OTA_WINDOW, size - offset)
            val compressed = if (useV2) {
                withContext(Dispatchers.Default) { compressWindow(image.bytes, offset, windowSize) }
            } else {
                null
            }
            val delta = source?.let {
                withContext(Dispatchers.Default) {
                    it.encode(image.bytes, offset, windowSize, compressed?.size ?: windowSize)
                }
            }
            val encoded = delta ?: compressed
            val bytes = encoded ?: image.bytes
            val start = if (encoded != null) 0 else offset
            val length = encoded?.size ?: windowSize
            var sent = 0
            while (sent < length) {
                val count = minOf(capacity - 5, length - sent)
                val opcode: Byte = when {
                    !useV2 || sent + count < length -> 2
                    delta != null -> 9
                    compressed != null -> 6
                    else -> 7
                }
                write(packet(opcode, offset + sent, count).put(bytes, start + sent, count).array())
                sent += count
            }
            offset += windowSize
            expect(0, offset)
            progress(offset)
        }
        // A reboot can interrupt the final reply after the slot is selected.
        // Only a fresh version read in FirmwareViewModel confirms installation.
        try {
            write(byteArrayOf(3))
            expect(1, size)
            return true
        } catch (_: TransportException) {
            return false
        }
    } catch (failure: Exception) {
        withContext(NonCancellable) {
            runCatching { withTimeoutOrNull(1500) { write(byteArrayOf(4)) } }
        }
        throw failure
    }
}
