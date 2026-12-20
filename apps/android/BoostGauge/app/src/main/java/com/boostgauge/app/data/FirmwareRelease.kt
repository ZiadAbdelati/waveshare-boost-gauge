package com.boostgauge.app.data

import java.security.MessageDigest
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
private val versionPattern = Regex("""v?(\d+)\.(\d+)\.(\d+)""")

private fun version(value: String) = versionPattern.matchEntire(value)
    ?.groupValues?.drop(1)?.map { it.toInt() } ?: error("Unrecognized firmware version $value")

internal fun newerRelease(tag: String, installed: String): Boolean {
    val current = version(installed)
    version(tag).forEachIndexed { i, n -> if (n != current[i]) return n > current[i] }
    return false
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
        val entry = Regex("""([0-9a-fA-F]{64})\s+\*?boost_gauge\.bin""")
        val expected = checksums.lineSequence().mapNotNull { entry.matchEntire(it.trim()) }
            .singleOrNull()?.groupValues?.get(1) ?: error("Firmware checksum missing or ambiguous")
        val digest = MessageDigest.getInstance("SHA-256").digest(image)
        check(image.size == size && digest.contentEquals(expected.chunked(2).map { it.toInt(16).toByte() }.toByteArray())) {
            "Firmware checksum or size mismatch"
        }
        // ESP-IDF app descriptor follows the 24-byte image and 8-byte segment headers.
        fun field(start: Int) = image.decodeToString(start, start + 32).substringBefore('\u0000')
        check(image[0] == 0xe9.toByte() && field(80) == "boost_gauge" && version(field(48)) == version(tag)) {
            "Firmware does not match the gauge or release"
        }
        return FirmwareImage(image, digest)
    }

    companion object {
        private val client = OkHttpClient.Builder().followSslRedirects(false)
            .callTimeout(90, TimeUnit.SECONDS).build()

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

        private fun fetch(url: String, limit: Int): ByteArray {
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
