import Foundation
import AppKit
import ApplicationServices

final class EventInjector {
    private let queue = DispatchQueue(label: "com.local.MIC.injector", qos: .userInteractive)
    private let genLock = NSLock()
    private var generation: UInt64 = 0

    /// 暂停、断开、开始录制或权限撤销时调用，使尚未执行的排队动作失效
    func invalidatePending() {
        genLock.lock()
        generation &+= 1
        genLock.unlock()
    }

    private func currentGeneration() -> UInt64 {
        genLock.lock()
        defer { genLock.unlock() }
        return generation
    }

    func perform(_ action: KeyAction) {
        guard action != .none && action != .fn else { return }
        let gen = currentGeneration()
        queue.async {
            guard self.currentGeneration() == gen else { return }
            // CGPreflightPostEventAccess() 会在进程内永久缓存首次 false，必须以 AXIsProcessTrusted() 实时状态为准
            guard AXIsProcessTrusted() || CGPreflightPostEventAccess() else { return }
            switch action {
            case .none, .fn:
                return
            case .shortcut(let spec):
                self.postShortcut(spec)
            case .rightClick(let mode):
                self.postRightClick(mode)
            case .system(let sysAction):
                self.postSystemAction(sysAction)
            case .media(let mediaAction):
                self.postMediaAction(mediaAction)
            }
        }
    }

    // MARK: - Keyboard Shortcut (Private Event Source + Explicit Flags)

    private func postShortcut(_ spec: ShortcutSpec, extraFlags: CGEventFlags = []) {
        guard let src = CGEventSource(stateID: .privateState) else { return }
        let mods = spec.modifiers
        let fullFlags = spec.cgEventFlags.union(extraFlags)

        if mods.isEmpty {
            guard let down = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(spec.keyCode), keyDown: true),
                  let up = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(spec.keyCode), keyDown: false) else {
                return
            }
            down.flags = fullFlags
            up.flags = fullFlags
            down.post(tap: .cghidEventTap)
            usleep(6_000)
            up.post(tap: .cghidEventTap)
            return
        }

        // 按真实顺序按下修饰键 -> 主键按下/松开 -> 逆序松开修饰键（确保已开始组合键必定配对抬起）
        var activeFlags = extraFlags
        for mod in mods {
            activeFlags.insert(mod.cgFlag)
            if let modDown = CGEvent(keyboardEventSource: src, virtualKey: mod.virtualKeyCode, keyDown: true) {
                modDown.flags = activeFlags
                modDown.post(tap: .cghidEventTap)
            }
        }
        usleep(6_000)

        if let down = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(spec.keyCode), keyDown: true),
           let up = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(spec.keyCode), keyDown: false) {
            down.flags = fullFlags
            up.flags = fullFlags
            down.post(tap: .cghidEventTap)
            usleep(10_000)
            up.post(tap: .cghidEventTap)
        }
        usleep(6_000)

        for mod in mods.reversed() {
            activeFlags.remove(mod.cgFlag)
            if let modUp = CGEvent(keyboardEventSource: src, virtualKey: mod.virtualKeyCode, keyDown: false) {
                modUp.flags = activeFlags
                modUp.post(tap: .cghidEventTap)
            }
        }
    }

    // MARK: - System Actions (Standard Public CGEvent Only)

    private func postSystemAction(_ action: SystemAction) {
        switch action {
        case .showDesktop:
            // 系统默认快捷键：Fn+F11
            postShortcut(ShortcutSpec(keyCode: 103), extraFlags: [.maskSecondaryFn])
        case .missionControl:
            // 系统默认快捷键：Control+↑
            postShortcut(ShortcutSpec(keyCode: 126, modifiers: [.control]), extraFlags: [.maskSecondaryFn, .maskNumericPad])
        case .appSwitch:
            postShortcut(ShortcutSpec(keyCode: 48, modifiers: [.command]))
        }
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
            usleep(10_000)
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
        usleep(10_000)
        post(down: false)
    }
}
