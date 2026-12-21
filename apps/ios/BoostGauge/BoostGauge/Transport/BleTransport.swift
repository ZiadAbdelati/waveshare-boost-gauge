@preconcurrency import CoreBluetooth
import Foundation

struct BleDevice: Identifiable, Hashable {
    let identifier: UUID
    let name: String
    let rssi: Int
    var id: UUID { identifier }
}

struct BleDeviceInfo {
    let name: String
    let firmware: String
    let api: Int
    let ip: String?
    var firmwareCapabilities: FirmwareCapabilities? = nil
}

struct BleFramedResponse {
    let id: UInt32
    let status: Int
    let body: Data
}

final class BleRequestFramer {
    private(set) var nextRequestID: UInt32 = 0
    private var buffer: [UInt8] = []

    func makeRequest(method: String, path: String, body: [String: Any]) throws -> (id: UInt32, data: Data) {
        nextRequestID = nextRequestID &+ 1
        let payload: [String: Any] = ["id": nextRequestID, "path": path, "method": method, "body": body]
        let data = try JSONSerialization.data(withJSONObject: payload)
        guard data.count <= 480 else { throw TransportError.requestTooLarge }
        return (nextRequestID, data)
    }

    func clearBuffer() {
        buffer.removeAll(keepingCapacity: false)
    }

    func append(_ chunk: Data) -> [BleFramedResponse] {
        buffer.append(contentsOf: chunk)
        var responses: [BleFramedResponse] = []
        while let object = extractFirstJSONObject(from: buffer) {
            buffer.removeFirst(object.count)
            if let response = parseResponse(object) {
                responses.append(response)
            }
        }
        return responses
    }

    private func parseResponse(_ data: Data) -> BleFramedResponse? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = object["id"] as? NSNumber,
              let status = object["status"] as? NSNumber else {
            return nil
        }
        var body = Data()
        if let bodyObject = object["body"] as? [String: Any],
           let encoded = try? JSONSerialization.data(withJSONObject: bodyObject) {
            body = encoded
        }
        return BleFramedResponse(id: id.uint32Value, status: status.intValue, body: body)
    }

    func extractFirstJSONObject(from bytes: [UInt8]) -> Data? {
        var depth = 0
        var startIndex: Int?
        var inString = false
        var escaped = false
        for (index, byte) in bytes.enumerated() {
            if inString {
                if escaped {
                    escaped = false
                } else if byte == 0x5C {
                    escaped = true
                } else if byte == 0x22 {
                    inString = false
                }
            } else {
                switch byte {
                case 0x7B:
                    if depth == 0 {
                        startIndex = index
                    }
                    depth += 1
                case 0x7D:
                    if depth > 0 {
                        depth -= 1
                        if depth == 0, let startIndex {
                            return Data(bytes[startIndex...index])
                        }
                    }
                case 0x22:
                    inString = true
                default:
                    break
                }
            }
        }
        return nil
    }
}

final class BleTransport: NSObject, BLELinkTransport, CBCentralManagerDelegate, CBPeripheralDelegate {
    let transportKind = "BLE"

    static let serviceUUID = CBUUID(string: "b6a00000-0000-4000-8000-00000000b6a0")
    static let controlUUID = CBUUID(string: "b6a00001-0000-4000-8000-00000000b6a0")
    static let statusUUID = CBUUID(string: "b6a00002-0000-4000-8000-00000000b6a0")
    static let logUUID = CBUUID(string: "b6a00003-0000-4000-8000-00000000b6a0")
    static let deviceInfoUUID = CBUUID(string: "b6a00004-0000-4000-8000-00000000b6a0")

    static let otaUUID = CBUUID(string: "b6a00005-0000-4000-8000-00000000b6a0")
    private var otaChar: CBCharacteristic?
    private var upload: Upload?
    var supportsOTA: Bool { otaChar != nil }

    private let queue = DispatchQueue(label: "com.boostgauge.ble")
    private let framer = BleRequestFramer()
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var controlChar: CBCharacteristic?
    private var statusChar: CBCharacteristic?
    private var logChar: CBCharacteristic?
    private var deviceInfoChar: CBCharacteristic?
    private var scannedPeripherals: [UUID: CBPeripheral] = [:]
    private var scannedRSSI: [UUID: Int] = [:]
    private(set) var isConnected = false
    private var controlNotifyEnabled = false
    private var lastStatusData: Data?

    private var powerPending: PowerPending?
    private var scanPending: ScanPending?
    private var connectPending: ConnectPending?
    private var readPending: ReadPending?
    private var requestPending: RequestPending?
    private var sendWaiters: [() -> Void] = []
    private var linkCont: AsyncStream<Bool>.Continuation?

