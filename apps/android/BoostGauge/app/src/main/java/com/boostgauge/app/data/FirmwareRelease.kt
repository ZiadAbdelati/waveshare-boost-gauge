package com.boostgauge.app.data

import java.io.InputStream
import java.security.MessageDigest
import java.nio.ByteBuffer
import java.nio.ByteOrder
import okio.source
import java.util.concurrent.TimeUnit
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.OkHttpClient
import okhttp3.Request

private const val MAX_IMAGE = 0x400000
private const val REPO = "ZiadAbdelati/waveshare-boost-gauge"
private const val APP = "boost_gauge.bin"
private val localVersionPattern = Regex("""[A-Za-z0-9][A-Za-z0-9._+-]{0,30}""")
private val versionPattern = Regex("""v?(\d+)\.(\d+)\.(\d+)""")

private fun version(value: String) = versionPattern.matchEntire(value)
    ?.groupValues?.drop(1)?.map { it.toInt() } ?: error("Unrecognized firmware version $value")

internal fun newerRelease(tag: String, installed: String): Boolean {
    val current = version(installed)
    version(tag).forEachIndexed { i, n -> if (n != current[i]) return n > current[i] }
    return false
}

internal fun localDowngrade(tag: String, installed: String): Boolean? =
    runCatching { newerRelease(installed, tag) }.getOrNull()

internal fun sameFirmwareVersion(tag: String, installed: String): Boolean =
    runCatching { version(tag) == version(installed) }.getOrElse { tag == installed }

internal class LocalFirmware(val name: String, val tag: String, val image: FirmwareImage)

internal fun readLocalFirmware(name: String, input: InputStream): LocalFirmware {
    input.source().use { raw ->
        val buffer = okio.Buffer()
        var remaining = MAX_IMAGE + 1L
        while (remaining > 0) {
            val read = raw.read(buffer, minOf(remaining, 8192))
            if (read == -1L) break
            remaining -= read
        }
        require(remaining > 0) { "Firmware exceeds the 4 MiB limit" }
        return validateLocalFirmware(name, buffer.readByteArray())
    }
}

internal fun validateLocalFirmware(name: String, image: ByteArray): LocalFirmware {
    require(name.endsWith(".bin", ignoreCase = true)) { "Choose a firmware .bin file" }
    require(image.size in 112..MAX_IMAGE) { "Invalid firmware size" }
    val header = ByteBuffer.wrap(image).order(ByteOrder.LITTLE_ENDIAN)
    val segments = image[1].toInt()
    require(image[0] == 0xe9.toByte() && segments in 1..16 &&
        header.getShort(12).toInt() == 9 && image[23].toInt() == 1) {
        "Choose a hashed ESP32-S3 application image"
    }

    var offset = 24
    var checksum = 0xef
    repeat(segments) { index ->
        require(offset <= image.size - 8) { "Truncated firmware segment header" }
        val length = header.getInt(offset + 4)
        offset += 8
        require(length >= 0 && length % 4 == 0 && length <= image.size - offset &&
            (index != 0 || length >= 256)) { "Invalid firmware segment length" }
        val end = offset + length
        while (offset < end) {
            checksum = checksum xor (image[offset].toInt() and 0xff)
            offset++
        }
    }
    require(header.getInt(32) == 0xabcd5432.toInt() && firmwareField(image, 80) == "boost_gauge") {
        "Firmware does not match the gauge"
    }
    val tag = firmwareField(image, 48)
    require(localVersionPattern.matches(tag)) { "Invalid firmware version" }
    val trailer = offset or 15
    require(image.size == trailer + 33 && (image[trailer].toInt() and 0xff) == checksum) {
        "Firmware checksum or length mismatch"
    }
    val sha = MessageDigest.getInstance("SHA-256")
    sha.update(image, 0, trailer + 1)
    require(sha.digest().contentEquals(image.copyOfRange(trailer + 1, image.size))) {
        "Firmware image hash mismatch"
    }
    return LocalFirmware(name, tag, FirmwareImage(image, sha.digest(image)))
}

