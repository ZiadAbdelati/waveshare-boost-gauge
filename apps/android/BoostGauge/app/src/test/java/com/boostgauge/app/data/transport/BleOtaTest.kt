package com.boostgauge.app.data.transport

import com.boostgauge.app.data.FirmwareImage
import com.boostgauge.app.data.FirmwareRelease
import com.boostgauge.app.data.newerRelease
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import kotlinx.coroutines.test.runTest
import org.junit.Assert.*
import org.junit.Test

class BleOtaTest {
    private fun reply(code: Byte, offset: Int): ByteArray =
        ByteBuffer.allocate(5).order(ByteOrder.LITTLE_ENDIAN).put(code).putInt(offset).array()

    @Test fun checksVersionsAndExactImage() {
        assertTrue(newerRelease("v1.10.0", "1.9.9"))
        assertFalse(newerRelease("v1.9.1", "v1.9.1"))
        assertFalse(newerRelease("v1.9.1", "2.0.0"))
        val image = ByteArray(512)
        image[0] = 0xe9.toByte()
        "1.9.1".encodeToByteArray().copyInto(image, 48)
        "boost_gauge".encodeToByteArray().copyInto(image, 80)
        val digest = MessageDigest.getInstance("SHA-256").digest(image)
        val hash = digest.joinToString("") { "%02x".format(it) }
        val sums = "$hash  boost_gauge.bin\n"
        val release = FirmwareRelease("v1.9.1", image.size)
        assertArrayEquals(digest, release.verify(image, sums).digest)
        assertThrows(Exception::class.java) { release.verify(image, "$hash  boost_gauge_merged.bin") }
        assertThrows(Exception::class.java) { FirmwareRelease("1.9.2", image.size).verify(image, sums) }
        image[300] = 1
        assertThrows(Exception::class.java) { release.verify(image, sums) }
    }

    @Test fun negotiatedWritesSplitAtExactWindowBoundaries() = runTest {
        for (mtu in listOf(40, 185, 256, 517)) {
            val image = FirmwareImage(ByteArray(16501) { it.toByte() }, ByteArray(32) { 77 })
            val offsets = mutableListOf<Int>()
            var cursor = 0
            var ended = false
            transferFirmware(image, mtu, write = { packet ->
                assertTrue(packet.size <= minOf(mtu - 3, 244))
                val frame = ByteBuffer.wrap(packet).order(ByteOrder.LITTLE_ENDIAN)
                when (frame.get().toInt()) {
                    1 -> {
                        assertEquals(image.bytes.size, frame.int)
                        assertArrayEquals(image.digest, packet.copyOfRange(5, packet.size))
                    }
                    2 -> {
                        assertEquals(cursor, frame.int)
                        while (frame.hasRemaining()) assertEquals(image.bytes[cursor++], frame.get())
                    }
                    3 -> ended = true
                    else -> fail()
                }
            }, receive = {
                offsets.add(cursor)
                reply(if (ended) 1 else 0, cursor)
            }, progress = {})
            assertEquals(listOf(0, 8192, 16384, 16501, 16501), offsets)
        }
    }

    @Test fun rebootBeforeFinalReplyLeavesVersionCheckToCaller() = runTest {
        val writes = mutableListOf<Int>()
        val acknowledged = transferFirmware(FirmwareImage(ByteArray(12), ByteArray(32)), 185,
            write = { writes.add(it.first().toInt()) },
            receive = {
                when (writes.last()) {
                    1 -> reply(0, 0)
                    2 -> reply(0, 12)
                    else -> throw TransportException("reboot")
                }
            }, progress = {})
        assertFalse(acknowledged)
        assertEquals(listOf(1, 2, 3), writes)
    }

    @Test fun abortsOnErrorMissingOrIncorrectAck() = runTest {
        for (ack in listOf(reply(0, 1), reply(2, 4), byteArrayOf(), null)) {
            val writes = mutableListOf<Int>()
            val result = runCatching {
                transferFirmware(FirmwareImage(ByteArray(500), ByteArray(32)), 185,
                    write = { writes.add(it.first().toInt()) },
                    receive = { ack ?: kotlinx.coroutines.awaitCancellation() },
                    progress = {})
            }
            assertTrue(result.isFailure)
            assertEquals(listOf(1, 4), writes)
        }
    }
}
