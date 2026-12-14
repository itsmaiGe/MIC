import Foundation
import AppKit
import ApplicationServices

final class EventInjector {
    private typealias CoreDockSendNotificationFunc = @convention(c) (CFString, UnsafeMutableRawPointer?) -> Int32

    private static let coreDockSendNotification: CoreDockSendNotificationFunc? = {
        let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        guard let handle = dlopen(path, RTLD_LAZY),
              let sym = dlsym(handle, "CoreDockSendNotification") else {
            return nil
        }
        return unsafeBitCast(sym, to: CoreDockSendNotificationFunc.self)
    }()

    private let queue = DispatchQueue(label: "com.local.MIC.injector", qos: .userInteractive)

    func perform(_ action: KeyAction) {
        switch action {
        case .none, .fn:
            return
        case .shortcut(let spec):
            queue.async { self.postShortcut(spec) }
        case .rightClick(let mode):
            queue.async { self.postRightClick(mode) }
        case .system(let sysAction):
            queue.async { self.postSystemAction(sysAction) }
        case .media(let mediaAction):
            queue.async { self.postMediaAction(mediaAction) }
        }
    }

    // MARK: - Keyboard Shortcut (Private Event Source + Explicit Flags)

    private func postShortcut(_ spec: ShortcutSpec) {
        guard let src = CGEventSource(stateID: .privateState) else { return }
        let mods = spec.modifiers
        let fullFlags = spec.cgEventFlags

        if mods.isEmpty {
            guard let down = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(spec.keyCode), keyDown: true),
                  let up = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(spec.keyCode), keyDown: false) else {
                return
            }
            down.flags = []
            up.flags = []
            down.post(tap: .cghidEventTap)
            usleep(8_000)
            up.post(tap: .cghidEventTap)
            return
        }

        // 按真实按键顺序先按下修饰键 -> 主键按下/松开 -> 逆序松开修饰键，避免按住 Fn 串键
        var activeFlags: CGEventFlags = []
        for mod in mods {
            activeFlags.insert(mod.cgFlag)
            if let modDown = CGEvent(keyboardEventSource: src, virtualKey: mod.virtualKeyCode, keyDown: true) {
                modDown.flags = activeFlags
                modDown.post(tap: .cghidEventTap)
            }
        }
        usleep(8_000)

        if let down = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(spec.keyCode), keyDown: true),
           let up = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(spec.keyCode), keyDown: false) {
            down.flags = fullFlags
            up.flags = fullFlags
            down.post(tap: .cghidEventTap)
            usleep(12_000)
            up.post(tap: .cghidEventTap)
        }
        usleep(8_000)

        for mod in mods.reversed() {
            activeFlags.remove(mod.cgFlag)
            if let modUp = CGEvent(keyboardEventSource: src, virtualKey: mod.virtualKeyCode, keyDown: false) {
                modUp.flags = activeFlags
                modUp.post(tap: .cghidEventTap)
            }
        }
    }

    // MARK: - System Actions

    private func postSystemAction(_ action: SystemAction) {
        switch action {
        case .showDesktop:
            if !sendDockNotification("com.apple.showdesktop.awake") {
                postShortcut(ShortcutSpec(keyCode: 103)) // F11 回退
            }
        case .missionControl:
            if !sendDockNotification("com.apple.expose.awake") {
                postShortcut(ShortcutSpec(keyCode: 126, modifiers: [.control])) // Ctrl+↑ 回退
            }
        case .appSwitch:
            // 按真实修饰键顺序发 Cmd+Tab
            postShortcut(ShortcutSpec(keyCode: 48, modifiers: [.command]))
        }
    }

    private func sendDockNotification(_ name: String) -> Bool {
        guard let fn = EventInjector.coreDockSendNotification else { return false }
        return fn(name as CFString, nil) == 0
    }

    // MARK: - Right Click

    private func postRightClick(_ mode: RightClickMode) {
        switch mode {
        case .contextKey:
            postShortcut(ShortcutSpec(keyCode: 110))
        case .mouseCursor:
            guard let src = CGEventSource(stateID: .privateState),
                  let probe = CGEvent(source: nil) else { return }
            let pos = probe.location
            guard let down = CGEvent(mouseEventSource: src, mouseType: .rightMouseDown, mouseCursorPosition: pos, mouseButton: .right),
                  let up = CGEvent(mouseEventSource: src, mouseType: .rightMouseUp, mouseCursorPosition: pos, mouseButton: .right) else {
                return
            }
            down.flags = []
            up.flags = []
            down.post(tap: .cghidEventTap)
            usleep(12_000)
            up.post(tap: .cghidEventTap)
        }
    }

    // MARK: - Media Keys

    private func postMediaAction(_ action: MediaAction) {
        let keyType = action.nxKeyType
        func post(down: Bool) {
            let stateFlags: Int = down ? 0xA00 : 0xB00
            let data1 = Int((Int(keyType) << 16) | stateFlags)
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(stateFlags)),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
        post(down: true)
        usleep(12_000)
        post(down: false)
    }
}
