package com.boostgauge.app.data

import com.boostgauge.app.ui.viewmodels.confirmsFirmwareInstall
import java.io.ByteArrayInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import org.junit.Assert.*
import org.junit.Test

class LocalFirmwareTest {
    private fun firmware(version: String = "7.8.9"): ByteArray {
        val image = ByteArray(336)
        val header = ByteBuffer.wrap(image).order(ByteOrder.LITTLE_ENDIAN)
        image[0] = 0xe9.toByte()
        image[1] = 1
        header.putShort(12, 9)
        image[23] = 1
        header.putInt(28, 256)
        header.putInt(32, 0xabcd5432.toInt())
        version.encodeToByteArray().copyInto(image, 48)
        "boost_gauge".encodeToByteArray().copyInto(image, 80)
        image[303] = (32 until 288).fold(0xef) { xor, i -> xor xor (image[i].toInt() and 0xff) }.toByte()
        MessageDigest.getInstance("SHA-256").digest(image.copyOf(304)).copyInto(image, 304)
        return image
    }

    @Test fun deltaBaseCacheUsesExactBytesAndFallsBackWhenUnavailable() {
        val directory = java.nio.file.Files.createTempDirectory("boost-bases").toFile()
        try {
            val cache = FirmwareBaseCache(directory)
            val image = validateLocalFirmware("gauge.bin", firmware("dev-custom")).image
            val digest = image.digest.hexDigest()
            assertNull(cache.resolve("dev-custom", digest) { _, _ -> throw java.io.IOException("offline") })
            assertNull(cache.resolve("dev-custom", "00".repeat(32)) { _, _ -> image })
            assertArrayEquals(image.bytes, cache.resolve("dev-custom", digest) { _, _ -> image }?.bytes)
            assertArrayEquals(image.bytes, cache.resolve("dev-custom", digest) { _, _ -> error("cache miss") }?.bytes)
            directory.resolve("$digest.bin").writeText("corrupt")
            assertNull(cache.resolve("dev-custom", digest) { _, _ -> null })
            repeat(6) {
                cache.store(validateLocalFirmware("gauge.bin", firmware("1.0.$it")).image)
            }
            assertEquals(5, directory.listFiles()?.size)
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test fun validatesLocalImageAndUsesWholeFileDigestForOta() {
        val image = firmware()
        val selection = readLocalFirmware("boost.BIN", ByteArrayInputStream(image))
        assertEquals("7.8.9", selection.tag)
        assertArrayEquals(image, selection.image.bytes)
        assertArrayEquals(MessageDigest.getInstance("SHA-256").digest(image), selection.image.digest)
    }

    @Test fun rejectsCorruptionWrongArtifactAndOversizeFiles() {
        for (offset in listOf(0, 1, 12, 23, 29, 32, 80, 280, 303, 335)) {
            val corrupt = firmware().also { it[offset] = (it[offset].toInt() xor 0x40).toByte() }
            assertThrows(IllegalArgumentException::class.java) { validateLocalFirmware("gauge.bin", corrupt) }
        }
        for (wrong in listOf(firmware().copyOf(335), firmware().copyOf(337), ByteArray(4096) + firmware())) {
            assertThrows(IllegalArgumentException::class.java) { validateLocalFirmware("gauge.bin", wrong) }
        }
        assertThrows(IllegalArgumentException::class.java) { validateLocalFirmware("gauge.zip", firmware()) }
        assertThrows(IllegalArgumentException::class.java) {
            readLocalFirmware("gauge.bin", ByteArrayInputStream(ByteArray(0x400001)))
        }
    }

    @Test fun developmentVersionsUseExactMatchAndUnknownDowngradeOrder() {
        val dev = "v7.7.4-9-gd095db6-dirty"
        assertEquals(dev, validateLocalFirmware("gauge.bin", firmware(dev)).tag)
        assertNull(localDowngrade("v7.8.9", dev))
        assertTrue(localDowngrade("v7.8.8", "7.8.9")!!)
        assertTrue(sameFirmwareVersion(dev, dev))
        assertFalse(sameFirmwareVersion(dev, dev.removePrefix("v")))
        assertThrows(IllegalStateException::class.java) { newerRelease("v7.8.9", dev) }
    }

    @Test fun verificationRequiresRebootAndFinalAcknowledgementForReinstall() {
        assertFalse(confirmsFirmwareInstall("7.8.9", "v7.8.9", false, true, true))
        assertFalse(confirmsFirmwareInstall("7.8.9", "v7.8.9", true, true, false))
        assertTrue(confirmsFirmwareInstall("7.8.9", "v7.8.9", true, true, true))
        assertTrue(confirmsFirmwareInstall("7.8.9", "v7.8.9", true, false, false))
        assertFalse(confirmsFirmwareInstall("7.8.9", "v7.8.8", true, false, true))
    }
}