    private final class PowerPending {
        let continuation: CheckedContinuation<Void, Error>
        init(_ continuation: CheckedContinuation<Void, Error>) {
            self.continuation = continuation
        }
    }

    private final class ScanPending {
        let continuation: CheckedContinuation<[BleDevice], Error>
        init(continuation: CheckedContinuation<[BleDevice], Error>) {
            self.continuation = continuation
        }
    }

    private final class ConnectPending {
        let continuation: CheckedContinuation<Void, Error>
        init(_ continuation: CheckedContinuation<Void, Error>) {
            self.continuation = continuation
        }
    }

    private final class ReadPending {
        let continuation: CheckedContinuation<Data, Error>
        let characteristic: CBCharacteristic
        var data = Data()
        init(_ continuation: CheckedContinuation<Data, Error>, characteristic: CBCharacteristic) {
            self.continuation = continuation
            self.characteristic = characteristic
        }
    }

    private final class RequestPending {
        let id: UInt32
        let continuation: CheckedContinuation<Resp, Error>
        init(id: UInt32, continuation: CheckedContinuation<Resp, Error>) {
            self.id = id
            self.continuation = continuation
        }
    }

    #if DEBUG
    private var testWrite: ((Data, TimeInterval, @escaping () -> Void) -> Void)?

    init(testWrite: @escaping (Data, TimeInterval, @escaping () -> Void) -> Void) {
        self.testWrite = testWrite
        super.init()
        isConnected = true
    }

    func receiveTestControlData(_ data: Data) {
        queue.async { self.handleControlData(data) }
    }
    #endif

    override init() {
        super.init()
        // State restoration keeps the link alive when the app is backgrounded
        // (UIBackgroundModes bluetooth-central) and lets the system relaunch
        // into a restore instead of losing the peer, mirroring Android's
        // foreground-service resilience with the iOS-native mechanism.
        let options: [String: Any] = [
            CBCentralManagerOptionRestoreIdentifierKey: "com.boostgauge.central",
        ]
        central = CBCentralManager(delegate: self, queue: queue, options: options)
    }

    deinit {
        if let peripheral {
            central?.cancelPeripheralConnection(peripheral)
        }
    }

    // MARK: - Public API

    private var scanTarget: UUID?

    func scan(duration: TimeInterval = 6) async throws -> [BleDevice] {
        try await scan(duration: duration, target: nil)
    }

