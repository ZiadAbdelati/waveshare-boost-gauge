package com.boostgauge.app.ui.screens

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.material.icons.filled.LightMode
import com.boostgauge.app.ui.viewmodels.FirmwareViewModel
import com.boostgauge.app.data.localDowngrade
import com.boostgauge.app.data.sameFirmwareVersion
import com.boostgauge.app.data.newerRelease
import android.Manifest
import android.app.Application
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Build
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.filled.TireRepair
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Tv
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExposedDropdownMenuBox
import androidx.compose.material3.ExposedDropdownMenuDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MenuAnchorType
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.ui.graphics.Color
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import androidx.core.content.ContextCompat
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.boostgauge.app.AppContainer
import com.boostgauge.app.data.ConnectionStatus
import com.boostgauge.app.data.api.Obd
import com.boostgauge.app.data.settings.TransportSelection
import com.boostgauge.app.data.settings.AppearanceMode
import com.boostgauge.app.data.transport.BleScanResult
import com.boostgauge.app.data.transport.BleScanner
import com.boostgauge.app.ui.BoostCaption
import com.boostgauge.app.ui.BoostCaptionSemibold
import com.boostgauge.app.ui.BoostColors
import com.boostgauge.app.ui.BoostFootnote
import com.boostgauge.app.ui.BoostMetric
import com.boostgauge.app.ui.BoostMetricValue
import com.boostgauge.app.ui.BoostNavTitle
import com.boostgauge.app.ui.BoostSubheadline
import com.boostgauge.app.ui.PressureUnit
import com.boostgauge.app.ui.Timezones
import com.boostgauge.app.ui.components.CaptionText
import com.boostgauge.app.ui.components.GroupedSection
import com.boostgauge.app.ui.components.MetricRow
import com.boostgauge.app.ui.components.Pill
import com.boostgauge.app.ui.displayLabel
import com.boostgauge.app.ui.viewmodels.SettingsViewModel

internal enum class SettingsPage(val title: String) {
    Connection("Connection"),
    Display("Display"),
    Range("Range"),
    DemoMode("Demo mode"),
    ClockTimezone("Clock & Timezone"),
    ObdScanner("TPMS & OBD2"),
    Wifi("Wi-Fi"),
    About("About"),
}

