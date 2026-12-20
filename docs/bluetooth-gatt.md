# Boost Gauge Bluetooth GATT — normative contract

This document is the authoritative GATT specification for the Bluetooth
companion app. Implementors are the firmware (`main/boost_app_ble.c`), the iOS
app (CoreBluetooth), the Android app, and the `tools/ble_gauge_sim` peripheral
simulator; all four MUST agree with this file byte-for-byte. Background and
scope decisions are in
[plans/2026-08-23-bluetooth-companion-app.md](plans/2026-08-23-bluetooth-companion-app.md).
Breaking changes to anything here bump `"api"` in the Device info
characteristic; additive changes do not.

## Service

| Field | Value |
|---|---|
| Service UUID | `b6a00000-0000-4000-8000-00000000b6a0` |
| Name | `BoostGauge` |
| Availability | Only while the `appBle` toggle is on (persisted like `tpmsBle`, default **OFF**; a fresh boot never advertises) |

All characteristic UUIDs share the base `-0000-4000-8000-00000000b6a0`.

## Characteristics

| Characteristic | UUID | Properties | Security |
|---|---|---|---|
| Control | `b6a00001-0000-4000-8000-00000000b6a0` | Write (with response), Notify | **Encrypted** |
| Status | `b6a00002-0000-4000-8000-00000000b6a0` | Read | Plaintext |
| Log | `b6a00003-0000-4000-8000-00000000b6a0` | Read (offset long-reads) | **Encrypted** |
| Device info | `b6a00004-0000-4000-8000-00000000b6a0` | Read | Plaintext |
| Firmware update (optional) | `b6a00005-0000-4000-8000-00000000b6a0` | Write without response, Notify | Encrypted, bonded, active companion |

### Firmware update

Discover support by characteristic presence. The simulator and older releases omit it.
This supersedes the Wi-Fi-only decision in the original companion plan. Subscribe
before writing. All integers are unsigned little-endian 32-bit values. Each opcode
and reply type is one byte. Write lengths include the opcode.

| Write | Payload after opcode | Gauge action |
|---|---|---|
| 1 BEGIN | Image length, 32 raw SHA-256 bytes | Require a fresh two-finger tap within 15 s. Pause Wi-Fi and OBD, open inactive slot, ACK 0. |
| 2 DATA | Offset, payload | Require next exact offset. V1 writes raw data and ACKs each 8192-byte boundary and EOF. V2 uses this opcode only for nonterminal fragments. |
| 5 BEGIN_V2 | Same as BEGIN | Use the same consent and inactive slot checks, then accept independent encoded blocks. |
| 6 DEFLATE_LAST | Offset, payload | Complete a v2 raw DEFLATE block. |
| 7 RAW_LAST | Offset, payload | Complete a v2 uncompressed block. |
| 8 BEGIN_DELTA | BEGIN_V2 payload followed by 32 raw source SHA-256 bytes | Require an exact running image match before consent. |
| 9 DELTA_LAST | Offset, payload | Complete an encoded difference block in a delta session. |
| 3 END | Empty | Require EOF and matching SHA-256. Validate with ESP-IDF, select slot, report success and restart. |
| 4 ABORT | Empty | Cancel before commit and restore radios. |

Each notification is five bytes. Type 0 carries the next expected offset,
type 1 the final size, type 2 an ESP error code. Cap writes at the smaller
of 244 bytes and the negotiated ATT payload. BEGIN needs at least 37 bytes.
Split DATA at window boundaries and wait for each ACK before proceeding.
Wait up to 30 s for initial approval and 20 s per subsequent reply. The
gauge aborts on disconnect, malformed data, queue overflow or 30 s idle.
Retry from byte zero. After END, verify the running version after reconnection
before reporting installation. Keep normal Control polling suspended during OTA.

#### Negotiated compression and pipelining

