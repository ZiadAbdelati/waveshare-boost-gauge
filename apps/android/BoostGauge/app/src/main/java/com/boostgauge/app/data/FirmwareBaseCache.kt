package com.boostgauge.app.data

import java.io.File
import java.io.IOException

internal val firmwareDigestPattern = Regex("[0-9a-f]{64}")

internal fun ByteArray.hexDigest(): String = joinToString("") { "%02x".format(it) }

internal class FirmwareBaseCache(private val directory: File) {
    fun resolve(
        version: String,
        digest: String,
        download: (String, String) -> FirmwareImage? = FirmwareRelease.Companion::downloadBase,
    ): FirmwareImage? {
        if (!firmwareDigestPattern.matches(digest)) return null
        return read(digest) ?: optional {
            val downloaded = download(version, digest) ?: return@optional null
            val image = validateLocalFirmware("boost_gauge.bin", downloaded.bytes).image
            image.takeIf { it.digest.hexDigest() == digest }?.also(::store)
        }
    }

    @Synchronized
    internal fun read(digest: String): FirmwareImage? = optional {
        if (!firmwareDigestPattern.matches(digest)) return@optional null
        val file = File(directory, "$digest.bin")
        if (!file.isFile) return@optional null
        val image = readLocalFirmware(file.name, file.inputStream()).image
        image.takeIf { it.digest.hexDigest() == digest }?.also {
            file.setLastModified(System.currentTimeMillis())
        }
    }

    @Synchronized
    fun store(image: FirmwareImage) {
        optional {
            directory.mkdirs()
            val digest = image.digest.hexDigest()
            val verified = validateLocalFirmware("boost_gauge.bin", image.bytes).image
            if (!verified.digest.contentEquals(image.digest)) return@optional
            val temporary = File.createTempFile("firmware-", ".tmp", directory)
            try {
                temporary.writeBytes(image.bytes)
                val entry = File(directory, "$digest.bin")
                if (temporary.renameTo(entry)) {
                    directory.listFiles().orEmpty()
                        .filter { it != entry && firmwareDigestPattern.matches(it.name.removeSuffix(".bin")) }
                        .sortedByDescending { it.lastModified() }
                        .drop(4).forEach { it.delete() }
                }
            } finally {
                temporary.delete()
            }
        }
    }

    private fun <T> optional(block: () -> T): T? = try {
        block()
    } catch (_: IOException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    } catch (_: IllegalStateException) {
        null
    }
}