@Composable
fun SettingsScreen(container: AppContainer, appearance: AppearanceMode) {
    val app = LocalContext.current.applicationContext as Application
    val viewModel: SettingsViewModel = viewModel(
        factory = viewModelFactory {
            initializer {
                SettingsViewModel(
                    api = container.api,
                    selection = container.transportController.selection,
                    selectTransport = { type, address, name ->
                        container.transportController.select(type, address, name)
                    },
                    repository = container.repository,
                    scanDevices = { BleScanner(app).scan() },
                    disconnectTransport = { container.transportController.disconnect() },
                    contextProvider = app,
                    forgetTransport = { container.transportController.forget() },
                )
            }
        },
    )
    val updater: FirmwareViewModel = viewModel()
    val update by updater.state.collectAsState()
    val state by viewModel.state.collectAsState()
    val selection by viewModel.transportSelection.collectAsState()
    val connectionStatus by viewModel.connectionStatus.collectAsState()
    val status by viewModel.status.collectAsState()
    val scope = rememberCoroutineScope()
    val fields = state.fields
    LaunchedEffect(Unit) { viewModel.refreshAll() }
    LaunchedEffect(connectionStatus) {
        if (connectionStatus == ConnectionStatus.Connected) viewModel.refreshAll()
    }
    // Initial-config mirror only: /themes carries the unit, but the live
    // propagation path (panel UNITS button, reconnect) is StatusViewModel's
    // adoption from every /state sample — this must not be load-bearing.
    LaunchedEffect(state.themes?.pressureUnit) {
        state.themes?.pressureUnit?.let { container.pressureUnit.apply(it) }
    }
    // The reference has no /state source, so an adopted /themes payload is the
    // only mirror path (initial load and every reference/theme write echo).
    LaunchedEffect(state.themes?.pressureAbsolute) {
        state.themes?.pressureAbsolute?.let { container.pressureReference.apply(it) }
    }
    var page by rememberSaveable {
        mutableStateOf<SettingsPage?>(
            com.boostgauge.app.MainActivity.debugInitialSettingsPage?.let { name ->
                val aliased = if (name == "ThemeDemo" || name == "Theme & demo") "DemoMode" else name
                SettingsPage.entries.firstOrNull { it.name == aliased }
                    ?: SettingsPage.entries.firstOrNull { it.title == name }
                    ?: SettingsPage.entries.firstOrNull { it.title == aliased }
            },
        )
    }
    val connectedStatus = status.takeIf { connectionStatus == ConnectionStatus.Connected }
    LaunchedEffect(page) {
        if (page == SettingsPage.About && update.release == null && update.local == null) {
            updater.checkLatest(connectedStatus?.firmwareVersion)
        }
    }
    if (update.installing) {
        val view = androidx.compose.ui.platform.LocalView.current
        androidx.compose.runtime.DisposableEffect(view) {
            val previous = view.keepScreenOn
            view.keepScreenOn = true
            onDispose { view.keepScreenOn = previous }
        }
        androidx.compose.material3.AlertDialog(
            onDismissRequest = {},
            title = { Text("Updating gauge") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(update.message)
                    update.progress?.let { androidx.compose.material3.LinearProgressIndicator(progress = { it }) }
                    Text("Keep the gauge powered and this app open.", style = BoostFootnote)
                }
            },
            confirmButton = {
                if (update.cancellable) TextButton(onClick = updater::cancel) { Text("Cancel") }
            },
        )
    }
    BackHandler(enabled = page != null) { page = null }
    // Success toasts ("Range saved") belong to the sub-page that raised them;
    // leaving the page clears them so they can't leak onto other pages.
    LaunchedEffect(page) { viewModel.clearMessage() }

    androidx.compose.foundation.layout.Box(modifier = Modifier.fillMaxSize()) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (page != null) {
                    IconButton(onClick = { page = null }) {
                        Icon(
                            Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = "Back",
                            tint = MaterialTheme.colorScheme.onBackground,
                        )
                    }
                }
                Text(
                    text = page?.title ?: "Settings",
                    style = BoostNavTitle,
                    color = MaterialTheme.colorScheme.onBackground,
                )
                Spacer(modifier = Modifier.weight(1f))
                if (page == null) {
                    val dark = appearance == AppearanceMode.DARK ||
                        (appearance == AppearanceMode.SYSTEM && isSystemInDarkTheme())
                    IconButton(onClick = {
                        scope.launch {
                            container.settingsStore.setAppearance(if (dark) AppearanceMode.LIGHT else AppearanceMode.DARK)
                        }
                    }) {
                        Icon(
                            if (dark) Icons.Filled.LightMode else Icons.Filled.DarkMode,
                            contentDescription = if (dark) "Switch to light mode" else "Switch to dark mode",
                        )
                    }
                } else IconButton(onClick = { viewModel.refreshAll() }) {
                    Icon(
                        Icons.Filled.Refresh,
                        contentDescription = "Refresh settings",
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
        when (page) {
            null -> {
                item {
                    SettingsMenu(onNavigate = { page = it })
                }
            }
            SettingsPage.Connection -> item {
                val reconnectAttempt by viewModel.reconnectAttempt.collectAsState()
                val connectionError by viewModel.connectionError.collectAsState()
                TransportSection(
                    selection = selection,
                    connectionStatus = connectionStatus,
                    reconnectAttempt = reconnectAttempt,
                    connectionError = connectionError,
                    scanning = state.scanning,
                    scanCompleted = state.scanCompleted,
                    scannedDevices = state.scannedDevices,
                    onBleSelected = viewModel::connectBle,
                    onScan = viewModel::scanForDevices,
                    onDisconnect = viewModel::disconnectBle,
                    onConnectSaved = viewModel::connectSavedGauge,
                    onForgetSaved = viewModel::forgetSavedGauge,
                )
            }
            SettingsPage.Display -> item {
                DisplaySection(
                    fields = fields,
                    saving = state.saving,
                    onFieldChange = viewModel::updateFields,
                    onSave = viewModel::saveDisplay,
                )
            }
            SettingsPage.Range -> item {
                RangeSection(
                    fields = fields,
                    saving = state.saving,
                    onFieldChange = viewModel::updateFields,
                    onUnitSave = viewModel::savePressureUnit,
                    onReferenceSave = viewModel::savePressureReference,
                    onSave = viewModel::saveRange,
                )
            }
            SettingsPage.DemoMode -> item {
                DemoModeSection(
                    fields = fields,
                    saving = state.saving,
                    onFieldChange = viewModel::updateFields,
                    onSave = viewModel::saveDemoMode,
                )
            }
            SettingsPage.ClockTimezone -> item {
                ClockTimezoneSection(
                    fields = fields,
                    saving = state.saving,
                    onFieldChange = viewModel::updateFields,
                    onApply = viewModel::applyTimezone,
                    onSync = viewModel::syncTime,
                    onForce = viewModel::forceClock,
                )
            }
            SettingsPage.ObdScanner -> item {
                ObdScannerSection(
                    obd = status?.obd,
                    fields = state.fields,
                    saving = state.saving,
                    onFieldChange = viewModel::updateFields,
                    onBleSave = viewModel::saveTpmsBle,
                    onSave = viewModel::saveTpms,
                    onForget = viewModel::forgetObdPeer,
                )
            }
            SettingsPage.Wifi -> item {
                var joinNetworkSsid by remember { mutableStateOf<String?>(null) }
                // Reading the phone's current SSID needs FINE location on
                // Android 8+; ask from the tap itself, like the system apps.
                val context = LocalContext.current
                val wifiPermissionLauncher = rememberLauncherForActivityResult(
                    ActivityResultContracts.RequestPermission(),
                ) { granted ->
                    if (granted) viewModel.usePhoneWifi()
                }
                joinNetworkSsid?.let { ssid ->
                    JoinNetworkDialog(
                        ssid = ssid,
                        saving = state.saving,
                        onDismiss = { joinNetworkSsid = null },
                        onJoin = { pass ->
                            viewModel.updateWifiSsid(ssid)
                            viewModel.updateWifiPassword(pass)
                            viewModel.saveWifi()
                            joinNetworkSsid = null
                        },
                    )
                }
                WifiSection(
                    networkStatus = state.networkStatus,
                    wifiNetworks = state.wifiNetworks,
                    scanningWifi = state.scanningWifi,
                    wifiSsid = state.wifiSsid,
                    wifiPassword = state.wifiPassword,
                    saving = state.saving,
                    onSsidChange = viewModel::updateWifiSsid,
                    onPasswordChange = viewModel::updateWifiPassword,
                    onScan = viewModel::scanWifi,
                    onSave = viewModel::saveWifi,
                    onDelete = viewModel::deleteSavedWifi,
                    onReconnect = viewModel::reconnectWifi,
                    onRefresh = viewModel::refreshWifi,
                    onJoinNetwork = { ssid -> joinNetworkSsid = ssid },
                    onUsePhoneWifi = {
                        if (ContextCompat.checkSelfPermission(
                                context, Manifest.permission.ACCESS_FINE_LOCATION,
                            ) == PackageManager.PERMISSION_GRANTED
                        ) {
                            viewModel.usePhoneWifi()
                        } else {
                            wifiPermissionLauncher.launch(Manifest.permission.ACCESS_FINE_LOCATION)
                        }
                    },
                )
            }
            SettingsPage.About -> item {
                AboutSection(connectedStatus, updater, container)
            }
        }
    }
    // Native M3 snackbar: floats at the bottom, auto-expires, never inserts
    // rows (the old inline "Saved" rows moved every control on the page and
    // made taps land on the wrong row mid-save).
    val snackbarHostState = remember { androidx.compose.material3.SnackbarHostState() }
    val toastText = state.error ?: state.message
    LaunchedEffect(toastText) {
        if (toastText != null) {
            snackbarHostState.showSnackbar(toastText, withDismissAction = false)
            viewModel.clearMessage()
        }
    }
    androidx.compose.material3.SnackbarHost(
        hostState = snackbarHostState,
        modifier = Modifier.align(Alignment.BottomCenter),
    )
    }
}