Read Device info on the current connection before installing. Only select
BEGIN_V2 when numeric `ota` equals 2 and the effective characteristic write
capacity is at least 137 bytes. Otherwise send BEGIN. Old apps can still
use BEGIN. The transfer mode stays fixed until completion or abort.

Use independent 8192-byte original blocks, shortening only the final block.
Encode each as RFC 1951 DEFLATE without a wrapper or dictionary. Send raw
if compression would not shorten it. Use full-size writes except at block
end. Each offset is the uncompressed block base plus bytes already sent
within that encoded block. Use 6 or 7 instead of 2 for the final fragment
of each block, including single-fragment blocks. Require exact input
consumption and decoded length. The length, digest, ACKs, and progress all
refer to the original image.

An intermediate v2 ACK grants credit for one more block after decoding,
before flash completes. At 132 payload bytes per write a raw block needs
at most 63 entries in the 64-packet queue. EOF is acknowledged only after
the final write succeeds. An error invalidates all outstanding credit.
END still requires whole-image SHA-256 and ESP-IDF validation before boot
selection. Only SUCCESS indicates commit.

After consent the gauge requests a 15 ms interval, zero latency, 251-byte
data length and 2M PHY. Capture GAP update events and the serial `ble_ota`
summary on a real device. Flash time includes hashing and sector erasure
and may overlap reception. Compare the same image, phone and distance in
both modes. Run `python3 tools/bench_ble_ota.py PATH_TO_BIN` for an offline
byte and packet count estimate using host zlib.

#### Phone-generated deltas

A delta session requires v2, numeric `delta: 1`, and a fresh `sha256` from
the same gauge. The driver hashes the exact running application length
including the ESP validation trailer and excluding unused slot bytes. It
caches that identity until reboot. Failure to identify the source leaves
v2 available. The phone rechecks the identity before sending BEGIN_DELTA.
The gauge independently checks the source field before opening the writer.

Partition the **target** at the same 8192-byte boundaries as v2. For each
block the phone may find a matching region at a different offset in the
source. XOR the target with that equal-length source region and compress
the mask as an independent raw DEFLATE stream. Prefix the stream with the
four-byte little-endian source offset. Use the result only if the entire
encoded block is smaller than the best full representation. Send it using
DATA fragments followed by DELTA_LAST. Fragment offsets count the prefix
as part of the encoded block. The source offset appears only once.
DEFLATE_LAST and RAW_LAST remain valid within the same transfer.

Inflate exactly one target block of mask bytes. Reject trailing input,
references beyond the actual running image, and delta fragments outside
a delta session. XOR the mask with the running partition bytes and pass
the result to the ordinary inactive-slot writer. All credits, validation,
cancellation and reboot rules remain those of v2. Never retry a failed
commit automatically. Determine compatibility before transfer.

### Control

Requests are written with-write-response as one JSON envelope, ≤ 480 bytes
logical payload:

```json
{"id": <u32>, "path": "<string>", "method": "GET|PUT|POST", "body": {...}}
```

- `id` — client-chosen unsigned integer, echoed verbatim in the response. The
  client uses it to correlate responses. **One request in flight per
  connection**: do not write a new request until the response for the previous
  `id` arrives (or a client-side timeout elapses).
- `path` — the `/api/v1/...` URI of the existing HTTP control plane
  (`boost_web.c`), e.g. `/api/v1/config`.
- `method` — `GET`, `PUT`, or `POST`. `DELETE` is not part of the envelope.
- `body` — JSON object; empty/absent for simple GETs.
- Serialization: the firmware processes control requests serially per
  connection and dispatches to the **same setters** the HTTP handlers use
  (`boost_theme_*`, `boost_model_set_time`, `boost_tpms_set_config`,
  `boost_sensors_*`, page/restart). There is no second API implementation.

Responses arrive as notifications, one JSON envelope ≤ 480 bytes logical
payload:

```json
{"id": <u32>, "status": <int>, "body": {...}}
```

- `status` — the HTTP status code the shared handler path produces (200, 400,
  409, …). It is an envelope field, not an ATT protocol error.