    private func scan(duration: TimeInterval, target: UUID?) async throws -> [BleDevice] {
        try await waitForPower()
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard let central = self.central else {
                    continuation.resume(throwing: TransportError.notConnected)
                    return
                }
                guard self.scanPending == nil else {
                    continuation.resume(throwing: TransportError.busy)
                    return
                }
                self.scannedPeripherals.removeAll()
                self.scannedRSSI.removeAll()
                central.stopScan()
                let pending = ScanPending(continuation: continuation)
                self.scanPending = pending
                self.scanTarget = target
                central.scanForPeripherals(
                    withServices: [Self.serviceUUID],
                    options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
                )
                let timeout = DispatchWorkItem { [weak self, weak pending] in
                    guard let self, let pending, self.scanPending === pending else { return }
                    self.finishScan()
                }
                self.queue.asyncAfter(deadline: .now() + duration, execute: timeout)
            }
        }
    }

    func connect(to device: BleDevice) async throws {
        try await waitForPower()
        try Task.checkCancellation()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                guard let central = self.central,
                      let peripheral = self.scannedPeripherals[device.identifier] else {
                    continuation.resume(throwing: TransportError.deviceNotFound)
                    return
                }
                guard self.connectPending == nil else {
                    continuation.resume(throwing: TransportError.busy)
                    return
                }
                self.peripheral = peripheral
                peripheral.delegate = self
                self.controlNotifyEnabled = false
                let pending = ConnectPending(continuation)
                self.connectPending = pending
                NSLog("[BLE] Connect %@ from peripheral state %ld", device.identifier.uuidString,
                      peripheral.state.rawValue)
                if peripheral.state == .connected {
                    peripheral.discoverServices([Self.serviceUUID])
                } else {
                    central.connect(peripheral, options: nil)
                }
                let timeout = DispatchWorkItem { [weak self, weak pending] in
                    guard let self, let pending, self.connectPending === pending else { return }
                    self.failConnectIfPending(TransportError.connectTimeout)
                }
                self.queue.asyncAfter(deadline: .now() + 15, execute: timeout)
            }
        }
    }

    /// Retrieve a previously connected CoreBluetooth peer by its stable UUID
    /// and reconnect without requiring the user to scan again.
    func connect(toSavedIdentifier identifier: UUID, name: String) async throws {
        try await waitForPower()
        let device = try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<BleDevice, Error>) in
            queue.async {
                guard let peripheral = self.central?.retrievePeripherals(withIdentifiers: [identifier]).first else {
                    continuation.resume(throwing: TransportError.deviceNotFound)
                    return
                }
                self.scannedPeripherals[identifier] = peripheral
                self.scannedRSSI[identifier] = 0
                continuation.resume(returning: BleDevice(
                    identifier: identifier,
                    name: peripheral.name ?? name,
                    rssi: 0
                ))
            }
        }
        try await connect(to: device)
    }

    /// After a timed-out cached connection, refresh the peer from its
    /// advertisement. Only the remembered UUID can satisfy the scan.
    func connectAfterDiscovery(identifier: UUID) async throws {
        let discovered = try await scan(duration: 5, target: identifier)
        try Task.checkCancellation()
        if let device = discovered.first(where: { $0.identifier == identifier }) {
            try await connect(to: device)
        } else {
            try await connect(toSavedIdentifier: identifier, name: "BoostGauge")
        }
    }

    /// Whether `disconnect()` must call `cancelPeripheralConnection`. Always
    /// true while a peripheral is known: CoreBluetooth can hold a connection the
    /// transport has already forgotten — a connect timeout that raced a
    /// completed `didConnect`, or a cancel skipped under the old
    /// (isConnected || connectPending) predicate — and that zombie link keeps
    /// the board from resuming advertising, so the saved-peer reconnect loop
    /// can never find it again.
    static func shouldCancelConnection(hasPeripheral: Bool, isConnected: Bool, hasPendingConnect: Bool) -> Bool {
        hasPeripheral
    }

    func disconnect() {
        queue.async {
            guard let central = self.central else { return }
            central.stopScan()
            let wasConnected = self.isConnected
            self.isConnected = false
            self.controlNotifyEnabled = false
            if let peripheral = self.peripheral {
                peripheral.delegate = nil
                central.cancelPeripheralConnection(peripheral)
            }
            // The OTA verifier still holds the pre-reboot transport. Release
            // its manager now so it cannot own the restoration ID or cancel
            // the replacement when the verifier eventually releases it.
            self.peripheral = nil
            central.delegate = nil
            self.central = nil
            self.scannedPeripherals.removeAll()
            self.scannedRSSI.removeAll()
            self.controlChar = nil
            self.statusChar = nil
            self.logChar = nil
            self.deviceInfoChar = nil
            self.otaChar = nil
            self.failInFlightOps(TransportError.notConnected)
            self.framer.clearBuffer()
            self.lastStatusData = nil
            if wasConnected { self.linkCont?.yield(false) }
        }
    }

    func readDeviceInfo() async throws -> BleDeviceInfo {
        guard let characteristic = deviceInfoChar else { throw TransportError.notConnected }
        let data = try await readValue(from: characteristic)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TransportError.badResponse
        }
        let name = object["name"] as? String ?? "BoostGauge"
        let api = (object["api"] as? NSNumber)?.intValue ?? 0
        var firmware = ""
        if let string = object["fw"] as? String {
            firmware = string
        } else if let number = object["fw"] as? NSNumber {
            firmware = number.stringValue
        }
        let ip = object["ip"] as? String
        return BleDeviceInfo(name: name, firmware: firmware, api: api, ip: ip,
                             firmwareCapabilities: try? JSONDecoder().decode(FirmwareCapabilities.self, from: data))
    }

    func readStatus(forceRead: Bool = false) async throws -> Data {
        // The live status is the full Control /state (polled by
        // liveStatusStream). Return the latest polled sample; if none has
        // arrived yet, fetch it directly via the Control route.
        if let lastStatusData {
            return lastStatusData
        }
        let response = try await send("GET", path: "state", body: [:])
        guard (200...299).contains(response.status) else {
            throw TransportError.badResponse
        }
        let body = response.body
        queue.async { self.lastStatusData = body }
        return body
    }

    func readLog() async throws -> [LogSample] {
        guard let characteristic = logChar else { throw TransportError.notConnected }
        let data = try await readValue(from: characteristic, timeout: 15)
        return try Self.parseLogData(data)
    }

    func readLogSamples(limit: Int) async throws -> [LogSample] {
        try await readLog()
    }

    static func parseLogData(_ data: Data) throws -> [LogSample] {
        if data.isEmpty { return [] }
        guard let header = "BGL1\n".data(using: .utf8), data.starts(with: header) else {
            throw TransportError.badLogFormat
        }
        guard let text = String(data: data.dropFirst(header.count), encoding: .utf8) else {
            throw TransportError.badLogFormat
        }
        var samples: [LogSample] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
            if parts.count == 5, parts[0] == "t_ms" { continue }
            guard parts.count >= 5,
                  let tMs = Int64(parts[0]),
                  let psi = Double(parts[1]) else { continue }
            samples.append(LogSample(
                tMs: tMs,
                epochTs: nil,
                psi: psi,
                peakPsi: Double(parts[2]),
                zone: parts[3],
                demo: parts[4] == "1"
            ))
        }
        return samples
    }

    func get(_ path: String) async throws -> Resp {
        try await send("GET", path: path, body: [:])
    }

    func send(_ method: String, path: String, body: [String: Any]) async throws -> Resp {
        // Only the theme editor reconciles lost replies. Settings also uses
        // themes/config for units and hardware toggles and keeps its retries.
        if method == "PUT",
           path == "themes/config" || path == "/themes/config" || path == "themes/active" || path == "/themes/active",
           body["id"] != nil || body.keys.contains(where: { $0.hasPrefix("neon") }) {
            return try await send(method, path: path, body: body, timeout: 6, maxRetries: 0)
        }
        return try await send(method, path: path, body: body, timeout: 10, maxRetries: 4)
    }

    /// Per-call transport timing override. Most calls keep the
    /// 10 s operation timeout and up to 4 retries; callers that know the
    /// firmware answers asynchronously (e.g. the bounded /logs APP_EV_LOGS
    /// response) can widen the single-attempt timeout and/or disable the retry
    /// cascade that re-sends a request after its late response was dropped.
    func send(_ method: String, path: String, body: [String: Any], timeout: TimeInterval = 10, maxRetries: Int = 4) async throws -> Resp {
        do {
            return try await sendOnce(method, path: path, body: body, timeout: timeout)
        } catch let error as TransportError {
            guard error == .writeFailed || error == .operationTimeout || error == .busy else { throw error }
            // A board reboot resets the firmware's CCCD state while iOS keeps
            // its subscription "active" — CoreBluetooth never re-issues
            // setNotifyValue on auto-reconnect, so responses silently vanish
            // (hardware-verified: request reached the board, the response was
            // fragmented on the radio, iOS still timed out). Re-subscribe on
            // EVERY write/timeout failure, even when this call has retries
            // disabled: it's idempotent and the only recovery path.
            if error == .writeFailed || error == .operationTimeout {
                resubscribeNotifications()
            }
            guard maxRetries > 0 else { throw error }
            let retryBackoffNs: [UInt64] = [200_000_000, 800_000_000, 1_500_000_000, 2_500_000_000]
            var lastError: Error = error
            for delayNs in retryBackoffNs.prefix(maxRetries) {
                NSLog("[BLE] send %@ %@ failed %@ (timeout %.1fs), retry in %.1fs (busy/writeFail share queue)", method, path, String(describing: lastError), timeout, Double(delayNs)/1e9)
                if lastError as? TransportError == .writeFailed || lastError as? TransportError == .operationTimeout {
                    resubscribeNotifications()
                }
                try await Task.sleep(nanoseconds: delayNs)
                do {
                    return try await sendOnce(method, path: path, body: body, timeout: timeout)
                } catch let retryError as TransportError {
                    guard retryError == .writeFailed || retryError == .operationTimeout || retryError == .busy else { throw retryError }
                    lastError = retryError
                }
            }
            throw lastError
        }
    }

    private func resubscribeNotifications() {
        queue.async { [weak self] in
            guard let self, self.upload == nil, let peripheral = self.peripheral,
                  self.canIssueATT(peripheral, "resubscribe control notify") else { return }
            if let controlChar = self.controlChar {
                peripheral.setNotifyValue(true, for: controlChar)
            }
            // Status characteristic deliberately not resubscribed: the live
            // status stream polls the Control /state route instead (the
            // full-state notification push starves raw reads on this link).
        }
    }

    private func sendOnce(_ method: String, path: String, body: [String: Any], timeout: TimeInterval) async throws -> Resp {
        try Task.checkCancellation()
        let wirePath = path.hasPrefix("/") ? path : "/" + path
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Resp, Error>) in
            queue.async {
                self.enqueueSend(method: method, path: wirePath, body: body, timeout: timeout, continuation: continuation)
            }
        }
    }

    private func enqueueSend(method: String, path: String, body: [String: Any], timeout: TimeInterval, continuation: CheckedContinuation<Resp, Error>) {
        guard upload == nil else {
            continuation.resume(throwing: TransportError.busy)
            return
        }
        if requestPending != nil {
            sendWaiters.append { [weak self] in
                guard let self else {
                    continuation.resume(throwing: TransportError.notConnected)
                    return
                }
                self.performSendOnce(method: method, path: path, body: body, timeout: timeout, continuation: continuation)
            }
            return
        }
        performSendOnce(method: method, path: path, body: body, timeout: timeout, continuation: continuation)
    }

    private func performSendOnce(method: String, path: String, body: [String: Any], timeout: TimeInterval, continuation: CheckedContinuation<Resp, Error>) {
        guard isConnected, let write = controlWriter() else {
            continuation.resume(throwing: TransportError.notConnected)
            return
        }
        let request: (id: UInt32, data: Data)
        do {
            request = try framer.makeRequest(method: method, path: path, body: body)
        } catch {
            continuation.resume(throwing: error)
            return
        }
        framer.clearBuffer()
        let pending = RequestPending(id: request.id, continuation: continuation)
        requestPending = pending
        write(request.data, timeout) { [weak self, weak pending] in
            guard let self else { return }
            self.queue.async { [weak self, weak pending] in
                guard let self, let pending, self.requestPending === pending else { return }
                self.failRequestIfPending(TransportError.operationTimeout)
            }
        }
    }

    private func controlWriter() -> ((Data, TimeInterval, @escaping () -> Void) -> Void)? {
        #if DEBUG
        if let testWrite { return testWrite }
        #endif
        guard let peripheral, let controlChar, canIssueATT(peripheral, "control write") else { return nil }
        return { data, timeout, expire in
            peripheral.writeValue(data, for: controlChar, type: .withResponse)
            self.queue.asyncAfter(deadline: .now() + timeout, execute: DispatchWorkItem(block: expire))
        }
    }

    func liveStatusStream() -> AsyncStream<Result<Data, Error>> {
        AsyncStream { continuation in
            let task = Task { [weak self] in
                var consecutiveFailures = 0
                while !Task.isCancelled {
                    guard let self else { return }
                    if await self.uploading {
                        try? await Task.sleep(nanoseconds: 500_000_000)
                        continue
                    }
                    do {
                        let response = try await self.send("GET", path: "state", body: [:], timeout: 3, maxRetries: 0)
                        consecutiveFailures = 0
                        self.queue.async { self.lastStatusData = response.body }
                        continuation.yield(.success(response.body))
                    } catch {
                        consecutiveFailures += 1
                        continuation.yield(.failure(error))
                    }
                    let delay = consecutiveFailures > 0 ? Self.failurePollInterval : Self.pollInterval
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static let pollInterval: TimeInterval = 1.0
    private static let failurePollInterval: TimeInterval = 3.0

    /// Yields true when the GATT session is up (characteristics discovered),
    /// false on link loss or explicit disconnect. Lets the session keep
    /// `connectionState` honest for BLE — link loss is otherwise invisible.
    func linkStateStream() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            queue.async {
                continuation.yield(self.isConnected)
                self.linkCont = continuation
            }
            continuation.onTermination = { [weak self] _ in
                self?.queue.async {
                    self?.linkCont = nil
                }
            }
        }
    }

    // MARK: - Internal helpers

    private func waitForPower() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                guard let central = self.central else {
                    continuation.resume(throwing: TransportError.notConnected)
                    return
                }
                if central.state == .poweredOff || central.state == .unsupported || central.state == .unauthorized {
                    continuation.resume(throwing: TransportError.bluetoothUnavailable)
                    return
                }
                if central.state == .poweredOn {
                    continuation.resume()
                    return
                }
                guard self.powerPending == nil else {
                    continuation.resume(throwing: TransportError.busy)
                    return
                }
                let pending = PowerPending(continuation)
                self.powerPending = pending
                let timeout = DispatchWorkItem { [weak self, weak pending] in
                    guard let self, let pending, self.powerPending === pending else { return }
                    self.powerPending = nil
                    pending.continuation.resume(throwing: TransportError.bluetoothUnavailable)
                }
                self.queue.asyncAfter(deadline: .now() + 10, execute: timeout)
            }
        }
    }

    private func readValue(from characteristic: CBCharacteristic, timeout: TimeInterval = 10) async throws -> Data {
        guard let peripheral else { throw TransportError.notConnected }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            queue.async {
                guard self.upload == nil, self.readPending == nil else {
                    continuation.resume(throwing: TransportError.busy)
                    return
                }
                guard self.canIssueATT(peripheral, "read \(characteristic.uuid.uuidString)") else {
                    // Same orphan-suspension hazard as the control-write guard:
                    // fail fast so the caller's timeout/retry path owns recovery.
                    continuation.resume(throwing: TransportError.notConnected)
                    return
                }
                let pending = ReadPending(continuation, characteristic: characteristic)
                self.readPending = pending
                peripheral.readValue(for: characteristic)
                let timeoutItem = DispatchWorkItem { [weak self, weak pending] in
                    guard let self, let pending, self.readPending === pending else { return }
                    self.failReadIfPending(TransportError.operationTimeout)
                }
                self.queue.asyncAfter(deadline: .now() + timeout, execute: timeoutItem)
            }
        }
    }

    private func finishScan() {
        guard let pending = scanPending else { return }
        scanPending = nil
        scanTarget = nil
        central.stopScan()
        let discovered = scannedPeripherals.values.map { peripheral in
            BleDevice(
                identifier: peripheral.identifier,
                name: peripheral.name ?? "Boost Gauge",
                rssi: scannedRSSI[peripheral.identifier] ?? 0
            )
        }
        pending.continuation.resume(returning: discovered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
    }

    private func failConnectIfPending(_ error: Error) {
        guard let pending = connectPending else { return }
        connectPending = nil
        NSLog("[BLE] Connect setup failed: %@", String(describing: error))
        if let peripheral {
            central?.cancelPeripheralConnection(peripheral)
        }
        pending.continuation.resume(throwing: error)
    }

    private func finishConnect() {
        guard let pending = connectPending else { return }
        connectPending = nil
        isConnected = true
        linkCont?.yield(true)
        pending.continuation.resume()
    }

    private func failReadIfPending(_ error: Error) {
        guard let pending = readPending else { return }
        readPending = nil
        pending.continuation.resume(throwing: error)
    }

    private func finishRead() {
        guard let pending = readPending else { return }
        readPending = nil
        pending.continuation.resume(returning: pending.data)
    }

    private func failRequestIfPending(_ error: Error) {
        guard let pending = requestPending else { return }
        requestPending = nil
        pending.continuation.resume(throwing: error)
        drainSendWaiters()
    }

    private func finishRequest(_ response: Resp) {
        guard let pending = requestPending else { return }
        requestPending = nil
        pending.continuation.resume(returning: response)
        drainSendWaiters()
    }

    private func drainSendWaiters() {
        while requestPending == nil, !sendWaiters.isEmpty {
            let waiter = sendWaiters.removeFirst()
            waiter()
        }
    }

    /// CoreBluetooth asserts "API misuse" if `writeValue`/`setNotifyValue`/
    /// `readValue` is issued on a peripheral that is not `.connected`
    /// (observed at the exact board power-down instant). Refuse the call and
    /// let the in-flight request fail through its normal timeout path instead
    /// of issuing the misuse on a dropped link.
    private func canIssueATT(_ peripheral: CBPeripheral, _ action: String) -> Bool {
        guard peripheral.state == .connected else {
            NSLog("[BLE] %@ skipped: peripheral state %ld != .connected", action, peripheral.state.rawValue)
            return false
        }
        return true
    }

    private func handleControlData(_ data: Data) {
        for response in framer.append(data) {
            if response.id == requestPending?.id {
                finishRequest(Resp(status: response.status, body: response.body))
            }
        }
    }

    // MARK: - CBCentralManagerDelegate

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard central === self.central else { return }
        let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        for peripheral in restored {
            scannedPeripherals[peripheral.identifier] = peripheral
            peripheral.delegate = self
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard central === self.central else { return }
        switch central.state {
        case .poweredOn:
            if let pending = powerPending {
                powerPending = nil
                pending.continuation.resume()
            }
        case .poweredOff, .unsupported, .unauthorized:
            if let pending = powerPending {
                powerPending = nil
                pending.continuation.resume(throwing: TransportError.bluetoothUnavailable)
            }
            failInFlightOps(TransportError.bluetoothUnavailable)
        case .unknown, .resetting:
            break
        @unknown default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard central === self.central else { return }
        scannedPeripherals[peripheral.identifier] = peripheral
        scannedRSSI[peripheral.identifier] = RSSI.intValue
        if peripheral.identifier == scanTarget { finishScan() }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        if peripheral === self.peripheral, connectPending != nil {
            peripheral.discoverServices([Self.serviceUUID])
        }
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        if peripheral === self.peripheral {
            failConnectIfPending(error ?? TransportError.connectTimeout)
        }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if peripheral === self.peripheral {
            finishUpload(error ?? TransportError.notConnected)
            if connectPending != nil {
                failConnectIfPending(error ?? TransportError.notConnected)
            } else if isConnected {
                isConnected = false
                linkCont?.yield(false)
            } else {
                linkCont?.yield(false)
            }
            failReadIfPending(error ?? TransportError.notConnected)
            failRequestIfPending(error ?? TransportError.notConnected)
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === self.peripheral, connectPending != nil else { return }
        guard let services = peripheral.services else {
            failConnectIfPending(error ?? TransportError.serviceNotFound)
            return
        }
        guard let service = services.first(where: { $0.uuid == Self.serviceUUID }) else {
            failConnectIfPending(TransportError.serviceNotFound)
            return
        }
        peripheral.discoverCharacteristics(
            [Self.controlUUID, Self.statusUUID, Self.logUUID, Self.deviceInfoUUID, Self.otaUUID],
            for: service
        )
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === self.peripheral, connectPending != nil else { return }
        guard let characteristics = service.characteristics else {
            failConnectIfPending(error ?? TransportError.characteristicNotFound)
            return
        }
        otaChar = characteristics.first { $0.uuid == Self.otaUUID }
        controlChar = characteristics.first { $0.uuid == Self.controlUUID }
        statusChar = characteristics.first { $0.uuid == Self.statusUUID }  // read-only (no notify)
        logChar = characteristics.first { $0.uuid == Self.logUUID }
        deviceInfoChar = characteristics.first { $0.uuid == Self.deviceInfoUUID }
        guard controlChar != nil, statusChar != nil, logChar != nil, deviceInfoChar != nil else {
            failConnectIfPending(TransportError.characteristicNotFound)
            return
        }
        guard canIssueATT(peripheral, "control notify (connect)") else {
            failConnectIfPending(TransportError.notConnected)
            return
        }
        peripheral.setNotifyValue(true, for: controlChar!)
        // The Status characteristic is NOT subscribed: its full-state push is
        // ~5 ATT fragments/second, which hardware-verified starves raw GATT
        // reads on the shared path. The live status stream polls the Control
        // /state route instead (same full JSON, fragmented response that the
        // framer reassembles), exactly like the HTTP transport.
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === self.peripheral else { return }
        if characteristic === otaChar, let upload {
            guard peripheral === self.peripheral, !upload.awaitingDeviceInfo else { return }
            guard error == nil, characteristic.isNotifying else {
                finishUpload(error ?? TransportError.notConnected)
                return
            }
            upload.transfer.subscribed()
            pumpUpload()
            return
        }
        if characteristic === controlChar {
            guard error == nil, characteristic.isNotifying else {
                failConnectIfPending(error ?? TransportError.notConnected)
                return
            }
            controlNotifyEnabled = true
            finishConnect()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === self.peripheral else { return }
        if peripheral === self.peripheral, characteristic === deviceInfoChar,
           let upload, upload.awaitingDeviceInfo, let otaChar {
            guard canIssueATT(peripheral, "OTA notify") else {
                finishUpload(TransportError.notConnected)
                return
            }
            self.upload?.awaitingDeviceInfo = false
            upload.transfer.negotiate(deviceInfo: error == nil ? characteristic.value : nil)
            upload.timer.schedule(deadline: .now() + 30)
            peripheral.setNotifyValue(true, for: otaChar)
            return
        }
        if characteristic === otaChar, let upload {
            guard peripheral === self.peripheral, upload.transfer.hasBegun else { return }
            do {
                if let error { throw error }
                let ack = try upload.transfer.accept(characteristic.value ?? Data())
                if ack.finished { finishUpload() }
                else {
                    upload.timer.schedule(deadline: .now() + 20)
                    Task { @MainActor in upload.progress(ack.progress) }
                    pumpUpload()
                }
            } catch { finishUpload(error) }
            return
        }
        if characteristic === controlChar {
            if let value = characteristic.value {
                handleControlData(value)
            }
            return
        }
        guard let pending = readPending, pending.characteristic === characteristic else { return }
        if let error {
            failReadIfPending(error)
        } else {
            pending.data = characteristic.value ?? Data()
            finishRead()
        }
    }

    private func failInFlightOps(_ error: Error) {
        finishUpload(error)
        if let pending = scanPending {
            scanPending = nil
            scanTarget = nil
            pending.continuation.resume(throwing: error)
        }
        if let pending = powerPending {
            powerPending = nil
            pending.continuation.resume(throwing: error)
        }
        failConnectIfPending(error)
        failReadIfPending(error)
        failRequestIfPending(error)
    }

    // MARK: - Exclusive firmware upload
    private struct Upload {
        var awaitingDeviceInfo = false
        let transfer: FirmwareTransfer
        let timer: DispatchSourceTimer
        let began: @MainActor () -> Void
        let progress: @MainActor (Double) -> Void
        let continuation: CheckedContinuation<Bool, Error>
    }

    var uploading: Bool {
        get async { await withCheckedContinuation { done in queue.async { done.resume(returning: self.upload != nil) } } }
    }

    var supportsDeltaWrites: Bool {
        get async {
            await withCheckedContinuation { done in
                queue.async {
                    let packetSize = self.peripheral?.maximumWriteValueLength(for: .withoutResponse) ?? 0
                    done.resume(returning: self.isConnected && self.otaChar != nil && packetSize >= 137)
                }
            }
        }
    }

    func cancelFirmware() {
        queue.async {
            guard self.upload?.transfer.canCancel == true else { return }
            self.finishUpload(CancellationError())
        }
    }

    func installFirmware(_ image: Data, base: FirmwareBase? = nil, began: @escaping @MainActor () -> Void, progress: @escaping @MainActor (Double) -> Void) async throws -> Bool {
        // Give a Control poll that started during base lookup time to finish.
        let deadline = ContinuousClock.now + .seconds(3)
        while true {
            do {
                return try await startFirmware(image, base: base, began: began, progress: progress)
            } catch TransportError.busy where ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func startFirmware(_ image: Data, base: FirmwareBase?, began: @escaping @MainActor () -> Void,
                               progress: @escaping @MainActor (Double) -> Void) async throws -> Bool {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Bool, Error>) in
            queue.async {
                guard let peripheral = self.peripheral, self.isConnected, peripheral.state == .connected else {
                    done.resume(throwing: TransportError.notConnected)
                    return
                }
                guard let characteristic = self.otaChar else {
                    done.resume(throwing: UpdateError("This gauge needs one Wi-Fi firmware update to enable Bluetooth updates."))
                    return
                }
                guard self.upload == nil else {
                    done.resume(throwing: UpdateError("Gauge is busy. Try again in a moment."))
                    return
                }
                guard self.readPending == nil, self.requestPending == nil else {
                    done.resume(throwing: TransportError.busy)
                    return
                }
                do {
                    let length = peripheral.maximumWriteValueLength(for: .withoutResponse)
                    let transfer = try FirmwareTransfer(image: image, packetSize: length, base: base)
                    let timer = DispatchSource.makeTimerSource(queue: self.queue)
                    timer.setEventHandler { [weak self, weak transfer] in
                        guard let self, let transfer, self.upload?.transfer === transfer else { return }
                        self.finishUpload(TransportError.operationTimeout)
                    }
                    self.upload = Upload(transfer: transfer, timer: timer, began: began, progress: progress, continuation: done)
                    timer.schedule(deadline: .now() + 30)
                    timer.resume()
                    if transfer.canUseVersion2, let deviceInfo = self.deviceInfoChar {
                        self.upload?.awaitingDeviceInfo = true
                        peripheral.readValue(for: deviceInfo)
                    } else {
                        peripheral.setNotifyValue(true, for: characteristic)
                    }
                } catch { done.resume(throwing: error) }
            }
        }
    }

    private func finishUpload(_ error: Error? = nil) {
        guard let upload else { return }
        self.upload = nil
        upload.timer.cancel()
        // The boot slot may already be selected when the final notification
        // is lost. Let the updater verify the running version on reconnect.
        // An explicit rejection or malformed ACK must still fail immediately.
        if !upload.transfer.canCancel, let error, !(error is UpdateError) {
            upload.continuation.resume(returning: false)
            return
        }
        if let error {
            if upload.transfer.hasBegun, isConnected, let peripheral, peripheral.state == .connected, let otaChar {
                if peripheral.canSendWriteWithoutResponse {
                    peripheral.writeValue(Data([4]), for: otaChar, type: .withoutResponse)
                } else {
                    // A saturated queue cannot accept ABORT. Detach so the gauge
                    // can restore its radios without waiting for the idle timeout.
                    isConnected = false
                    central.cancelPeripheralConnection(peripheral)
                }
            }
            upload.continuation.resume(throwing: error)
        } else {
            upload.continuation.resume(returning: true)
        }
    }

    private func pumpUpload() {
        guard let upload, let peripheral, peripheral.state == .connected, let otaChar else { return }
        while peripheral.canSendWriteWithoutResponse {
            let hadBegun = upload.transfer.hasBegun
            guard let packet = upload.transfer.nextPacket() else { break }
            peripheral.writeValue(packet, for: otaChar, type: .withoutResponse)
            if !hadBegun, upload.transfer.hasBegun { Task { @MainActor in upload.began() } }
        }
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        if peripheral === self.peripheral { pumpUpload() }
    }
}