@Composable
private fun SettingsMenu(onNavigate: (SettingsPage) -> Unit) {
    GroupedSection {
        SettingsPage.entries.forEachIndexed { index, entry ->
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { onNavigate(entry) }
                    .padding(vertical = 12.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Icon(
                        imageVector = when (entry) {
                            SettingsPage.Connection -> Icons.Default.Wifi
                            SettingsPage.Display -> Icons.Default.Tv
                            SettingsPage.Range -> Icons.Default.SwapHoriz
                            SettingsPage.DemoMode -> Icons.Default.Palette
                            SettingsPage.ClockTimezone -> Icons.Default.Schedule
                            SettingsPage.ObdScanner -> Icons.Default.Build
                            SettingsPage.Wifi -> Icons.Default.Wifi
                            SettingsPage.About -> Icons.Default.Info
                        },
                        contentDescription = null,
                        tint = BoostColors.navBlue,
                        modifier = Modifier.size(22.dp),
                    )
                    Text(
                        text = entry.title,
                        style = BoostMetric,
                        color = MaterialTheme.colorScheme.onSurface,
                    )
                }
                Icon(
                    Icons.AutoMirrored.Filled.KeyboardArrowRight,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            if (index < SettingsPage.entries.lastIndex) {
                HorizontalDivider(color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.12f))
            }
        }
    }
}

