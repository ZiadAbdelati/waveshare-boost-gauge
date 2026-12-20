package com.boostgauge.app.data.transport

import com.boostgauge.app.data.FirmwareImage
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** One window in flight. Progress advances only when the gauge confirms a flash write. */
internal suspend fun transferFirmware(
    image: FirmwareImage,
    mtu: Int,
    write: suspend (ByteArray) -> Unit,
    receive: suspend () -> ByteArray,
    progress: (Int) -> Unit,
): Boolean {
    val capacity = minOf(244, mtu - 3)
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

    val size = image.bytes.size
    try {
        write(packet(1, size, 32).put(image.digest).array())
        progress(-1)
        expect(0, 0)
        progress(0)
        var offset = 0
        while (offset < size) {
            val boundary = minOf(size, offset + 8192)
            while (offset < boundary) {
                val count = minOf(capacity - 5, boundary - offset)
                write(packet(2, offset, count).put(image.bytes, offset, count).array())
                offset += count
            }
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
