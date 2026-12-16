import Foundation
import CoreBluetooth
import os

// MARK: - ATVV Protocol Constants & Capabilities

enum ATVVProtocol {
    static let serviceUUID = CBUUID(string: "AB5E0001-5A21-4F05-BC7D-AF01F617B664")
    static let txUUID = CBUUID(string: "AB5E0002-5A21-4F05-BC7D-AF01F617B664")
    static let audioUUID = CBUUID(string: "AB5E0003-5A21-4F05-BC7D-AF01F617B664")
    static let controlUUID = CBUUID(string: "AB5E0004-5A21-4F05-BC7D-AF01F617B664")

    static let batteryServiceUUID = CBUUID(string: "180F")
    static let batteryLevelUUID = CBUUID(string: "2A19")
    static let deviceInfoServiceUUID = CBUUID(string: "180A")
    static let modelNumberUUID = CBUUID(string: "2A24")

    static let getCapabilitiesV10 = Data([0x0A, 0x01, 0x00, 0x00, 0x03, 0x03])

    struct Capabilities: Equatable {
        let version: UInt16
        let codecs: UInt8
        let interaction: UInt8
        let frameSize: Int
        let selectedCodec: UInt8
        let sampleRate: Double

        static func parse(_ data: Data) -> Capabilities? {
            let bytes = [UInt8](data)
            guard bytes.count >= 7, bytes[0] == 0x0B else { return nil }

            let version = (UInt16(bytes[1]) << 8) | UInt16(bytes[2])
            var codecs: UInt8
            var interaction: UInt8

            if version >= 0x0100 {
                codecs = bytes[3]
                interaction = bytes[4]
                if codecs == 0, bytes.count >= 9, (bytes[4] & 0x03) != 0 {
                    codecs = bytes[4]
                    interaction = 0x03
                }
            } else {
                guard bytes.count >= 9 else { return nil }
                codecs = bytes[4]
                interaction = 0
            }

            let rawFrame = (Int(bytes[5]) << 8) | Int(bytes[6])
            let selectedCodec: UInt8 = (codecs & 0x02) != 0 ? 0x02 : 0x01
            let sampleRate: Double = (selectedCodec == 0x02) ? 16_000 : 8_000
            return Capabilities(
                version: version,
                codecs: codecs,
                interaction: interaction,
                frameSize: rawFrame > 0 ? rawFrame : 120,
                selectedCodec: selectedCodec,
                sampleRate: sampleRate
            )
        }
    }

    static func microphoneOpenCommand(version: UInt16, codec: UInt8) -> Data {
        if version >= 0x0100 {
            return Data([0x0C, 0x00])
        }
        return Data([0x0C, 0x00, codec])
    }

    static func microphoneCloseCommand(version: UInt16, sessionID: UInt8) -> Data {
        if version >= 0x0100 {
            return Data([0x0D, sessionID])
        }
        return Data([0x0D])
    }

    static func parseStreamSessionID(_ data: Data) -> UInt8 {
        let bytes = [UInt8](data)
        return bytes.count >= 4 ? bytes[3] : 0
    }

    static func parseSync(_ data: Data) -> (predictor: Int16, stepIndex: Int)? {
        let bytes = [UInt8](data)
        // ATVV 0x0A sync: [0x0A, seqHi, seqLo, predHi, predLo, stepIndex] (or 4-byte short variant)
        if bytes.count >= 6 {
            let pred = Int16(bitPattern: (UInt16(bytes[3]) << 8) | UInt16(bytes[4]))
            let step = Int(bytes[5])
            return (pred, step)
        }
        if bytes.count >= 4 {
            let pred = Int16(bitPattern: (UInt16(bytes[1]) << 8) | UInt16(bytes[2]))
            let step = Int(bytes[3])
            return (pred, step)
        }
        return nil
    }
}

// MARK: - IMA-ADPCM Decoder (16kHz Mono, RC003 High-Nibble-First)

final class IMAADPCMDecoder {
    private static let stepTable: [Int] = [
        7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31,
        34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143,
        157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658,
        724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024,
        3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899,
        15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
    ]
    private static let indexTable: [Int] = [-1, -1, -1, -1, 2, 4, 6, 8]

    private(set) var predictor: Int = 0
    private(set) var stepIndex: Int = 0