- Oversize rule: a request larger than 480 bytes, or any request whose response
  body would exceed 480 bytes, is answered with:

  ```json
  {"id": <u32>, "status": 413, "body": {"error": "too_large"}}
  ```

  Clients should use the Log characteristic or the LAN HTTP path instead of
  requesting oversized data over Control.
- `GET /state` is the compact Control snapshot (`psi`, `peakPsi`, `zone`,
  `demo`, `brightness`, `uptimeMs`, `activeThemeId`, `activePage`, and
  `transport`) so it remains within the envelope. Read Status for the complete
  state shape.

### Status

Readable on demand; the payload is the full `/state` shape (identical to HTTP,
built by `boost_json.c`). Companion apps poll Control `GET /state` for live
state instead: the Status characteristic's 1 Hz notify broadcast was removed
2026-08-28 because no client subscribed to it (the full-state push is ~5 ATT
fragments/second and hardware-verified to starve raw reads on the shared
link). This is deliberately **not** the 62.5 Hz WebSocket telemetry
(WebSocket remains browser-only), and nothing here is a demand or throttle
change to the 16 ms gauge path.

### Log

Read-only, **encrypted**. The characteristic is a logical value served in
windows: the client reads at any byte offset (Read Blob); each read returns up
to `ATT_MTU − 1` bytes and the client advances the offset by the bytes
received. A read at an offset beyond the end returns zero bytes (short read),
which ends the transfer. The value is a snapshot of the current ring at read
time.

Format:

```text
BGL1
t_ms,psi,peak_psi,zone,demo
```

- `t_ms` — uptime milliseconds, same `tMs` as `GET /api/v1/logs`.
- `psi`, `peak_psi` — two-decimal values.
- `zone` — the state zone token, one of `VAC`, `ATMO`, `BOOST`, `OVER`
  (no commas, so the CSV lines are unambiguous).
- `demo` — `0` or `1`.

The device ring is 18,000 samples (5 Hz, 1 hour, PSRAM,
`BOOST_LOG_CAPACITY` 18000). The BLE characteristic returns the most recent
eight samples as a bounded diagnostic window; `/logs.csv` remains the full
one-hour export.

### Device info

Read, plaintext:

```json
{"name": "BoostGauge", "fw": "<firmwareVersion>", "api": 1, "ota": 2}
```

- `name` — fixed string `BoostGauge`.
- `fw` — the same value as `/api/v1/state.firmwareVersion`.
- `delta` and `sha256` — optional numeric patch version 1 and 64 lowercase
  hex digits of the whole running file. The hash is public metadata.
  NimBLE slices the complete Device info snapshot at each ATT read offset.
- `ota` — optional compressed transfer capability. Its absence leaves characteristic-based detection of legacy OTA unchanged.
- `api` — contract version of this document. Bumped only on breaking changes;
  an app that sees an unsupported `api` MUST fail loudly rather than guess.

## Pairing and security

- Firmware uses encrypted, bonded **LE legacy Just Works** pairing
  (`sm_sc = 0`, `sm_mitm = 0`). There is no passkey or MITM protection.
  Android may still ask the user to confirm pairing.
- Android requests a bond before GATT setup. A successful `createBond()`
  starts an asynchronous operation. An initial unpaired state can precede
  the pairing prompt. Wait for completion before attempting stale-key recovery.
  Control writes and Log reads require encryption. Status and Device info
  reads can proceed without pairing.
- The bond is persisted on both sides (`BT_NIMBLE_NVS_PERSIST`); after the
  first pairing, reconnects are silent. If the phone loses its bond (app
  reinstall) while the gauge keeps one, the gauge deletes its stale bond on
  `REPEAT_PAIRING`/failed encryption and re-pairs cleanly.
- `appBle` controls advertising. The service is registered when the shared BLE host starts.

## Advertising

