import Foundation
import IOKit
import IOKit.hid
import os

final class HIDRemote {
    static let vendorID = 0x2717
    static let productID = 0x32B8

    var onConnectionChange: ((Bool, UUID?) -> Void)?
    var onKeyEvent: ((RemoteKey, Bool) -> Void)?

    private let logger = Logger(subsystem: "com.local.MIC", category: "HIDRemote")
    private var manager: IOHIDManager?
    private var deviceBuffers: [IOHIDDevice: UnsafeMutablePointer<UInt8>] = [:]
    private var prevUsages: Set<UInt16> = []

    deinit {
        stop()
    }

    func start() {
        guard manager == nil else { return }
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDVendorIDKey: HIDRemote.vendorID,
            kIOHIDProductIDKey: HIDRemote.productID,
        ]
        IOHIDManagerSetDeviceMatching(mgr, matching as CFDictionary)

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(mgr, { context, _, _, device in
            guard let context else { return }
            let remote = Unmanaged<HIDRemote>.fromOpaque(context).takeUnretainedValue()
            remote.handleDeviceMatched(device)
        }, ctx)

        IOHIDManagerRegisterDeviceRemovalCallback(mgr, { context, _, _, device in
            guard let context else { return }
            let remote = Unmanaged<HIDRemote>.fromOpaque(context).takeUnretainedValue()
            remote.handleDeviceRemoved(device)
        }, ctx)

        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let ret = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        if ret != kIOReturnSuccess {
            logger.warning("IOHIDManagerOpen failed with code \(ret)")
        }
        manager = mgr
    }

    func stop() {
        releaseAllPressedKeys()
        if let mgr = manager {
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            manager = nil
        }
        for (_, buf) in deviceBuffers {
            buf.deallocate()
        }
        deviceBuffers.removeAll()
    }

    private func handleDeviceMatched(_ device: IOHIDDevice) {
        if deviceBuffers[device] != nil {
            return
        }
        let maxLen = max(128, (IOHIDDeviceGetProperty(device, kIOHIDMaxInputReportSizeKey as CFString) as? Int) ?? 128)
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: maxLen)
        buf.initialize(repeating: 0, count: maxLen)
        deviceBuffers[device] = buf

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(device, buf, maxLen, { context, _, _, _, reportID, report, reportLength in
            guard let context else { return }
            let remote = Unmanaged<HIDRemote>.fromOpaque(context).takeUnretainedValue()
            remote.handleInputReport(reportID: reportID, report: report, length: reportLength)
        }, ctx)

        let uuidStr = IOHIDDeviceGetProperty(device, kIOHIDPhysicalDeviceUniqueIDKey as CFString) as? String
        let uuid = uuidStr.flatMap(UUID.init(uuidString:))
        onConnectionChange?(true, uuid)
    }

    private func handleDeviceRemoved(_ device: IOHIDDevice) {
        if let buf = deviceBuffers.removeValue(forKey: device) {
            buf.deallocate()
        }
        if deviceBuffers.isEmpty {
            releaseAllPressedKeys()
            onConnectionChange?(false, nil)
        }
    }

    private func releaseAllPressedKeys() {
        let held = prevUsages
        prevUsages.removeAll()
        for usage in held {
            if let key = RemoteKey.fromUsage(usage) {
                onKeyEvent?(key, false)
            }
        }
    }

    private func handleInputReport(reportID: UInt32, report: UnsafeMutablePointer<UInt8>, length: CFIndex) {
        // 仅处理 Report ID 1（3 × 16 位键码数组）
        guard reportID == 1, length >= 6 else { return }
        let bytes = UnsafeBufferPointer(start: report, count: Int(length))

        let offset: Int
        if length >= 7 && bytes[0] == 0x01 {
            offset = 1
        } else {
            offset = 0
        }

        var currentUsages: Set<UInt16> = []
        for i in 0..<3 {
            let base = offset + i * 2
            guard base + 1 < bytes.count else { break }
            let code = UInt16(bytes[base]) | (UInt16(bytes[base + 1]) << 8)
            if code != 0 {
                currentUsages.insert(code)
            }
        }

        // 前后帧差分：天然过滤 macOS 27 重复上报，仅在真实按下/松开时发出事件
        let pressed = currentUsages.subtracting(prevUsages)
        let released = prevUsages.subtracting(currentUsages)
        prevUsages = currentUsages

        for usage in pressed {
            if let key = RemoteKey.fromUsage(usage) {
                onKeyEvent?(key, true)
            } else {
                logger.debug("Ignoring unknown HID usage 0x\(String(usage, radix: 16))")
            }
        }
        for usage in released {
            if let key = RemoteKey.fromUsage(usage) {
                onKeyEvent?(key, false)
            }
        }
    }
}