    /// RC001/RC003 使用高半字节优先；ARN9 固件使用低半字节优先
    var lowNibbleFirst: Bool = false

    func reset(predictor: Int = 0, stepIndex: Int = 0) {
        self.predictor = min(32_767, max(-32_768, predictor))
        self.stepIndex = min(88, max(0, stepIndex))
    }

    func decode(_ data: Data) -> [Int16] {
        var samples: [Int16] = []
        samples.reserveCapacity(data.count * 2)
        for byte in data {
            if lowNibbleFirst {
                samples.append(decodeNibble(Int(byte & 0x0F)))
                samples.append(decodeNibble(Int(byte >> 4)))
            } else {
                samples.append(decodeNibble(Int(byte >> 4)))
                samples.append(decodeNibble(Int(byte & 0x0F)))
            }
        }
        return samples
    }

    private func decodeNibble(_ nibble: Int) -> Int16 {
        let step = Self.stepTable[stepIndex]
        var diff = step >> 3
        if (nibble & 1) != 0 { diff += step >> 2 }
        if (nibble & 2) != 0 { diff += step >> 1 }
        if (nibble & 4) != 0 { diff += step }

        predictor += (nibble & 8) != 0 ? -diff : diff
        predictor = min(32_767, max(-32_768, predictor))
        stepIndex += Self.indexTable[nibble & 7]
        stepIndex = min(88, max(0, stepIndex))
        return Int16(predictor)
    }

    /// 轻度 3 点平滑降刺 + 适度人声增益（默认 +6 dB）+ 软限幅，避免遥控器原始收音偏小或破音
    static func postProcessToFloat(_ input: [Int16], gainLinear: Float = 2.0) -> (samples: [Float], rms: Float) {
        guard !input.isEmpty else { return ([], 0) }
        var out = [Float](repeating: 0, count: input.count)
        var sumSq: Float = 0
        let count = input.count

        for i in 0..<count {
            let smoothed: Float
            if i > 0 && i + 1 < count {
                smoothed = (Float(input[i - 1]) + Float(input[i]) * 2.0 + Float(input[i + 1])) * 0.25
            } else {
                smoothed = Float(input[i])
            }
            var x = (smoothed / 32_768.0) * gainLinear
            // 平滑软限幅防止爆音
            if x > 0.85 || x < -0.85 {
                x = tanh(x)
            }
            x = min(0.99, max(-0.99, x))
            out[i] = x
            sumSq += x * x
        }

        let rms = sqrt(sumSq / Float(count))
        return (out, min(1.0, rms * 3.2))
    }
}

// MARK: - Fixed-Size Frame Accumulator

private struct ATVVFrameAccumulator {
    let frameSize: Int
    private var buffer = Data()

    init(frameSize: Int) {
        self.frameSize = max(1, frameSize)
    }

    mutating func reset() {
        buffer.removeAll(keepingCapacity: true)
    }

    mutating func append(_ chunk: Data) -> [Data] {
        guard !chunk.isEmpty else { return [] }
        buffer.append(chunk)
        var frames: [Data] = []
        while buffer.count >= frameSize {
            let frame = Data(buffer.prefix(frameSize))
            buffer.removeFirst(frameSize)
            frames.append(frame)
        }
        return frames
    }
}

// MARK: - Unified Remote BLE Bridge (Battery + ATVV Voice on Single Serial Queue)