| Field | Value |
|---|---|
| Name | `BoostGauge` |
| Service UUID | `b6a00000-0000-4000-8000-00000000b6a0` |
| Connectable | Yes |
| Interval | 100–250 ms |
| Default | **Off** (`appBle` persisted toggle, default OFF; fresh boot never advertises) |

## Transport notes

- **MTU.** Clients request the largest ATT MTU the platform allows: Android via
  `requestMtu` (target 517); iOS negotiates automatically (hard cap 185).
- **Writes.** A Control request may be larger than `ATT_MTU − 3`. The firmware
  write handler accepts the fully reassembled value (Write Long where needed),
  so clients do not fragment request writes themselves.
- **Notifications.** A message longer than `ATT_MTU − 3` is fragmented by the
  peripheral across consecutive notification packets. The client appends
  packets in arrival order to a per-characteristic buffer and considers the
  message complete when the buffer parses as **one complete JSON value** (no
  trailing bytes), then resets the buffer. Messages are serialized per
  characteristic, so buffers never interleave.
- **Conformance.** `tools/ble_gauge_sim` implements this spec exactly; both
  apps must pass conformance against it before hardware testing is a valid
  result.

## Host troubleshooting (Intel NUC8 Hackintosh)

Central harness is `tools/ble_central_test` (`swift build -c release`,
`codesign -s - --force .build/release/ble_central_test`). It waits up to
6 s for `CBManagerState.poweredOn` (30 × 200 ms). Verified invariants after
2026-08-24 patch: dedicated `DispatchQueue(label:"ble.central")`, broad
`scanForPeripherals(withServices:nil)` with service/name filtering in
`didDiscover`, single in-flight encrypted write with 8 s timeout + one
re-subscribe retry.

- **If `central` stays `0 (unknown)` after 6 s, reboot the Mac.** `blueutil`
  hung and `getState` reporting `0` means `bluetoothd` is wedged — this host
  showed `central 0 unknown` continuously before reboot. The harness now exits
  `2` with `bluetooth 0 (unknown) after 6000ms — bluetoothd wedged, reboot the
  Mac (do not rapid-retry or kextunload Intel BT)`. **Do not rapid-retry the
  harness and do not `kextunload` IntelBluetoothFirmware/BlueToolFixup/IntelBTPatcher
  — on this NUC8 (IntelBluetoothFirmware 2.5.0, BlueToolFixup 2.7.2, itlwm +
  HeliPort on en0, active LAN on en1) that wedges the controller and requires a
  hard reboot anyway. A clean reboot is the only safe recovery.**
- **Do not toggle `appBle` rapidly over HTTP to re-trigger advertising.** A
  single `PUT /api/v1/config {"appBle":true}` if truly off is safe; rapid
  toggles wedged Intel BT in the same way as rapid central restarts. Verify
  with `curl http://<gauge-ip>/api/v1/config` (expect `"appBle":true`) and
  with a broad scan — the harness logs `discover ? <UUID> rssi -90 svc
  B6A00000-0000-4000-8000-00000000B6A0` when the gauge is advertising.
- **Intel vs Apple silicon:** Apple-silicon Macs use the native controller;
  Intel Hackintosh uses `THIRD_PARTY_DONGLE` (USB transport, Vendor 0x004C) via
  IntelBluetoothFirmware. The harness's broad scan is required because
  `withServices:[svc]` filtering is flaky while the coex discovery cycles on
  this stack.

## Automated physical-device acceptance (2026-08-24)

The repeatable hardware gate uses a tethered iPhone as the BLE central and the
Mac only as the Xcode/XCTest orchestrator:

```sh
bash tools/check_ble_ios_e2e.sh
```

