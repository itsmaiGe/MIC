import Foundation
import CoreBluetooth

final class BatteryMonitor: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private enum State {
        case idle
        case connecting
        case discovering
        case reading
        case subscribing
        case notifying
        case polling
    }

    var onBatteryUpdate: ((Int?) -> Void)?
    var onAuthorizationUpdate: ((CBManagerAuthorization) -> Void)?

    private let batteryServiceUUID = CBUUID(string: "180F")
    private let batteryLevelCharUUID = CBUUID(string: "2A19")

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var batteryChar: CBCharacteristic?

    private var targetUUID: UUID?
    private var isEnabled = false
    private var state: State = .idle
    private var consecutiveFailures = 0
    private var lastReadDate: Date?
    private var pollTimer: Timer?
    private var retryWork: DispatchWorkItem?
    private var readTimeoutWork: DispatchWorkItem?

    deinit {
        stop(clearValue: false)
    }

    private var isSessionInFlight: Bool {
        switch state {
        case .connecting, .discovering, .reading, .subscribing:
            return true
        case .idle, .notifying, .polling:
            return false
        }
    }

    /// 仅在 HID 接入且未暂停时启动 BLE 电量读取
    func start(deviceUUID: UUID?) {
        let uuidChanged = (targetUUID != deviceUUID)
        targetUUID = deviceUUID
        isEnabled = true
        consecutiveFailures = 0
        onAuthorizationUpdate?(CBManager.authorization)

        if uuidChanged {
            cancelTimersAndWork()
            disconnectCurrentPeripheral()
            state = .idle
            lastReadDate = nil
            onBatteryUpdate?(nil)
        }

        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main, options: [
                CBCentralManagerOptionShowPowerAlertKey: false
            ])
        } else if central?.state == .poweredOn, !isSessionInFlight, state != .notifying {
            beginReadSession()
        }
    }

    /// HID 断开、用户暂停或应用退出时断开 BLE 连接
    func stop(clearValue: Bool) {
        isEnabled = false
        state = .idle
        consecutiveFailures = 0
        cancelTimersAndWork()
        disconnectCurrentPeripheral()
        if clearValue {
            lastReadDate = nil
            onBatteryUpdate?(nil)
        }
    }

    /// 打开窗口时调用：非 Notify 模式且数据超 1 分钟（或从未读到）时触发只读刷新
    func refreshIfStale() {
        guard isEnabled, state != .notifying, !isSessionInFlight else { return }
        if let last = lastReadDate, Date().timeIntervalSince(last) < 60 {
            return
        }
        guard let central, central.state == .poweredOn else { return }
        beginReadSession()
    }

    /// 权限刷新后重新检查蓝牙状态
    func refreshAuthorization() {
        let auth = CBManager.authorization
        onAuthorizationUpdate?(auth)
        guard isEnabled, auth == .allowedAlways else { return }
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main, options: [
                CBCentralManagerOptionShowPowerAlertKey: false
            ])
        } else if central?.state == .poweredOn, state == .idle || state == .polling {
            beginReadSession()
        }
    }

    // MARK: - Connection & Recovery

    private func beginReadSession() {
        guard isEnabled, !isSessionInFlight, let central, central.state == .poweredOn else { return }

        // 已在 Notify 模式下保持连接，直接读一次
        if state == .notifying, let p = peripheral, p.state == .connected, let ch = batteryChar {
            p.readValue(for: ch)
            return
        }

        // 严格只按目标设备 UUID 匹配，绝不误连其他蓝牙设备
        guard let uuid = targetUUID else {
            onBatteryUpdate?(nil)
            schedulePollingFallback()
            return
        }

        var found = central.retrievePeripherals(withIdentifiers: [uuid]).first
        if found == nil {
            let connected = central.retrieveConnectedPeripherals(withServices: [batteryServiceUUID])
            found = connected.first(where: { $0.identifier == uuid })
        }

        guard let target = found else {
            scheduleFailureRecovery()
            return
        }

        cancelRetryWork()
        disconnectCurrentPeripheral()
        peripheral = target
        target.delegate = self
        state = .connecting
        scheduleReadTimeout()
        central.connect(target, options: nil)
    }

    private func disconnectCurrentPeripheral() {
        if let p = peripheral {
            if let ch = batteryChar, ch.isNotifying, p.state == .connected {
                p.setNotifyValue(false, for: ch)
            }
            p.delegate = nil
            if p.state == .connected || p.state == .connecting {
                central?.cancelPeripheralConnection(p)
            }
        }
        peripheral = nil
        batteryChar = nil
    }

    private func scheduleFailureRecovery() {
        cancelReadTimeout()
        disconnectCurrentPeripheral()
        guard isEnabled else {
            state = .idle
            return
        }
        consecutiveFailures += 1
        if consecutiveFailures <= 2 {
            state = .polling
            cancelRetryWork()
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.isEnabled, !self.isSessionInFlight else { return }
                self.beginReadSession()
            }
            retryWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: work)
        } else {
            schedulePollingFallback()
        }
    }

    private func schedulePollingFallback() {
        cancelPollTimer()
        cancelRetryWork()
        guard isEnabled, state != .notifying else { return }
        state = .polling
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.consecutiveFailures = 0
            self.beginReadSession()
        }
    }

    private func cancelTimersAndWork() {
        cancelPollTimer()
        cancelRetryWork()
        cancelReadTimeout()
    }

    private func cancelPollTimer() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func cancelRetryWork() {
        retryWork?.cancel()
        retryWork = nil
    }

    private func scheduleReadTimeout() {
        cancelReadTimeout()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isEnabled, self.isSessionInFlight else { return }
            self.scheduleFailureRecovery()
        }
        readTimeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10.0, execute: work)
    }

    private func cancelReadTimeout() {
        readTimeoutWork?.cancel()
        readTimeoutWork = nil
    }

    private func isActivePeripheral(_ p: CBPeripheral) -> Bool {
        isEnabled && p === peripheral && p.identifier == targetUUID
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        onAuthorizationUpdate?(CBManager.authorization)
        guard isEnabled else { return }
        if central.state == .poweredOn {
            if !isSessionInFlight && state != .notifying {
                beginReadSession()
            }
        } else {
            state = .idle
            cancelTimersAndWork()
            disconnectCurrentPeripheral()
            if central.state == .unauthorized || central.state == .poweredOff || central.state == .unsupported {
                lastReadDate = nil
                onBatteryUpdate?(nil)
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard isActivePeripheral(peripheral) else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        state = .discovering
        peripheral.discoverServices([batteryServiceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral else { return }
        scheduleFailureRecovery()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral else { return }
        cancelReadTimeout()
        self.peripheral = nil
        self.batteryChar = nil
        if isEnabled {
            scheduleFailureRecovery()
        } else {
            state = .idle
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard isActivePeripheral(peripheral), error == nil,
              let service = peripheral.services?.first(where: { $0.uuid == batteryServiceUUID }) else {
            scheduleFailureRecovery()
            return
        }
        peripheral.discoverCharacteristics([batteryLevelCharUUID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard isActivePeripheral(peripheral), error == nil,
              service.uuid == batteryServiceUUID,
              let ch = service.characteristics?.first(where: { $0.uuid == batteryLevelCharUUID }),
              ch.properties.contains(.read) else {
            scheduleFailureRecovery()
            return
        }
        batteryChar = ch
        state = .reading
        peripheral.readValue(for: ch)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard isActivePeripheral(peripheral),
              characteristic === batteryChar || characteristic.uuid == batteryLevelCharUUID else {
            return
        }
        guard error == nil, let data = characteristic.value, let raw = data.first else {
            if state != .notifying {
                scheduleFailureRecovery()
            }
            return
        }

        // 忽略非法电量值（> 100）
        guard raw <= 100 else {
            if state != .notifying {
                scheduleFailureRecovery()
            }
            return
        }

        consecutiveFailures = 0
        lastReadDate = Date()
        onBatteryUpdate?(Int(raw))
        cancelReadTimeout()

        if state != .notifying {
            if characteristic.properties.contains(.notify) {
                state = .subscribing
                scheduleReadTimeout()
                peripheral.setNotifyValue(true, for: characteristic)
            } else {
                disconnectCurrentPeripheral()
                schedulePollingFallback()
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard isActivePeripheral(peripheral),
              characteristic === batteryChar || characteristic.uuid == batteryLevelCharUUID else {
            return
        }
        cancelReadTimeout()
        if error == nil && characteristic.isNotifying {
            state = .notifying
            cancelPollTimer()
            cancelRetryWork()
        } else {
            disconnectCurrentPeripheral()
            schedulePollingFallback()
        }
    }
}