final class RemoteBLEBridge: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    // Main-thread callbacks for UI / state
    var onBatteryUpdate: ((Int?) -> Void)?
    var onAuthorizationUpdate: ((CBManagerAuthorization) -> Void)?
    var onVoiceReadyChange: ((Bool) -> Void)?
    var onVoiceLevelUpdate: ((Float) -> Void)?

    // Direct audio-path callbacks (invoked on BLE serial queue for minimal latency)
    var onVoiceStreamStart: ((Double) -> Void)?
    var onVoicePCM: (([Float]) -> Void)?
    var onVoiceStreamStop: (() -> Void)?

    private let logger = Logger(subsystem: "com.local.MIC", category: "RemoteBLEBridge")
    private let queue = DispatchQueue(label: "com.local.MIC.ble", qos: .userInitiated)
    private static let reconnectBackoff: [TimeInterval] = [1.0, 2.0, 5.0]

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var txChar: CBCharacteristic?
    private var audioChar: CBCharacteristic?
    private var controlChar: CBCharacteristic?
    private var batteryChar: CBCharacteristic?

    private var targetUUID: UUID?
    private var isEnabled = false
    private var voiceEnabled = true
    private var generation: UInt64 = 0
    private var reconnectAttempt = 0
    private var reconnectWork: DispatchWorkItem?
    private var batteryRefreshWork: DispatchWorkItem?
    private var lastBatteryRead: Date?

    // ATVV session state
    private var audioSubscribed = false
    private var controlSubscribed = false
    private var capsRequested = false
    private var caps: ATVVProtocol.Capabilities?
    private var micOpenPending = false
    private var streaming = false
    private var sessionID: UInt8 = 0
    private var decoder = IMAADPCMDecoder()
    private var accumulator = ATVVFrameAccumulator(frameSize: 120)
    private var pendingSync: (predictor: Int16, stepIndex: Int)?
    private var frameFormatProbed = false
    private var headerMode = false
    private var probeBuffer = Data()
    private var waitingForResync = false
    private var lastLevelDispatchTime: CFAbsoluteTime = 0

    deinit {
        stop(clearValue: false)
    }

    func setVoiceEnabled(_ enabled: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            self.voiceEnabled = enabled
            if !enabled && self.streaming {
                self.forceEndVoiceStream(sendClose: true)
            }
        }
    }

    func start(deviceUUID: UUID?, voiceEnabled: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            let uuidChanged = (self.targetUUID != deviceUUID)
            self.targetUUID = deviceUUID
            self.voiceEnabled = voiceEnabled
            self.isEnabled = true
            self.reconnectAttempt = 0
            self.notifyAuthorization()

            if uuidChanged {
                self.teardownConnection(disconnect: true, notifyVoiceNotReady: true)
                self.lastBatteryRead = nil
                DispatchQueue.main.async { [weak self] in
                    self?.onBatteryUpdate?(nil)
                }
            }

            if self.central == nil {
                self.central = CBCentralManager(
                    delegate: self,
                    queue: self.queue,
                    options: [CBCentralManagerOptionShowPowerAlertKey: false]
                )
            } else if self.central?.state == .poweredOn, self.peripheral == nil {
                self.attemptConnect()
            }
        }
    }

    func stop(clearValue: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            self.isEnabled = false
            self.reconnectAttempt = 0
            self.teardownConnection(disconnect: true, notifyVoiceNotReady: true)
            if clearValue {
                self.lastBatteryRead = nil
                DispatchQueue.main.async { [weak self] in
                    self?.onBatteryUpdate?(nil)
                }
            }
        }
    }

    func refreshIfStale() {
        queue.async { [weak self] in
            guard let self, self.isEnabled else { return }
            if let p = self.peripheral, p.state == .connected, let ch = self.batteryChar {
                if let last = self.lastBatteryRead, Date().timeIntervalSince(last) < 30 {
                    return
                }
                p.readValue(for: ch)
                return
            }
            if self.central?.state == .poweredOn, self.peripheral == nil {
                self.reconnectAttempt = 0
                self.attemptConnect()
            }
        }
    }

    func refreshAuthorization() {
        queue.async { [weak self] in
            guard let self else { return }
            let auth = CBManager.authorization
            self.notifyAuthorization()
            guard self.isEnabled, auth == .allowedAlways else { return }
            if self.central == nil {
                self.central = CBCentralManager(
                    delegate: self,
                    queue: self.queue,
                    options: [CBCentralManagerOptionShowPowerAlertKey: false]
                )
            } else if self.central?.state == .poweredOn, self.peripheral == nil {
                self.attemptConnect()
            }
        }
    }

    // MARK: - Connection Lifecycle (BLE Queue Only)

    private func notifyAuthorization() {
        let auth = CBManager.authorization
        DispatchQueue.main.async { [weak self] in
            self?.onAuthorizationUpdate?(auth)
        }
    }

    private func attemptConnect() {
        guard isEnabled, let central, central.state == .poweredOn, peripheral == nil else { return }
        cancelReconnectWork()

        var candidate: CBPeripheral?
        if let uuid = targetUUID {
            candidate = central.retrievePeripherals(withIdentifiers: [uuid]).first
            if candidate == nil {
                let connectedATVV = central.retrieveConnectedPeripherals(withServices: [ATVVProtocol.serviceUUID])
                candidate = connectedATVV.first(where: { $0.identifier == uuid })
            }
            if candidate == nil {
                let connectedBatt = central.retrieveConnectedPeripherals(withServices: [ATVVProtocol.batteryServiceUUID])
                candidate = connectedBatt.first(where: { $0.identifier == uuid })
            }
        } else {
            candidate = central.retrieveConnectedPeripherals(withServices: [ATVVProtocol.serviceUUID]).first
        }

        guard let target = candidate else {
            scheduleReconnect()
            return
        }

        generation &+= 1
        resetSessionState()
        peripheral = target
        target.delegate = self
        central.connect(target, options: nil)
    }

    private func teardownConnection(disconnect: Bool, notifyVoiceNotReady: Bool) {
        cancelReconnectWork()
        cancelBatteryRefresh()

        if streaming {
            forceEndVoiceStream(sendClose: false)
        }

        if let p = peripheral {
            p.delegate = nil
            if disconnect && (p.state == .connected || p.state == .connecting) {
                central?.cancelPeripheralConnection(p)
            }
        }
        peripheral = nil
        resetSessionState()

        if notifyVoiceNotReady {
            DispatchQueue.main.async { [weak self] in
                self?.onVoiceReadyChange?(false)
            }
        }
    }

    private func resetSessionState() {
        txChar = nil
        audioChar = nil
        controlChar = nil
        batteryChar = nil
        audioSubscribed = false
        controlSubscribed = false
        capsRequested = false
        caps = nil
        micOpenPending = false
        streaming = false
        sessionID = 0
        decoder.reset()
        decoder.lowNibbleFirst = false
        accumulator = ATVVFrameAccumulator(frameSize: 120)
        pendingSync = nil
        frameFormatProbed = false
        headerMode = false
        probeBuffer.removeAll(keepingCapacity: true)
        waitingForResync = false
    }

    private func isCurrent(_ p: CBPeripheral) -> Bool {
        isEnabled && peripheral != nil && p === peripheral
    }

    private func scheduleReconnect() {
        guard isEnabled else { return }
        cancelReconnectWork()
        let idx = min(reconnectAttempt, Self.reconnectBackoff.count - 1)
        let delay = Self.reconnectBackoff[idx]
        reconnectAttempt += 1
        let gen = generation
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isEnabled, self.generation == gen, self.peripheral == nil else { return }
            self.attemptConnect()
        }
        reconnectWork = work
        queue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelReconnectWork() {
        reconnectWork?.cancel()
        reconnectWork = nil
    }

    private func scheduleBatteryRefresh() {
        cancelBatteryRefresh()
        let gen = generation
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isEnabled, self.generation == gen,
                  let p = self.peripheral, p.state == .connected,
                  let ch = self.batteryChar else { return }
            p.readValue(for: ch)
            self.scheduleBatteryRefresh()
        }
        batteryRefreshWork = work
        queue.asyncAfter(deadline: .now() + 120, execute: work)
    }

    private func cancelBatteryRefresh() {
        batteryRefreshWork?.cancel()
        batteryRefreshWork = nil
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        notifyAuthorization()
        guard isEnabled else { return }
        if central.state == .poweredOn {
            if peripheral == nil {
                attemptConnect()
            }
        } else {
            teardownConnection(disconnect: false, notifyVoiceNotReady: true)
            if central.state == .unauthorized || central.state == .poweredOff || central.state == .unsupported {
                lastBatteryRead = nil
                DispatchQueue.main.async { [weak self] in
                    self?.onBatteryUpdate?(nil)
                }
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard isCurrent(peripheral) else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        reconnectAttempt = 0
        peripheral.discoverServices([
            ATVVProtocol.serviceUUID,
            ATVVProtocol.batteryServiceUUID,
            ATVVProtocol.deviceInfoServiceUUID,
        ])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral else { return }
        teardownConnection(disconnect: false, notifyVoiceNotReady: true)
        scheduleReconnect()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral else { return }
        teardownConnection(disconnect: false, notifyVoiceNotReady: true)
        if isEnabled {
            scheduleReconnect()
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard isCurrent(peripheral), error == nil else { return }
        for service in peripheral.services ?? [] {
            switch service.uuid {
            case ATVVProtocol.serviceUUID:
                peripheral.discoverCharacteristics(
                    [ATVVProtocol.txUUID, ATVVProtocol.audioUUID, ATVVProtocol.controlUUID],
                    for: service
                )
            case ATVVProtocol.batteryServiceUUID:
                peripheral.discoverCharacteristics([ATVVProtocol.batteryLevelUUID], for: service)
            case ATVVProtocol.deviceInfoServiceUUID:
                peripheral.discoverCharacteristics([ATVVProtocol.modelNumberUUID], for: service)
            default:
                break
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard isCurrent(peripheral), error == nil else { return }

        if service.uuid == ATVVProtocol.batteryServiceUUID {
            if let ch = service.characteristics?.first(where: { $0.uuid == ATVVProtocol.batteryLevelUUID }) {
                batteryChar = ch
                if ch.properties.contains(.read) {
                    peripheral.readValue(for: ch)
                }
                if ch.properties.contains(.notify) || ch.properties.contains(.indicate) {
                    peripheral.setNotifyValue(true, for: ch)
                }
                scheduleBatteryRefresh()
            }
            return
        }

        if service.uuid == ATVVProtocol.deviceInfoServiceUUID {
            if let ch = service.characteristics?.first(where: { $0.uuid == ATVVProtocol.modelNumberUUID }),
               ch.properties.contains(.read) {
                peripheral.readValue(for: ch)
            }
            return
        }

        if service.uuid == ATVVProtocol.serviceUUID {
            for ch in service.characteristics ?? [] {
                switch ch.uuid {
                case ATVVProtocol.txUUID: txChar = ch
                case ATVVProtocol.audioUUID: audioChar = ch
                case ATVVProtocol.controlUUID: controlChar = ch
                default: break
                }
            }
            if let audioChar, let controlChar, txChar != nil {
                peripheral.setNotifyValue(true, for: audioChar)
                peripheral.setNotifyValue(true, for: controlChar)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard isCurrent(peripheral), error == nil else { return }
        if characteristic.uuid == ATVVProtocol.audioUUID {
            audioSubscribed = characteristic.isNotifying
        } else if characteristic.uuid == ATVVProtocol.controlUUID {
            controlSubscribed = characteristic.isNotifying
        }

        if audioSubscribed && controlSubscribed && !capsRequested {
            capsRequested = true
            writeTX(ATVVProtocol.getCapabilitiesV10)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard isCurrent(peripheral), error == nil, let data = characteristic.value else { return }

        switch characteristic.uuid {
        case ATVVProtocol.batteryLevelUUID:
            if let raw = data.first, raw <= 100 {
                lastBatteryRead = Date()
                DispatchQueue.main.async { [weak self] in
                    self?.onBatteryUpdate?(Int(raw))
                }
            }
        case ATVVProtocol.modelNumberUUID:
            if let modelStr = String(data: data, encoding: .utf8) {
                decoder.lowNibbleFirst = modelStr.uppercased().contains("ARN9")
            }
        case ATVVProtocol.controlUUID:
            handleControl(data)
        case ATVVProtocol.audioUUID:
            handleAudio(data)
        default:
            break
        }
    }

    // MARK: - ATVV Control & Audio State Machine

    private func writeTX(_ data: Data) {
        guard let p = peripheral, let tx = txChar, p.state == .connected else { return }
        let writeType: CBCharacteristicWriteType = tx.properties.contains(.writeWithoutResponse)
            ? .withoutResponse
            : .withResponse
        p.writeValue(data, for: tx, type: writeType)
    }

    private func handleControl(_ data: Data) {
        guard let op = data.first else { return }
        switch op {
        case 0x0B:
            guard let parsed = ATVVProtocol.Capabilities.parse(data) else { return }
            let wasReady = (caps != nil)
            caps = parsed
            accumulator = ATVVFrameAccumulator(frameSize: parsed.frameSize)
            if !wasReady {
                DispatchQueue.main.async { [weak self] in
                    self?.onVoiceReadyChange?(true)
                }
            }
            if micOpenPending && voiceEnabled {
                micOpenPending = false
                sendMicOpen()
            }

        case 0x08:
            // 用户按下遥控器物理语音键，请求开启音频流
            guard voiceEnabled else { return }
            if caps != nil {
                sendMicOpen()
            } else {
                micOpenPending = true
            }

        case 0x04:
            guard voiceEnabled else { return }
            sessionID = ATVVProtocol.parseStreamSessionID(data)
            streaming = true
            decoder.reset()
            pendingSync = nil
            frameFormatProbed = false
            headerMode = false
            probeBuffer.removeAll(keepingCapacity: true)
            waitingForResync = false
            accumulator = ATVVFrameAccumulator(frameSize: caps?.frameSize ?? 120)
            let rate = caps?.sampleRate ?? 16_000
            onVoiceStreamStart?(rate)

        case 0x0A:
            guard let sync = ATVVProtocol.parseSync(data) else { return }
            accumulator.reset()
            probeBuffer.removeAll(keepingCapacity: true)
            if waitingForResync {
                waitingForResync = false
                frameFormatProbed = false
            }
            pendingSync = sync

        case 0x00:
            // 仅处理流进行中的第一个 0x00，避免 MIC_CLOSE 引发乒乓循环
            guard streaming else { return }
            forceEndVoiceStream(sendClose: true)

        default:
            break
        }
    }

    private func sendMicOpen() {
        let ver = caps?.version ?? 0x0100
        let codec = caps?.selectedCodec ?? 0x02
        writeTX(ATVVProtocol.microphoneOpenCommand(version: ver, codec: codec))
    }

    private func forceEndVoiceStream(sendClose: Bool) {
        guard streaming else { return }
        streaming = false
        if sendClose {
            let ver = caps?.version ?? 0x0100
            writeTX(ATVVProtocol.microphoneCloseCommand(version: ver, sessionID: sessionID))
        }
        onVoiceStreamStop?()
        DispatchQueue.main.async { [weak self] in
            self?.onVoiceLevelUpdate?(0)
        }
    }

    private func handleAudio(_ data: Data) {
        guard streaming, !waitingForResync, !data.isEmpty else { return }
        let plainSize = caps?.frameSize ?? 120

        if !frameFormatProbed {
            probeBuffer.append(data)
            guard probeBuffer.count >= plainSize else { return }

            let headeredSize = plainSize + 6
            if probeBuffer.count == headeredSize
                || (probeBuffer.count % headeredSize == 0 && probeBuffer.count % plainSize != 0) {
                headerMode = true
                accumulator = ATVVFrameAccumulator(frameSize: headeredSize)
            } else if probeBuffer.count % plainSize == 0 {
                headerMode = false
                accumulator = ATVVFrameAccumulator(frameSize: plainSize)
            } else {
                logger.debug("ATVV frame length mismatch (\(self.probeBuffer.count) vs \(plainSize)), awaiting 0x0A resync")
                probeBuffer.removeAll(keepingCapacity: true)
                waitingForResync = true
                return
            }

            frameFormatProbed = true
            let seed = probeBuffer
            probeBuffer.removeAll(keepingCapacity: true)
            decodeAndEmit(accumulator.append(seed), plainSize: plainSize)
            return
        }

        decodeAndEmit(accumulator.append(data), plainSize: plainSize)
    }

    private func decodeAndEmit(_ frames: [Data], plainSize: Int) {
        for raw in frames {
            let payload: Data
            if headerMode && raw.count == plainSize + 6 {
                let bytes = [UInt8](raw)
                let pred = Int16(bitPattern: (UInt16(bytes[3]) << 8) | UInt16(bytes[4]))
                let step = Int(bytes[5])
                decoder.reset(predictor: Int(pred), stepIndex: step)
                pendingSync = nil
                payload = raw.subdata(in: (raw.startIndex + 6)..<raw.endIndex)
            } else {
                if let sync = pendingSync {
                    decoder.reset(predictor: Int(sync.predictor), stepIndex: sync.stepIndex)
                    pendingSync = nil
                }
                payload = raw
            }

            let pcm16 = decoder.decode(payload)
            let (floats, rms) = IMAADPCMDecoder.postProcessToFloat(pcm16, gainLinear: 2.0)
            if !floats.isEmpty {
                onVoicePCM?(floats)
                let now = CFAbsoluteTimeGetCurrent()
                if now - lastLevelDispatchTime >= 0.05 {
                    lastLevelDispatchTime = now
                    DispatchQueue.main.async { [weak self] in
                        self?.onVoiceLevelUpdate?(rms)
                    }
                }
            }
        }
    }
}
