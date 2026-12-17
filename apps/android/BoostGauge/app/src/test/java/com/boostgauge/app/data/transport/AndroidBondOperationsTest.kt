package com.boostgauge.app.data.transport

import android.Manifest
import android.app.Application
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.Intent
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [29, 33])
class AndroidBondOperationsTest {
    private val context = ApplicationProvider.getApplicationContext<Application>()
    private val device = context.getSystemService(BluetoothManager::class.java)
        .adapter.getRemoteDevice("AA:BB:CC:DD:EE:FF")
    private val bond = AndroidBondOperations(context)

    private fun startBondWithoutStateChange() {
        shadowOf(context).grantPermissions(Manifest.permission.BLUETOOTH_CONNECT)
        shadowOf(device).setBondState(BluetoothDevice.BOND_NONE)
        shadowOf(device).setCreatedBond(true)
        assertTrue(bond.createBond(device))
        assertEquals(BluetoothDevice.BOND_NONE, bond.bondState(device))
    }

    private fun reportBondState(previous: Int, current: Int) {
        shadowOf(device).setBondState(current)
        context.sendBroadcast(
            Intent(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
                .putExtra(BluetoothDevice.EXTRA_DEVICE, device)
                .putExtra(BluetoothDevice.EXTRA_PREVIOUS_BOND_STATE, previous)
                .putExtra(BluetoothDevice.EXTRA_BOND_STATE, current),
        )
        shadowOf(Looper.getMainLooper()).idle()
    }

    @Test
    fun acceptedBondWaitsThroughInitialNoneAndBondingUntilBonded() = runTest {
        startBondWithoutStateChange()
        val result = async { bond.awaitBondSettled(device, 15_000) }
        runCurrent()
        assertFalse("BOND_NONE before pairing starts must keep waiting", result.isCompleted)

        reportBondState(BluetoothDevice.BOND_NONE, BluetoothDevice.BOND_BONDING)
        runCurrent()
        assertFalse("BOND_BONDING is not terminal", result.isCompleted)

        reportBondState(BluetoothDevice.BOND_BONDING, BluetoothDevice.BOND_BONDED)
        runCurrent()
        assertTrue("BOND_BONDED settles the wait", result.isCompleted)
        result.await()
    }

    @Test
    fun acceptedBondWaitsForFailureTransitionToNone() = runTest {
        startBondWithoutStateChange()
        val result = async { bond.awaitBondSettled(device, 15_000) }
        runCurrent()
        assertFalse("Initial BOND_NONE must keep waiting", result.isCompleted)

        reportBondState(BluetoothDevice.BOND_NONE, BluetoothDevice.BOND_BONDING)
        runCurrent()
        assertFalse("BOND_BONDING is not terminal", result.isCompleted)

        reportBondState(BluetoothDevice.BOND_BONDING, BluetoothDevice.BOND_NONE)
        runCurrent()
        assertTrue("BOND_BONDING to BOND_NONE settles the wait", result.isCompleted)
        result.await()
    }
}
