package com.boostgauge.app.data.transport

import com.boostgauge.app.data.FirmwareImage
import com.boostgauge.app.data.FirmwareRelease
import com.boostgauge.app.data.newerRelease
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import java.util.Random
import java.util.zip.Inflater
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
            }, compressedOta = mtu == 40, receive = {
                offsets.add(cursor)
                reply(if (ended) 1 else 0, cursor)
            }, progress = {})
            assertEquals(listOf(0, 8192, 16384, 16501, 16501), offsets)
        }
    }

    @Test fun compressedOtaRequiresNumericVersionAndMinimumWriteSize() {
        assertTrue(supportsCompressedOta("""{"ota":2}""", 140))
        assertFalse(supportsCompressedOta("""{"ota":2}""", 139))
        for (info in listOf("""{"ota":"2"}""", """{"ota":1}""", """{"ota":3}""", "{}", "{", "[]")) {
            assertFalse(supportsCompressedOta(info, 517))
        }
    }

    @Test fun compressedOtaFramesCompressedRawAndShortWindows() = runTest {
        val random = ByteArray(8192).also { Random(17).nextBytes(it) }
        val bytes = ByteArray(8192) { random[it % 512] } + random + byteArrayOf(7)
        val digest = ByteArray(32) { 42 }
        val received = ByteArrayOutputStream()
        val terminalOpcodes = mutableListOf<Int>()
        val progress = mutableListOf<Int>()
        var blockBase = 0
        var ended = false
        assertTrue(transferFirmware(FirmwareImage(bytes, digest), 140, write = { packet ->
            assertTrue(packet.size <= 137)
            val frame = ByteBuffer.wrap(packet).order(ByteOrder.LITTLE_ENDIAN)
            when (val opcode = frame.get().toInt()) {
                5 -> {
                    assertEquals(bytes.size, frame.int)
                    assertArrayEquals(digest, packet.copyOfRange(5, packet.size))
                }
                2, 6, 7 -> {
                    assertEquals(blockBase + received.size(), frame.int)
                    received.write(packet, 5, packet.size - 5)
                    if (opcode != 2) {
                        terminalOpcodes.add(opcode)
                        val size = minOf(8192, bytes.size - blockBase)
                        val encoded = received.toByteArray()
                        val decoded = if (opcode == 6) {
                            assertTrue(encoded.size in 133 until size)
                            val output = ByteArray(size)
                            val inflater = Inflater(true)
                            try {
                                inflater.setInput(encoded)
                                assertEquals(size, inflater.inflate(output))
                                assertTrue(inflater.finished())
                                assertEquals(0, inflater.remaining)
                            } finally {
                                inflater.end()
                            }
                            output
                        } else {
                            encoded
                        }
                        assertArrayEquals(bytes.copyOfRange(blockBase, blockBase + size), decoded)
                        blockBase += size
                        received.reset()
                    }
                }
                3 -> ended = true
                else -> fail()
            }
        }, receive = {
            assertEquals(0, received.size())
            reply(if (ended) 1 else 0, blockBase)
        }, progress = { progress.add(it) }, compressedOta = true))
        assertEquals(listOf(6, 7, 7), terminalOpcodes)
        assertEquals(listOf(-1, 0, 8192, 16384, bytes.size), progress)
    }

    @Test fun deltaRequiresExactCapabilityAndDigest() {
        val digest = "a7".repeat(32)
        val info = """{"ota":2,"delta":1,"sha256":"$digest"}"""
        assertEquals(digest, deltaBaseDigest(info, 140))
        assertNull(deltaBaseDigest(info, 139))
        assertNull(deltaBaseDigest(info.replace("a7", "A7"), 140))
        assertNull(deltaBaseDigest(info.replace("\"delta\":1", "\"delta\":\"1\""), 140))
        assertNull(deltaBaseDigest(info.replace("\"ota\":2", "\"ota\":1"), 140))
    }

    @Test fun deltaUsesShiftedSourceAndRegularBlocksWithOriginalAcks() = runTest {
        val source = ByteArray(8192 + 41).also { Random(17).nextBytes(it) }
        val target = source.copyOfRange(41, source.size) + ByteArray(8192).also { Random(11).nextBytes(it) }
        target[417] = 77
        val sourceImage = FirmwareImage(source, ByteArray(32) { 18 })
        val targetImage = FirmwareImage(target, ByteArray(32) { 19 })
        val encoded = ByteArrayOutputStream()
        val terminalOpcodes = mutableListOf<Int>()
        var cursor = 0
        var ended = false
        assertTrue(transferFirmware(targetImage, 140, write = { packet ->
            val frame = ByteBuffer.wrap(packet).order(ByteOrder.LITTLE_ENDIAN)
            when (val opcode = frame.get().toInt()) {
                8 -> {
                    assertEquals(69, packet.size)
                    assertEquals(target.size, frame.int)
                    assertArrayEquals(targetImage.digest + sourceImage.digest, packet.copyOfRange(5, 69))
                }
                2, 7, 9 -> {
                    assertEquals(cursor + encoded.size(), frame.int)
                    encoded.write(packet, 5, packet.size - 5)
                    if (opcode != 2) {
                        terminalOpcodes.add(opcode)
                        val payload = encoded.toByteArray()
                        val decoded = if (opcode == 9) {
                            val position = ByteBuffer.wrap(payload).order(ByteOrder.LITTLE_ENDIAN).int
                            assertEquals(41, position)
                            val difference = ByteArray(8192)
                            val inflater = Inflater(true)
                            try {
                                inflater.setInput(payload, 4, payload.size - 4)
                                assertEquals(difference.size, inflater.inflate(difference))
                                assertTrue(inflater.finished())
                                assertEquals(0, inflater.remaining)
                            } finally {
                                inflater.end()
                            }
                            ByteArray(8192) { (difference[it].toInt() xor source[position + it].toInt()).toByte() }
                        } else payload
                        assertArrayEquals(target.copyOfRange(cursor, cursor + 8192), decoded)
                        cursor += 8192
                        encoded.reset()
                    }
                }
                3 -> ended = true
                else -> fail("Unexpected opcode $opcode")
            }
        }, receive = { reply(if (ended) 1 else 0, cursor) }, progress = {},
            compressedOta = true, deltaBase = sourceImage))
        assertEquals(listOf(9, 7), terminalOpcodes)
    }

    @Test fun identicalImageSkipsDeltaBegin() = runTest {
        val image = FirmwareImage(byteArrayOf(2), ByteArray(32))
        val opcodes = mutableListOf<Int>()
        assertTrue(transferFirmware(image, 140, write = { opcodes.add(it.first().toInt()) },
            receive = {
                when (opcodes.last()) {
                    5 -> reply(0, 0)
                    7 -> reply(0, 1)
                    3 -> reply(1, 1)
                    else -> error("Unexpected opcode")
                }
            }, progress = {}, compressedOta = true, deltaBase = image))
        assertEquals(listOf(5, 7, 3), opcodes)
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
