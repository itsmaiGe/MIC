import Foundation
import IOKit
import IOKit.hid
import os

final class HIDRemote {
    static let vendorID = 0x2717
    static let productID = 0x32B8

    var onConnectionChange: ((Bool, UUID?) -> Void)?
    var onKeyEvent: ((RemoteKey, Bool) -> Void)?
    var onOpenStateChange: ((Bool, String?) -> Void)?

    private struct DeviceState {
        let device: IOHIDDevice
        let buffer: UnsafeMutablePointer<UInt8>
        let bufferLength: Int
        let uuid: UUID?
        var previousUsages: Set<UInt16> = []
    }

    private let logger = Logger(subsystem: "com.local.MIC", category: "HIDRemote")
    private var manager: IOHIDManager?
    private var devices: [UInt: DeviceState] = [:]
    private var activeDeviceKey: UInt?
    private var runGeneration: UInt64 = 0

    deinit {
        stop()
    }

    var isOpen: Bool {
        manager != nil
    }

    @discardableResult
    func start() -> Bool {
        if manager != nil {
            return true
        }

        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDVendorIDKey: HIDRemote.vendorID,
            kIOHIDProductIDKey: HIDRemote.productID,
        ]
        IOHIDManagerSetDeviceMatching(mgr, matching as CFDictionary)

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(mgr, { context, result, _, device in
            guard result == kIOReturnSuccess, let context else { return }
            let remote = Unmanaged<HIDRemote>.fromOpaque(context).takeUnretainedValue()
            remote.handleDeviceMatched(device)
        }, ctx)

        IOHIDManagerRegisterDeviceRemovalCallback(mgr, { context, result, _, device in
            guard result == kIOReturnSuccess, let context else { return }
            let remote = Unmanaged<HIDRemote>.fromOpaque(context).takeUnretainedValue()
            remote.handleDeviceRemoved(device)
        }, ctx)

        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        let ret = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        guard ret == kIOReturnSuccess else {
            // 打开失败时立即清理，不保存失效 manager，以便授权恢复后可重新打开
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            let msg = (ret == kIOReturnNotPermitted)
                ? "无法监听遥控器按键（缺少输入监控权限）"
                : "HID 设备监听启动失败（错误码 \(ret)）"
            logger.warning("IOHIDManagerOpen failed: \(ret)")
            onOpenStateChange?(false, msg)
            return false
        }

        runGeneration &+= 1
        manager = mgr
        onOpenStateChange?(true, nil)
        return true
    }

    func stop() {
        runGeneration &+= 1
        releaseAllPressedKeys()

        for (_, state) in devices {
            IOHIDDeviceRegisterInputReportCallback(state.device, state.buffer, state.bufferLength, nil, nil)
            state.buffer.deallocate()
        }
        devices.removeAll()
        activeDeviceKey = nil

        if let mgr = manager {
            IOHIDManagerRegisterDeviceMatchingCallback(mgr, nil, nil)
            IOHIDManagerRegisterDeviceRemovalCallback(mgr, nil, nil)
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            manager = nil
        }
    }

    private func deviceKey(for device: IOHIDDevice) -> UInt {
        UInt(bitPattern: Unmanaged.passUnretained(device).toOpaque())
    }

    private func handleDeviceMatched(_ device: IOHIDDevice) {
        let key = deviceKey(for: device)
        guard devices[key] == nil else { return }

        let maxLen = max(128, (IOHIDDeviceGetProperty(device, kIOHIDMaxInputReportSizeKey as CFString) as? Int) ?? 128)
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: maxLen)
        buf.initialize(repeating: 0, count: maxLen)

        let uuidStr = IOHIDDeviceGetProperty(device, kIOHIDPhysicalDeviceUniqueIDKey as CFString) as? String
        let uuid = uuidStr.flatMap(UUID.init(uuidString:))

        devices[key] = DeviceState(device: device, buffer: buf, bufferLength: maxLen, uuid: uuid)
        if activeDeviceKey == nil {
            activeDeviceKey = key
        }

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(device, buf, maxLen, { context, result, sender, _, reportID, report, reportLength in
            guard result == kIOReturnSuccess, let context, let sender else { return }
            let remote = Unmanaged<HIDRemote>.fromOpaque(context).takeUnretainedValue()
            let dev = Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue()
            remote.handleInputReport(device: dev, reportID: reportID, report: report, length: reportLength)
        }, ctx)

        if activeDeviceKey == key {
            onConnectionChange?(true, uuid)
        }
    }

    private func handleDeviceRemoved(_ device: IOHIDDevice) {
        let key = deviceKey(for: device)
        guard let removed = devices.removeValue(forKey: key) else { return }

        IOHIDDeviceRegisterInputReportCallback(removed.device, removed.buffer, removed.bufferLength, nil, nil)
        removed.buffer.deallocate()

        if activeDeviceKey == key {
            for usage in removed.previousUsages {
                if let remoteKey = RemoteKey.fromUsage(usage) {
                    onKeyEvent?(remoteKey, false)
                }
            }
            if let nextEntry = devices.first {
                activeDeviceKey = nextEntry.key
                onConnectionChange?(true, nextEntry.value.uuid)
            } else {
                activeDeviceKey = nil
                onConnectionChange?(false, nil)
            }
        }
    }

    private func releaseAllPressedKeys() {
        guard let activeKey = activeDeviceKey, var state = devices[activeKey] else { return }
        let held = state.previousUsages
        state.previousUsages.removeAll()
        devices[activeKey] = state
        for usage in held {
            if let key = RemoteKey.fromUsage(usage) {
                onKeyEvent?(key, false)
            }
        }
    }

    private func handleInputReport(
        device: IOHIDDevice,
        reportID: UInt32,
        report: UnsafeMutablePointer<UInt8>,
        length: CFIndex
    ) {
        guard manager != nil else { return }
        let key = deviceKey(for: device)
        guard key == activeDeviceKey, var state = devices[key] else { return }
        guard reportID == 1, length >= 6 else { return }

        let bytes = UnsafeBufferPointer(start: report, count: Int(length))
        let offset = (length >= 7 && bytes[0] == 0x01) ? 1 : 0

        var currentUsages: Set<UInt16> = []
        for i in 0..<3 {
            let base = offset + i * 2
            guard base + 1 < bytes.count else { break }
            let code = UInt16(bytes[base]) | (UInt16(bytes[base + 1]) << 8)
            if code != 0 {
                currentUsages.insert(code)
            }
        }

        // 按设备独立做前后帧差分，过滤 macOS 27 重复报告
        let pressed = currentUsages.subtracting(state.previousUsages)
        let released = state.previousUsages.subtracting(currentUsages)
        state.previousUsages = currentUsages
        devices[key] = state

        for usage in pressed {
            if let remoteKey = RemoteKey.fromUsage(usage) {
                onKeyEvent?(remoteKey, true)
            } else {
                logger.debug("Ignoring unknown HID usage 0x\(String(usage, radix: 16))")
            }
        }
        for usage in released {
            if let remoteKey = RemoteKey.fromUsage(usage) {
                onKeyEvent?(remoteKey, false)
            }
        }
    }
}