@Composable
private fun TransportSection(
    selection: TransportSelection,
    connectionStatus: ConnectionStatus,
    reconnectAttempt: Int?,
    connectionError: String?,
    scanning: Boolean,
    scanCompleted: Boolean,
    scannedDevices: List<BleScanResult>,
    onBleSelected: (BleScanResult) -> Unit,
    onScan: () -> Unit,
    onDisconnect: () -> Unit,
    onConnectSaved: () -> Unit,
    onForgetSaved: () -> Unit,
) {
    GroupedSection {
        val peerKnown = selection.bleAddress.isNotBlank()
        val peerName = scannedDevices.firstOrNull { it.address.equals(selection.bleAddress, ignoreCase = true) }
            ?.name ?: selection.bleName.ifBlank { "BoostGauge" }
        val statusColor = if (connectionStatus == ConnectionStatus.Connected) {
            BoostColors.success
        } else {
            MaterialTheme.colorScheme.error
        }
        Text(
            text = connectionStatus.displayLabel(peerKnown, reconnectAttempt),
            style = BoostCaptionSemibold,
            color = statusColor,
            modifier = Modifier.padding(vertical = 4.dp),
        )
        if (connectionStatus == ConnectionStatus.Reconnecting && connectionError != null) {
            CaptionText("Last attempt failed · $connectionError")
        }
        if (!peerKnown) {
            CaptionText("Hold two fingers on the gauge until the QR code appears. Swipe left and turn on APP BLE.")
        }
        var permissionDenied by rememberSaveable { mutableStateOf(false) }
        val context = LocalContext.current
        val permissionLauncher = rememberLauncherForActivityResult(
            ActivityResultContracts.RequestMultiplePermissions(),
        ) { grants ->
            permissionDenied = grants.isEmpty() || !grants.values.all { it }
            if (!permissionDenied) onScan()
        }
        Button(
            onClick = {
                // Android 12 (API 31) split Bluetooth into runtime
                // permissions (scan/connect); Android 10/11 head units
                // still require ACCESS_FINE_LOCATION at runtime for BLE
                // scanning — request whichever set this OS actually uses.
                val wanted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    listOf(
                        Manifest.permission.BLUETOOTH_SCAN,
                        Manifest.permission.BLUETOOTH_CONNECT,
                    )
                } else {
                    listOf(Manifest.permission.ACCESS_FINE_LOCATION)
                }
                val missing = wanted.filter {
                    ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED
                }
                permissionDenied = false
                if (missing.isEmpty()) onScan() else permissionLauncher.launch(missing.toTypedArray())
            },
            enabled = !scanning,
            modifier = Modifier.fillMaxWidth(),
        ) {
            if (scanning) {
                CircularProgressIndicator(modifier = Modifier.padding(end = 8.dp), strokeWidth = 2.dp)
            }
            Text(if (scanning) "Scanning…" else "Scan for BoostGauge")
        }
        if (permissionDenied) {
            CaptionText(
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    "Allow Nearby devices in Android app settings to scan and connect."
                } else {
                    "Allow Location for BoostGauge and turn on Android Location to scan."
                },
            )
        }
        // Saved gauge row: shown whenever a peer is remembered AND the link is
        // not connected (incl. auto-reconnect + fresh launch). Hidden entirely
        // while connected — a Connect action against a live link is meaningless.
        when (savedRowAction(connectionStatus, peerKnown)) {
            SavedRowAction.Connected -> {
                // Live identity while connected (mirrors iOS): the gauge this
                // session is talking to, no Connect action.
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column {
                        Text(peerName, style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
                        Text(
                            selection.bleAddress,
                            style = BoostCaption,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Text(
                        text = "Connected",
                        style = BoostFootnote,
                        color = BoostColors.success,
                    )
                }
            }
            SavedRowAction.Connect -> {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column {
                        Text(peerName, style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
                        Text(
                            selection.bleAddress,
                            style = BoostCaption,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Row {
                        TextButton(onClick = onConnectSaved) {
                            Text("Connect")
                        }
                        TextButton(onClick = onForgetSaved) {
                            Text("Forget", color = MaterialTheme.colorScheme.error)
                        }
                    }
                }
                CaptionText("Saved gauge — reconnect to $peerName")
            }
            SavedRowAction.Reconnecting -> {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column {
                        Text(peerName, style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
                        Text(
                            selection.bleAddress,
                            style = BoostCaption,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    // No Connect button while the loop is retrying — the pill
                    // above carries the "Reconnecting… (attempt N)" banner.
                    Text(
                        text = "Auto-reconnecting…",
                        style = BoostFootnote,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                CaptionText("Saved gauge — $peerName")
            }
            null -> Unit
        }
        if (connectionStatus != ConnectionStatus.Disconnected) {
            TextButton(
                onClick = onDisconnect,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text("Disconnect")
            }
        }
        // "No gauge found" is ONLY the empty result of a user-initiated scan —
        // never while a peer is remembered (it would contradict the saved row).
        if (scanCompleted && !scanning && !permissionDenied && scannedDevices.isEmpty() && !peerKnown) {
            Text(
                text = "No gauge found. Disconnect any other phone or tablet using the gauge and scan again." +
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) " Check that Android Location is on." else "",
                style = BoostFootnote,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(vertical = 2.dp),
            )
        }
        // The saved gauge is already shown as the dedicated Saved row — don't
        // repeat it in the scan list (same hardware would appear twice).
        scannedDevices.filterNot { it.address.equals(selection.bleAddress, ignoreCase = true) }.forEach { device ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column {
                    Text(device.name, style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
                    Text(
                        device.address,
                        style = BoostCaption,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                TextButton(onClick = { onBleSelected(device) }) {
                    Text("Connect")
                }
            }
        }
    }
}

/** Round-8 saved-row visibility rule (see PARITY.md): the row is visible
 *  whenever a peer is remembered AND the link is not connected, and is hidden
 *  entirely while connected. Returns the action area to render, or null. */
internal enum class SavedRowAction { Connected, Connect, Reconnecting }

internal fun savedRowAction(connectionStatus: ConnectionStatus, peerKnown: Boolean): SavedRowAction? = when {
    !peerKnown -> null
    connectionStatus == ConnectionStatus.Connected -> SavedRowAction.Connected
    connectionStatus == ConnectionStatus.Disconnected -> SavedRowAction.Connect
    else -> SavedRowAction.Reconnecting
}

@Composable
private fun DisplaySection(
    fields: SettingsViewModel.FieldState,
    saving: Boolean,
    onFieldChange: ((SettingsViewModel.FieldState) -> SettingsViewModel.FieldState) -> Unit,
    onSave: () -> Unit,
) {
    androidx.compose.foundation.layout.Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        GroupedSection(title = "Brightness") {
            StepperRow(
                label = "Brightness high",
                value = fields.brightnessHigh,
                suffix = "%",
                min = 1,
                max = 100,
                enabled = !saving,
            ) { value ->
                onFieldChange { it.copy(brightnessHigh = value.toString()) }
            }
            StepperRow(
                label = "Brightness low",
                value = fields.brightnessLow,
                suffix = "%",
                min = 1,
                max = 100,
                enabled = !saving,
            ) { value ->
                onFieldChange { it.copy(brightnessLow = value.toString()) }
            }
        }
        GroupedSection(title = "Dim schedule") {
            ToggleRow("Dim schedule", fields.dimEnabled, enabled = !saving) { enabled ->
                onFieldChange { it.copy(dimEnabled = enabled) }
            }
            if (fields.dimEnabled) {
                TimeFieldRow(
                    label = "Start",
                    value = fields.dimStart,
                    enabled = !saving,
                ) { value ->
                    onFieldChange { it.copy(dimStart = value.toString()) }
                }
                TimeFieldRow(
                    label = "End",
                    value = fields.dimEnd,
                    enabled = !saving,
                ) { value ->
                    onFieldChange { it.copy(dimEnd = value.toString()) }
                }
            }
        }
        GroupedSection(title = "Panel") {
            var rotationExpanded by remember { mutableStateOf(false) }
            androidx.compose.material3.Surface(
                onClick = { rotationExpanded = true },
                enabled = !saving,
                shape = RoundedCornerShape(10.dp),
                color = MaterialTheme.colorScheme.surfaceContainerHighest,
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "Rotation",
                        style = BoostMetric,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = "${fields.rotation}°",
                            style = BoostMetricValue,
                            color = MaterialTheme.colorScheme.onSurface,
                        )
                        Icon(
                            Icons.Filled.ArrowDropDown,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
            DropdownMenu(expanded = rotationExpanded, onDismissRequest = { rotationExpanded = false }) {
                listOf(0, 90, 180, 270).forEach { value ->
                    DropdownMenuItem(
                        text = { Text("$value°") },
                        onClick = {
                            rotationExpanded = false
                            onFieldChange { it.copy(rotation = value) }
                        },
                    )
                }
            }
            ToggleRow("Region double-buffer", fields.regionDBuf, enabled = !saving) { value ->
                onFieldChange { it.copy(regionDBuf = value) }
            }
            ToggleRow("TE sync", fields.teSync, enabled = !saving) { value ->
                onFieldChange { it.copy(teSync = value) }
            }
            ToggleRow("TE scanline", fields.teScanline, enabled = !saving) { value ->
                onFieldChange { it.copy(teScanline = value) }
            }
            ToggleRow("Pixel shift", fields.pixelShift, enabled = !saving) { value ->
                onFieldChange { it.copy(pixelShift = value) }
            }
            if (fields.pixelShift) {
                StepperRow(
                    label = "Pixel shift interval",
                    value = fields.pixelShiftSec,
                    suffix = "s",
                    min = 30,
                    max = 3600,
                    step = 30,
                    enabled = !saving,
                ) { value ->
                    onFieldChange { it.copy(pixelShiftSec = value.toString()) }
                }
            }
        }
        Button(
            onClick = onSave,
            enabled = !saving,
            modifier = Modifier.fillMaxWidth(),
        ) {
            Text("Save display settings")
        }
    }
}

/**
 * Unit-picker choice label: the contract's `PSI / bar / kPa`. `PSI` is the
 * panel's unit mark, distinct from the lowercase readout [PressureUnit.suffix]
 * that keeps the psi default byte-identical to the pre-units build.
 */
private val PressureUnit.choiceLabel: String
    get() = if (this == PressureUnit.PSI) "PSI" else wire

/**
 * Labelled single-choice dropdown shared by the Range page's control rows
 * (Pressure unit, Reference): same control type and styling for both.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun <T> SettingsDropdownRow(
    label: String,
    selected: T,
    options: List<T>,
    optionLabel: (T) -> String,
    enabled: Boolean,
    onSelect: (T) -> Unit,
) {
    var expanded by remember { mutableStateOf(false) }
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
        ExposedDropdownMenuBox(
            expanded = expanded,
            onExpandedChange = { expanded = it },
        ) {
            Surface(
                onClick = { expanded = true },
                enabled = enabled,
                modifier = Modifier.menuAnchor(MenuAnchorType.PrimaryNotEditable),
                shape = RoundedCornerShape(8.dp),
                color = MaterialTheme.colorScheme.surfaceContainerHighest,
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Text(
                        text = optionLabel(selected),
                        style = BoostSubheadline,
                        color = if (enabled) {
                            MaterialTheme.colorScheme.primary
                        } else {
                            MaterialTheme.colorScheme.onSurfaceVariant
                        },
                    )
                    ExposedDropdownMenuDefaults.TrailingIcon(expanded = expanded)
                }
            }
            ExposedDropdownMenu(
                expanded = expanded,
                onDismissRequest = { expanded = false },
            ) {
                options.forEach { option ->
                    DropdownMenuItem(
                        text = { Text(optionLabel(option)) },
                        onClick = {
                            expanded = false
                            // Saves immediately; the echoed payload sets the field.
                            if (option != selected) onSelect(option)
                        },
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun RangeSection(
    fields: SettingsViewModel.FieldState,
    saving: Boolean,
    onFieldChange: ((SettingsViewModel.FieldState) -> SettingsViewModel.FieldState) -> Unit,
    onUnitSave: (PressureUnit) -> Unit,
    onReferenceSave: (Boolean) -> Unit,
    onSave: () -> Unit,
) {
    GroupedSection {
        SettingsDropdownRow(
            label = "Pressure unit",
            selected = fields.pressureUnit,
            options = PressureUnit.entries,
            optionLabel = { it.choiceLabel },
            enabled = !saving,
            onSelect = onUnitSave,
        )
        SettingsDropdownRow(
            label = "Pressure reference",
            selected = fields.pressureAbsolute,
            options = listOf(false, true),
            optionLabel = { if (it) "Absolute" else "Relative" },
            enabled = !saving,
            onSelect = onReferenceSave,
        )
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            NumberField("psiMin", fields.psiMin, Modifier.weight(1f)) { value ->
                onFieldChange { it.copy(psiMin = value) }
            }
            NumberField("psiMax", fields.psiMax, Modifier.weight(1f)) { value ->
                onFieldChange { it.copy(psiMax = value) }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            NumberField("psiOverboost", fields.psiOverboost, Modifier.weight(1f)) { value ->
                onFieldChange { it.copy(psiOverboost = value) }
            }
            NumberField("zeroAngle", fields.zeroAngle, Modifier.weight(1f)) { value ->
                onFieldChange { it.copy(zeroAngle = value) }
            }
        }
        Button(
            onClick = onSave,
            enabled = !saving,
            modifier = Modifier.fillMaxWidth(),
        ) {
            Text("Save")
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DemoModeSection(
    fields: SettingsViewModel.FieldState,
    saving: Boolean,
    onFieldChange: ((SettingsViewModel.FieldState) -> SettingsViewModel.FieldState) -> Unit,
    onSave: () -> Unit,
) {
    GroupedSection {
        ToggleRow("Demo mode", fields.demoMode, enabled = !saving) { value ->
            onFieldChange { it.copy(demoMode = value) }
        }
        var waveformExpanded by remember { mutableStateOf(false) }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text("Demo waveform", style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
            ExposedDropdownMenuBox(
                expanded = waveformExpanded,
                onExpandedChange = { waveformExpanded = it },
            ) {
                Surface(
                    onClick = { waveformExpanded = true },
                    enabled = !saving && fields.demoMode,
                    modifier = Modifier.menuAnchor(MenuAnchorType.PrimaryNotEditable),
                    shape = RoundedCornerShape(8.dp),
                    color = MaterialTheme.colorScheme.surfaceContainerHighest,
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(
                            text = if (fields.demoFastSweep) "Linear sweep" else "Organic swell",
                            style = BoostSubheadline,
                            color = if (fields.demoMode && !saving) {
                                MaterialTheme.colorScheme.primary
                            } else {
                                MaterialTheme.colorScheme.onSurfaceVariant
                            },
                        )
                        ExposedDropdownMenuDefaults.TrailingIcon(expanded = waveformExpanded)
                    }
                }
                ExposedDropdownMenu(
                    expanded = waveformExpanded,
                    onDismissRequest = { waveformExpanded = false },
                ) {
                    DropdownMenuItem(
                        text = { Text("Organic swell") },
                        onClick = {
                            waveformExpanded = false
                            onFieldChange { it.copy(demoFastSweep = false) }
                        },
                    )
                    DropdownMenuItem(
                        text = { Text("Linear sweep") },
                        onClick = {
                            waveformExpanded = false
                            onFieldChange { it.copy(demoFastSweep = true) }
                        },
                    )
                }
            }
        }
        Button(
            onClick = onSave,
            enabled = !saving,
            modifier = Modifier.fillMaxWidth(),
        ) {
            Text("Save demo settings")
        }
    }
}

@Composable
private fun ClockTimezoneSection(
    fields: SettingsViewModel.FieldState,
    saving: Boolean,
    onFieldChange: ((SettingsViewModel.FieldState) -> SettingsViewModel.FieldState) -> Unit,
    onApply: (Int, String) -> Unit,
    onSync: () -> Unit,
    onForce: () -> Unit,
) {
    var confirmForce by remember { mutableStateOf(false) }
    GroupedSection {
        val currentPosix = fields.timezoneTz
        val matched = Timezones.curated.firstOrNull { it.posix == currentPosix }
        var customPicked by rememberSaveable { mutableStateOf(false) }
        val isCustom = customPicked || (matched == null && currentPosix.isNotEmpty())
        val selectedLabel = when {
            isCustom -> "Custom"
            matched != null -> matched.label
            else -> "UTC"
        }
        var expanded by remember { mutableStateOf(false) }
        Surface(
            onClick = { expanded = true },
            enabled = !saving,
            color = Color.Transparent,
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = 12.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "Timezone",
                    style = BoostMetric,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Row(
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = selectedLabel,
                        style = BoostMetricValue,
                        color = MaterialTheme.colorScheme.onSurface,
                    )
                    Icon(
                        Icons.Filled.ArrowDropDown,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
        HorizontalDivider(color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f))
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            Timezones.curated.forEach { entry ->
                DropdownMenuItem(
                    text = { Text(entry.label) },
                    onClick = {
                        expanded = false
                        customPicked = false
                        onApply(entry.offsetMinutes, entry.posix)
                    },
                )
            }
            DropdownMenuItem(
                text = { Text("Custom") },
                onClick = {
                    expanded = false
                    customPicked = true
                },
            )
        }
        if (isCustom) {
            OutlinedTextField(
                value = currentPosix,
                onValueChange = { value ->
                    onFieldChange { it.copy(timezoneTz = value) }
                },
                label = { Text("POSIX TZ string") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            TextButton(
                onClick = { onApply(fields.timezoneOffsetMinutes, fields.timezoneTz) },
                enabled = !saving && fields.timezoneTz.isNotBlank(),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text("Apply custom timezone")
            }
        }
        Button(
            onClick = onSync,
            enabled = !saving,
            modifier = Modifier.fillMaxWidth(),
        ) {
            if (saving) {
                CircularProgressIndicator(
                    strokeWidth = 2.dp,
                    modifier = Modifier.size(18.dp),
                    color = MaterialTheme.colorScheme.onPrimary,
                )
            } else {
                Text(
                    text = "Sync timezone to gauge",
                    maxLines = 1,
                    softWrap = false,
                )
            }
        }
        OutlinedButton(
            onClick = { confirmForce = true },
            enabled = !saving,
            modifier = Modifier.fillMaxWidth(),
            colors = ButtonDefaults.outlinedButtonColors(
                contentColor = MaterialTheme.colorScheme.error,
            ),
        ) {
            Text("Force clock")
        }
    }
    if (confirmForce) {
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { confirmForce = false },
            title = { Text("Force gauge clock?") },
            text = {
                Text(
                    "This overwrites the gauge's clock and RTC with this phone's time, " +
                        "even if the gauge's RTC disagrees by more than 5 minutes. " +
                        "Only continue if this phone's clock is correct — the gauge's " +
                        "RTC is normally the authority.",
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirmForce = false
                        onForce()
                    },
                    enabled = !saving,
                ) {
                    Text("Force clock", color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmForce = false }) { Text("Cancel") }
            },
        )
    }
}

@Composable
private fun ObdScannerSection(
    obd: Obd?,
    fields: SettingsViewModel.FieldState,
    saving: Boolean,
    onFieldChange: ((SettingsViewModel.FieldState) -> SettingsViewModel.FieldState) -> Unit,
    onBleSave: () -> Unit,
    onSave: () -> Unit,
    onForget: () -> Unit,
) {
    GroupedSection(title = "TPMS") {
        ToggleRow("BLE link", fields.tpmsBle, enabled = !saving) { value ->
            onFieldChange { it.copy(tpmsBle = value) }
            onBleSave()
        }
        NumberField("Low pressure (${fields.pressureUnit.suffix})", fields.lowPsi) { value ->
            onFieldChange { it.copy(lowPsi = value) }
        }
        NumberField("Stale after (ms)", fields.staleAfterMs) { value ->
            onFieldChange { it.copy(staleAfterMs = value) }
        }
        Button(
            onClick = onSave,
            enabled = !saving,
            modifier = Modifier.fillMaxWidth(),
        ) {
            Text("Save")
        }
        CaptionText("Connects the gauge to the ELM327 adapter in the car's OBD port for live tire pressures.")
    }
    GroupedSection(title = "OBD2 link") {
        val pillColor = when (obd?.state ?: 0) {
            3 -> BoostColors.success
            1, 2 -> BoostColors.navBlue
            else -> if ((obd?.lastError ?: 0L) != 0L) BoostColors.warning else MaterialTheme.colorScheme.onSurfaceVariant
        }
        Pill(
            text = obdPillLabel(obd),
            containerColor = pillColor.copy(alpha = 0.16f),
            textColor = pillColor,
            modifier = Modifier.padding(vertical = 4.dp),
        )
        MetricRow(label = "Peer", value = obdPeerLine(obd))
        Button(
            onClick = onForget,
            enabled = !saving,
            modifier = Modifier.fillMaxWidth(),
        ) {
            if (saving) {
                CircularProgressIndicator(
                    strokeWidth = 2.dp,
                    modifier = Modifier.size(18.dp),
                    color = MaterialTheme.colorScheme.onPrimary,
                )
            } else {
                Text("Forget")
            }
        }
        CaptionText("Gauge → OBD2 dongle link. Gauge auto-scans when the TPMS BLE link is on.")
    }
}

/** Live OBD state pill text, from `/state.obd` (state 1 scanning, 2 connecting,
 *  3 ready; 0 disabled / 4 disconnected idle). */
internal fun obdPillLabel(obd: Obd?): String {
    val state = obd?.state ?: 0
    val label = when (state) {
        1 -> "Scanning"
        2 -> {
            val name = obd?.peer?.ifBlank { obd?.peerAddr } ?: ""
            "Connecting to ${name.ifBlank { "adapter" }}"
        }
        3 -> "Connected"
        else -> "Idle"
    }
    val error = obd?.lastError ?: 0L
    return if (label == "Idle" && error != 0L) "Idle · error $error" else label
}

/** Peer row value: name + address, em dash when none. */
internal fun obdPeerLine(obd: Obd?): String {
    if (obd == null) return "—"
    val name = obd.peer.ifBlank { "—" }
    val addr = obd.peerAddr.ifBlank { "—" }
    return if (name == "—" && addr == "—") "—" else "$name · $addr"
}

@Composable
private fun NumberField(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
    onValueChange: (String) -> Unit,
) {
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        singleLine = true,
        modifier = modifier.fillMaxWidth(),
    )
}

@Composable
private fun StepperRow(
    label: String,
    value: String,
    suffix: String = "",
    min: Int,
    max: Int,
    step: Int = 1,
    enabled: Boolean = true,
    display: (Int) -> String = { it.toString() },
    onValueChange: (Int) -> Unit,
) {
    val current = value.toIntOrNull()?.coerceIn(min, max) ?: min
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
        Row(verticalAlignment = Alignment.CenterVertically) {
            TextButton(enabled = enabled && current > min, onClick = { onValueChange((current - step).coerceAtLeast(min)) }) {
                Text("-")
            }
            Text("${display(current)}$suffix", style = BoostMetricValue, color = MaterialTheme.colorScheme.onSurface)
            TextButton(enabled = enabled && current < max, onClick = { onValueChange((current + step).coerceAtMost(max)) }) {
                Text("+")
            }
        }
    }
}

@Composable
private fun ToggleRow(
    label: String,
    checked: Boolean,
    enabled: Boolean = true,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
        Switch(checked = checked, enabled = enabled, onCheckedChange = onCheckedChange)
    }
}


@Composable
private fun WifiSection(
    networkStatus: com.boostgauge.app.data.api.NetworkStatus?,
    wifiNetworks: List<com.boostgauge.app.data.api.WifiNetwork>,
    scanningWifi: Boolean,
    wifiSsid: String,
    wifiPassword: String,
    saving: Boolean,
    onSsidChange: (String) -> Unit,
    onPasswordChange: (String) -> Unit,
    onScan: () -> Unit,
    onSave: () -> Unit,
    onDelete: (String) -> Unit,
    onReconnect: () -> Unit,
    onRefresh: () -> Unit,
    onJoinNetwork: (String) -> Unit,
    onUsePhoneWifi: () -> Unit,
) {
    androidx.compose.foundation.layout.Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        GroupedSection(title = "Status") {
            if (networkStatus == null) {
                Text("Wi-Fi status unavailable", style = BoostFootnote, color = MaterialTheme.colorScheme.onSurfaceVariant)
            } else {
                MetricRow(label = "Mode", value = networkStatus.mode)
                MetricRow(label = "STA", value = if (networkStatus.staConnected) "Connected" else "Not connected")
                if (networkStatus.staSsid.isNotBlank()) MetricRow(label = "SSID", value = networkStatus.staSsid)
                if (networkStatus.staIp.isNotBlank()) MetricRow(label = "IP", value = networkStatus.staIp)
                if (networkStatus.rssi != 0) MetricRow(label = "RSSI", value = "${networkStatus.rssi} dBm")
                MetricRow(label = "AP", value = networkStatus.apSsid.ifBlank { "—" })
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = androidx.compose.ui.Modifier.fillMaxWidth()) {
                Button(onClick = onRefresh, enabled = !saving, modifier = androidx.compose.ui.Modifier.weight(1f)) { Text("Refresh") }
                Button(onClick = onReconnect, enabled = !saving && (networkStatus?.staEnabled == true), modifier = androidx.compose.ui.Modifier.weight(1f)) { Text("Reconnect") }
            }
        }
        GroupedSection(title = "Saved networks") {
            if (networkStatus?.saved.isNullOrEmpty()) {
                Text("No saved networks", style = BoostFootnote, color = MaterialTheme.colorScheme.onSurfaceVariant)
            } else {
                networkStatus?.saved?.forEach { item ->
                    Row(
                        modifier = androidx.compose.ui.Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(item.ssid, style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
                        TextButton(onClick = { onDelete(item.ssid) }, enabled = !saving) { Text("Delete") }
                    }
                }
            }
        }
        GroupedSection(title = "Networks") {
            Button(onClick = onScan, enabled = !scanningWifi, modifier = androidx.compose.ui.Modifier.fillMaxWidth()) {
                if (scanningWifi) CircularProgressIndicator(modifier = androidx.compose.ui.Modifier.padding(end = 8.dp), strokeWidth = 2.dp)
                Text(if (scanningWifi) "Scanning…" else "Scan networks")
            }
            Button(onClick = onUsePhoneWifi, enabled = !saving, modifier = androidx.compose.ui.Modifier.fillMaxWidth()) {
                Text("Use this phone's network")
            }
            CaptionText("Sends the Wi-Fi this phone is on to the gauge - it joins itself; no password needed.")
            wifiNetworks.forEach { net ->
                Row(
                    modifier = androidx.compose.ui.Modifier
                        .fillMaxWidth()
                        .clickable { onJoinNetwork(net.ssid) }
                        .padding(vertical = 12.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    androidx.compose.foundation.layout.Column {
                        Text(net.ssid, style = BoostMetric, color = MaterialTheme.colorScheme.onSurface)
                        Text("${net.rssi} dBm", style = BoostCaption, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
        GroupedSection(title = "Manual") {
            OutlinedTextField(
                value = wifiSsid,
                onValueChange = onSsidChange,
                label = { Text("SSID") },
                singleLine = true,
                modifier = androidx.compose.ui.Modifier.fillMaxWidth(),
            )
            OutlinedTextField(
                value = wifiPassword,
                onValueChange = onPasswordChange,
                label = { Text("Password") },
                singleLine = true,
                modifier = androidx.compose.ui.Modifier.fillMaxWidth(),
            )
            Button(onClick = onSave, enabled = !saving && wifiSsid.trim().isNotBlank(), modifier = androidx.compose.ui.Modifier.fillMaxWidth()) {
                Text("Save")
            }
            CaptionText("Saves to the gauge and joins immediately. SoftAP stays up as fallback.")
        }
    }
}


@Composable
private fun AboutSection(
    status: com.boostgauge.app.data.api.Status?,
    updater: FirmwareViewModel,
    container: AppContainer,
) {
    val update by updater.state.collectAsState()
    val context = LocalContext.current
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) updater.selectFile(context.contentResolver, uri)
    }
    val local = update.local
    val connectedVersion = status?.firmwareVersion?.takeIf { it.isNotBlank() }
    val downgrade = local?.let { file ->
        connectedVersion?.let { localDowngrade(file.tag, it) }
    }
    var confirmLocal by remember(local, connectedVersion) { mutableStateOf(false) }
    if (confirmLocal && local != null && connectedVersion != null) {
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { confirmLocal = false },
            title = {
                Text(if (sameFirmwareVersion(local.tag, connectedVersion)) "Reinstall firmware?" else "Install firmware file?")
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("${local.name} · ${local.tag} · ${local.image.bytes.size} bytes")
                    Text("Install only firmware from a source you trust. This file has not been verified against a published release.")
                    when (downgrade) {
                        true -> Text("Downgrading from $connectedVersion to ${local.tag} may remove Bluetooth updates. Future updates may require Wi-Fi or USB.")
                        null -> Text("Cannot determine version order for $connectedVersion and ${local.tag}. Installing this file may remove Bluetooth updates. Future updates may require Wi-Fi or USB.")
                        false -> Unit
                    }
                    Text("Park first. Wi-Fi and OBD pause during installation.")
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    confirmLocal = false
                    updater.install(container, local, connectedVersion)
                }, enabled = !update.busy) { Text("Install via Bluetooth") }
            },
            dismissButton = { TextButton(onClick = { confirmLocal = false }) { Text("Cancel") } },
        )
    }
    val appVersion = try {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        "${info.versionName} (${info.longVersionCode})"
    } catch (_: Exception) {
        "unknown"
    }
    val firmware = status?.firmwareVersion?.takeIf { it.isNotBlank() } ?: "Not connected"
    Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
        GroupedSection(title = "App") {
            Row(
                modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("Version", style = BoostMetric, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(appVersion, style = BoostMetricValue, color = MaterialTheme.colorScheme.onSurface)
            }
        }
        GroupedSection(title = "Gauge") {
            Row(
                modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("Firmware", style = BoostMetric, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(firmware, style = BoostMetricValue, color = MaterialTheme.colorScheme.onSurface)
            }
            update.release?.takeIf { local == null }?.let { release ->
                val newer = status?.let { runCatching { newerRelease(release.tag, firmware) }.getOrNull() }
                Text(when (newer) {
                    true -> "Available on GitHub · ${release.tag}"
                    false -> "Up to date · latest release ${release.tag}"
                    null -> "GitHub · ${release.tag} · Connect a gauge with a known version to install."
                })
                if (newer != false) {
                    if (update.downloaded) {
                        Text("Park first. Wi-Fi and OBD pause during installation.", style = BoostFootnote)
                        Button(onClick = { updater.install(container) }, enabled = !update.busy && newer == true) {
                            Text("Install via Bluetooth")
                        }
                    } else {
                        Button(onClick = updater::download, enabled = !update.busy) {
                            Text("Download ${release.tag} · ${release.size / 1000} KB")
                        }
                    }
                }
            }
            if (local == null) {
                TextButton(onClick = { updater.checkLatest(connectedVersion) }, enabled = !update.busy) {
                    Text("Check for updates")
                }
            }
            TextButton(onClick = { picker.launch(arrayOf("*/*")) }, enabled = !update.installing && !update.readingFile) {
                Text("Choose firmware file…")
            }
            local?.let { file ->
                Text("${file.name} · ${file.tag} · ${file.image.bytes.size} bytes")
                if (connectedVersion == null) Text("Connect a gauge with a known version to install.", style = BoostFootnote)
                Button(onClick = { confirmLocal = true }, enabled = !update.busy && connectedVersion != null) {
                    Text("Install via Bluetooth")
                }
                TextButton(onClick = updater::clearFile, enabled = !update.busy) { Text("Clear firmware file") }
            }
            if (update.message.isNotEmpty()) Text(update.message, style = BoostFootnote)
        }
    }
}


@Composable
private fun JoinNetworkDialog(
    ssid: String,
    saving: Boolean,
    onDismiss: () -> Unit,
    onJoin: (String) -> Unit,
) {
    var password by remember { mutableStateOf("") }
    androidx.compose.material3.AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Join \$ssid") },
        text = {
            OutlinedTextField(
                value = password,
                onValueChange = { password = it },
                label = { Text("Password") },
                singleLine = true,
                modifier = androidx.compose.ui.Modifier.fillMaxWidth(),
            )
        },
        confirmButton = {
            TextButton(onClick = { onJoin(password) }, enabled = !saving) { Text("Join") }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Cancel") }
        },
    )
}


@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun TimeFieldRow(
    label: String,
    value: String,
    enabled: Boolean,
    onValueChange: (Int) -> Unit,
) {
    val minutes = value.toIntOrNull()?.coerceIn(0, 24 * 60 - 1) ?: 0
    var showPicker by remember { mutableStateOf(false) }
    if (showPicker) {
        val state = androidx.compose.material3.rememberTimePickerState(
            initialHour = minutes / 60,
            initialMinute = minutes % 60,
            is24Hour = true,
        )
        androidx.compose.ui.window.Dialog(onDismissRequest = { showPicker = false }) {
            androidx.compose.material3.Surface(
                shape = RoundedCornerShape(20.dp),
                color = MaterialTheme.colorScheme.surfaceContainerHigh,
                tonalElevation = 4.dp,
            ) {
                androidx.compose.foundation.layout.Column(
                    modifier = Modifier.padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    androidx.compose.material3.TimePicker(state = state)
                    Row(
                        modifier = Modifier.align(Alignment.End),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        androidx.compose.material3.TextButton(onClick = { showPicker = false }) {
                            Text("Cancel")
                        }
                        androidx.compose.material3.Button(onClick = {
                            onValueChange(state.hour * 60 + state.minute)
                            showPicker = false
                        }) {
                            Text("OK")
                        }
                    }
                }
            }
        }
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(enabled = enabled) { showPicker = true }
            .padding(vertical = 10.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = BoostMetric, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(
            "%02d:%02d".format(minutes / 60, minutes % 60),
            style = BoostMetricValue,
            color = MaterialTheme.colorScheme.onSurface,
        )
    }
}
