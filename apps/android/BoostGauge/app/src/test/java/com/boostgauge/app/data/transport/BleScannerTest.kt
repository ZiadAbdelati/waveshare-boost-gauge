package com.boostgauge.app.data.transport

import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanRecord
import android.bluetooth.le.ScanResult
import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [29, 33])
class BleScannerTest {
    private val address = "AA:BB:CC:DD:EE:FF"
    private val expectedGauge = BleScanResult(address, "BoostGauge")

    private val flags = byteArrayOf(0x02, 0x01, 0x06)
    // Complete 128-bit service UUID list, in the gauge's on-air byte order.
    private val serviceAdvertisement = flags + byteArrayOf(
        0x11, 0x07, 0xa0.toByte(), 0xb6.toByte(), 0x00, 0x00, 0x00, 0x00,
        0x00, 0x80.toByte(), 0x00, 0x40, 0x00, 0x00, 0x00, 0x00, 0xa0.toByte(),
        0xb6.toByte(),
    )

    @Test
    fun identifiesGaugeWhenTheScanRecordMergesAdvertisementAndScanResponse() {
        val record = serviceAdvertisement + completeName("BoostGauge")

        assertEquals(expectedGauge, gaugeScanResult(scanResult(record)))
    }

    @Test
    fun identifiesUuidOnlyAdvertisementAndIgnoresConflictingCachedName() {
        val result = scanResult(serviceAdvertisement, cachedName = "OBDLink CX")

        assertEquals(expectedGauge, gaugeScanResult(result))
    }

    @Test
    fun identifiesTheExactNameFromTheScanResponseWithoutTheUuid() {
        val result = scanResult(completeName("BoostGauge"), cachedName = "Old device name")

        assertEquals(expectedGauge, gaugeScanResult(result))
    }

    @Test
    fun rejectsAnUnrelatedAdvertisementDespiteCachedGaugeName() {
        val result = scanResult(flags + completeName("OBDLink CX"), cachedName = "BoostGauge")

        assertNull(gaugeScanResult(result))
    }

    @Test
    fun rejectsMissingScanRecordDespiteCachedGaugeName() {
        assertNull(gaugeScanResult(scanResult(null, cachedName = "BoostGauge")))
    }

    private fun completeName(name: String): ByteArray {
        val nameBytes = name.toByteArray(Charsets.UTF_8)
        return byteArrayOf((nameBytes.size + 1).toByte(), 0x09) + nameBytes
    }

    @Suppress("DEPRECATION")
    private fun scanResult(packet: ByteArray?, cachedName: String? = null): ScanResult {
        val context: Context = ApplicationProvider.getApplicationContext()
        val manager = requireNotNull(context.getSystemService(BluetoothManager::class.java))
        val device = requireNotNull(manager.adapter).getRemoteDevice(address)
        if (cachedName != null) {
            shadowOf(device).setName(cachedName)
            assertEquals(cachedName, device.name)
        }
        // Android hides the raw scan record parser from the public SDK.
        val record = packet?.let {
            ScanRecord::class.java.getMethod("parseFromBytes", ByteArray::class.java)
                .invoke(null, it) as ScanRecord
        }
        return ScanResult(device, record, -54, 0L)
    }
}