The script verifies that `GET http://192.168.50.102/api/v1/config` answers and
contains `"appBle":true`, selects an available paired physical iPhone from
`xcodebuild -showdestinations`, and runs
`BoostGaugeUITests/HardwareBleE2ETests` three consecutive times. Each run must
complete the full matrix: `GET /state`, `GET /config`, `GET /themes`, page
`0 -> 1 -> 0`, active-theme change and restore, and direct reads of Device
info and the `BGL1` Log value (plus the full `GET /state` shape). Logs, screenshots, accessibility
hierarchies, and one `.xcresult` per run are kept in the printed artifact
directory. `BLE_IOS_E2E_RUNS` changes the repeat count; `IOS_DEVICE_ID` selects
a specific available physical device.

The first accepted run passed 3/3 at
`/tmp/boost-gauge-ble-ios-e2e-20260824-191341-51420`. Its saved config records
`appBle:true`; the gauge boot/runtime log showed advertising and emitted
`control write: <N> B` for the matrix requests, proving the XCTest result was
backed by traffic reaching the firmware rather than a UI-only assertion.

The iPhone architecture is intentional, not a transport substitution. On the
Intel NUC8 Hackintosh, the gauge advertised continuously and an iPhone found
it immediately, while Mac CoreBluetooth usually delivered no gauge
advertisements after its first scan session; a `blueutil` power cycle could
re-arm only the next scan. The original Mac harness also stopped discovery on
the first arbitrary peripheral callback, so a nearby JetKVM could terminate a
pass before the service/name filter accepted `BoostGauge`. Filtering that
callback fixed the harness bug but did not make the Intel controller a stable
acceptance client. The physical iPhone exercises the real radio, pairing,
encryption, ATT fragmentation, GATT reads/writes, and app transport code while
remaining hands-free under XCTest.

Hardware bring-up exposed several coupled limits that are now part of the
contract:

- NimBLE host task stack is 8 KiB (the prior 4 KiB overflowed during the
  companion request path), and the companion BLE driver task stack is 6 KiB.
  Do not reduce either without a physical matrix soak.
- Control responses are sent only after notification subscription is ready;
  reconnect code must not trust a stale cached readiness state.
- Control `GET /state` stays in the compact <=480-byte envelope documented
  above. The Status read is independently bounded to the characteristic size.
- BLE Log is the recent eight-sample `BGL1` diagnostic window. The full
  one-hour ring remains an HTTP export and must not be forced through ATT.
- Native Logs views graph whichever history the active transport actually
  returns and label its scope. Each row is one 5 Hz ring sample: gauge uptime,
  instantaneous PSI, peak PSI, zone, and whether demo mode produced it. HTTP
  can request the full ring; BLE must never present its eight-sample window as
  the complete hour.
- Preserve the iPhone/gauge bond between gate runs. Do not uninstall the app or
  erase Bluetooth state as routine test setup: doing so replaces the silent
  reconnect path with a pairing-recovery test and invalidates repeatability.

After any firmware flash, re-check both witnesses before running the matrix:
the HTTP config must answer with `appBle:true`, and serial must show the
`advertising` line. A passing XCTest without the firmware `control write`
lines is not sufficient evidence for the physical BLE gate.

Android follows the same hardware boundary. An Android emulator can cover the
build, UI, state machine, and simulated-GATT flows, but it has no trustworthy
path to the gauge's physical BLE radio. Real Android BLE discovery, pairing,
encryption, MTU/fragment behavior, and this request matrix require a tethered
physical Android device; do not report emulator-only results as hardware BLE
acceptance.

The peripheral currently has one connection slot. Pairing/bonding another
phone does not hide it, but an *active* central connection does: firmware stops
advertising at connect and resumes after disconnect. Therefore physical iOS
and Android gates run sequentially, with the first runner fully terminated and
about two seconds allowed for advertising to resume. The Android test uses
test-only UI automation to accept the initial system pairing confirmation;
later bonded runs reconnect silently. Android scans broadly and applies the
service UUID or exact `BoostGauge` local-name filter to the current scan record
in the callback. Cached Android device names can be stale. Controller-side UUID
filters missed the split legacy ADV/scan-response payload on the test tablet.
Its BLE transport also normalizes the app's HTTP-style relative route names to
the GATT contract's slash-prefixed paths.