private fun firmwareField(image: ByteArray, start: Int): String {
    val field = image.decodeToString(start, start + 32)
    require('\u0000' in field) { "Invalid firmware descriptor" }
    return field.substringBefore('\u0000')
}

internal class FirmwareImage(val bytes: ByteArray, val digest: ByteArray)

internal class FirmwareRelease(val tag: String, val size: Int) {
    init {
        version(tag)
        require(size in 112..MAX_IMAGE) { "Invalid firmware size" }
    }

    fun download(): FirmwareImage {
        val base = "https://github.com/$REPO/releases/download/$tag"
        val checksums = fetch("$base/SHA256SUMS", 65536).decodeToString()
        return verify(fetch("$base/$APP", size), checksums)
    }

    fun verify(image: ByteArray, checksums: String): FirmwareImage {
        val expected = releaseChecksum(checksums) ?: error("Firmware checksum missing or ambiguous")
        val digest = MessageDigest.getInstance("SHA-256").digest(image)
        check(image.size == size && digest.contentEquals(expected.chunked(2).map { it.toInt(16).toByte() }.toByteArray())) {
            "Firmware checksum or size mismatch"
        }
        // ESP-IDF app descriptor follows the 24-byte image and 8-byte segment headers.
        check(image[0] == 0xe9.toByte() && firmwareField(image, 80) == "boost_gauge" && version(firmwareField(image, 48)) == version(tag)) {
            "Firmware does not match the gauge or release"
        }
        return FirmwareImage(image, digest)
    }

    companion object {
        private val client = OkHttpClient.Builder().followSslRedirects(false)
            .callTimeout(90, TimeUnit.SECONDS).build()

        private val baseClient = client.newBuilder().callTimeout(4, TimeUnit.SECONDS).build()

        fun downloadBase(runningVersion: String, digest: String): FirmwareImage? {
            if (!versionPattern.matches(runningVersion)) return null
            val tag = "v" + runningVersion.removePrefix("v")
            val base = "https://github.com/$REPO/releases/download/$tag"
            val checksums = fetch("$base/SHA256SUMS", 65536, baseClient).decodeToString()
            if (releaseChecksum(checksums)?.lowercase() != digest) return null
            val bytes = fetch("$base/$APP", MAX_IMAGE, baseClient)
            val local = validateLocalFirmware(APP, bytes)
            return local.image.takeIf { sameFirmwareVersion(local.tag, tag) && it.digest.hexDigest() == digest }
        }

        fun latest(): FirmwareRelease {
            val payload = fetch("https://api.github.com/repos/$REPO/releases/latest", 1024 * 1024)
            val release = Json.parseToJsonElement(payload.decodeToString()).jsonObject
            val assets = release.getValue("assets").jsonArray.map { it.jsonObject }
            fun asset(name: String) = assets.singleOrNull { it["name"]?.jsonPrimitive?.content == name }
                ?: error("Latest release is missing $name")
            asset("SHA256SUMS")
            return FirmwareRelease(
                release.getValue("tag_name").jsonPrimitive.content,
                asset(APP).getValue("size").jsonPrimitive.content.toInt(),
            )
        }

        private fun fetch(url: String, limit: Int, client: OkHttpClient = this.client): ByteArray {
            val request = Request.Builder().url(url).header("User-Agent", "BoostGauge-Android").build()
            client.newCall(request).execute().use { response ->
                check(response.isSuccessful) { "GitHub download failed (HTTP ${response.code})" }
                val source = requireNotNull(response.body).source()
                check(!source.request(limit + 1L)) { "GitHub download exceeded the size limit" }
                return source.readByteArray()
            }
        }
    }
}

private fun releaseChecksum(checksums: String): String? {
    val entry = Regex("""([0-9a-fA-F]{64})\s+\*?boost_gauge\.bin""")
    return checksums.lineSequence().mapNotNull { entry.matchEntire(it.trim()) }
        .singleOrNull()?.groupValues?.get(1)
}
