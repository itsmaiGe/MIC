import Foundation
import CoreBluetooth

final class BatteryMonitor: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    var onBatteryUpdate: ((Int?) -> Void)?
    var onAuthorizationUpdate: ((CBManagerAuthorization) -> Void)?

    private let batteryServiceUUID = CBUUID(string: "180F")
    private let batteryLevelCharUUID = CBUUID(string: "2A19")

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var batteryChar: CBCharacteristic?

    private var targetUUID: UUID?
    private var isEnabled = false
    private var isNotifyingMode = false
    private var lastReadDate: Date?
    private var pollTimer: Timer?
    private var readTimeoutWork: DispatchWorkItem?

    deinit {
        stop(clearValue: false)
    }

    /// 仅在 HID 接入且未暂停时启动 BLE 电量读取
    func start(deviceUUID: UUID?) {
        targetUUID = deviceUUID
        isEnabled = true
        isNotifyingMode = false
        onAuthorizationUpdate?(CBManager.authorization)

        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main, options: [
                CBCentralManagerOptionShowPowerAlertKey: false
            ])
        } else if central?.state == .poweredOn {
            beginReadSession()
        }
    }

    /// HID 断开、用户暂停或应用退出时断开 BLE 连接
    func stop(clearValue: Bool) {
        isEnabled = false
        isNotifyingMode = false
        cancelPollTimer()
        cancelReadTimeout()
        disconnectCurrentPeripheral()
        if clearValue {
            lastReadDate = nil
            onBatteryUpdate?(nil)
        }
    }

    /// 打开菜单或设置窗口时调用：若非 Notify 订阅模式且距上次读数超过 1 分钟，触发一次只读刷新
    func refreshIfStale() {
        guard isEnabled, !isNotifyingMode else { return }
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
        if isEnabled && auth == .allowedAlways {
            if central == nil {
                central = CBCentralManager(delegate: self, queue: .main, options: [
                    CBCentralManagerOptionShowPowerAlertKey: false
                ])
            } else if central?.state == .poweredOn && !isNotifyingMode {
                beginReadSession()
            }
        }
    }

    // MARK: - Connection & Polling

    private func beginReadSession() {
        guard isEnabled, let central, central.state == .poweredOn else { return }

        // 若已在 Notify 模式下且保持连接，直接读一次即可
        if let p = peripheral, p.state == .connected, let ch = batteryChar {
            p.readValue(for: ch)
            return
        }

        // 不扫描：优先按 IOHID PhysicalDeviceUniqueID 找回，回退 retrieveConnectedPeripherals(180F)
        var found: CBPeripheral?
        if let uuid = targetUUID {
            found = central.retrievePeripherals(withIdentifiers: [uuid]).first
        }
        if found == nil {
            let connected = central.retrieveConnectedPeripherals(withServices: [batteryServiceUUID])
            if let uuid = targetUUID {
                found = connected.first(where: { $0.identifier == uuid }) ?? connected.first
            } else {
                found = connected.first
            }
        }

        guard let target = found else {
            onBatteryUpdate?(nil)
            schedulePollingFallback()
            return
        }

        disconnectCurrentPeripheral()
        peripheral = target
        target.delegate = self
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

    private func schedulePollingFallback() {
        cancelPollTimer()
        guard isEnabled, !isNotifyingMode else { return }
        // 30 分钟定时刷新
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            self?.beginReadSession()
        }
    }

    private func cancelPollTimer() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func scheduleReadTimeout() {
        cancelReadTimeout()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isEnabled, !self.isNotifyingMode else { return }
            self.disconnectCurrentPeripheral()
            self.schedulePollingFallback()
        }
        readTimeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
    }

    private func cancelReadTimeout() {
        readTimeoutWork?.cancel()
        readTimeoutWork = nil
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        onAuthorizationUpdate?(CBManager.authorization)
        guard isEnabled else { return }
        if central.state == .poweredOn {
            beginReadSession()
        } else {
            isNotifyingMode = false
            cancelPollTimer()
            cancelReadTimeout()
            disconnectCurrentPeripheral()
            if central.state == .unauthorized || central.state == .poweredOff || central.state == .unsupported {
                onBatteryUpdate?(nil)
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard isEnabled, peripheral == self.peripheral else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        peripheral.discoverServices([batteryServiceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral == self.peripheral else { return }
        cancelReadTimeout()
        self.peripheral = nil
        self.batteryChar = nil
        schedulePollingFallback()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral == self.peripheral else { return }
        cancelReadTimeout()
        let wasNotifying = isNotifyingMode
        isNotifyingMode = false
        self.peripheral = nil
        self.batteryChar = nil
        if isEnabled && wasNotifying {
            schedulePollingFallback()
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard isEnabled, error == nil,
              let service = peripheral.services?.first(where: { $0.uuid == batteryServiceUUID }) else {
            cancelReadTimeout()
            disconnectCurrentPeripheral()
            schedulePollingFallback()
            return
        }
        peripheral.discoverCharacteristics([batteryLevelCharUUID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard isEnabled, error == nil,
              let ch = service.characteristics?.first(where: { $0.uuid == batteryLevelCharUUID }),
              ch.properties.contains(.read) else {
            cancelReadTimeout()
            disconnectCurrentPeripheral()
            schedulePollingFallback()
            return
        }
        batteryChar = ch
        peripheral.readValue(for: ch)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value, let raw = data.first else {
            if !isNotifyingMode {
                cancelReadTimeout()
                disconnectCurrentPeripheral()
                schedulePollingFallback()
            }
            return
        }

        let level = Int(min(100, raw))
        lastReadDate = Date()
        onBatteryUpdate?(level)
        cancelReadTimeout()

        guard isEnabled else {
            disconnectCurrentPeripheral()
            return
        }

        if !isNotifyingMode {
            if characteristic.properties.contains(.notify) {
                peripheral.setNotifyValue(true, for: characteristic)
            } else {
                // 不支持 Notify：读完立即断开，转入降级轮询策略
                disconnectCurrentPeripheral()
                schedulePollingFallback()
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard isEnabled else {
            disconnectCurrentPeripheral()
            return
        }
        if error == nil && characteristic.isNotifying {
            isNotifyingMode = true
            cancelPollTimer()
        } else {
            isNotifyingMode = false
            disconnectCurrentPeripheral()
            schedulePollingFallback()
        }
    }
}
