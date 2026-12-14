import Foundation
import AppKit
import SwiftUI

final class ShortcutRecorderController {
    private static let modifierOnlyKeyCodes: Set<UInt16> = [
        54, 55, // Right/Left Command
        56, 60, // Left/Right Shift
        57,     // Caps Lock
        58, 61, // Left/Right Option
        59, 62, // Left/Right Control
        63,     // Fn
    ]

    private var keyMonitor: Any?
    private var focusObservers: [NSObjectProtocol] = []

    deinit {
        stop()
    }

    func start(
        targetWindow: NSWindow?,
        onCapture: @escaping (ShortcutSpec) -> Void,
        onCancel: @escaping () -> Void
    ) {
        stop()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self, weak targetWindow] event in
            guard let self else { return event }
            if let win = targetWindow {
                guard event.window === win, win.isKeyWindow else {
                    return event
                }
            }
            if event.isARepeat {
                return nil
            }
            let code = event.keyCode
            if ShortcutRecorderController.modifierOnlyKeyCodes.contains(code) {
                return nil
            }
            let mods = ShortcutModifier.from(eventFlags: event.modifierFlags)
            // 裸 Esc 取消录制；带修饰键（如 ⌘Esc）正常捕获
            if code == 53 && mods.isEmpty {
                self.stop()
                onCancel()
                return nil
            }
            let spec = ShortcutSpec(keyCode: code, modifiers: mods)
            self.stop()
            onCapture(spec)
            return nil
        }

        let nc = NotificationCenter.default
        var observers: [NSObjectProtocol] = []
        observers.append(
            nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.stop()
                onCancel()
            }
        )
        if let win = targetWindow {
            for name in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification] {
                observers.append(
                    nc.addObserver(forName: name, object: win, queue: .main) { [weak self] _ in
                        self?.stop()
                        onCancel()
                    }
                )
            }
        }
        focusObservers = observers
    }

    func stop() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        let nc = NotificationCenter.default
        for obs in focusObservers {
            nc.removeObserver(obs)
        }
        focusObservers.removeAll()
    }
}

struct ShortcutRecorderInlineView: View {
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color.primary)
                .frame(width: 6, height: 6)
            Text("请按下快捷键…")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .overlay {
                    FirstClickHitButton(cornerRadius: 11, tooltip: "取消录制", hoverAlpha: 0.08, action: onCancel)
                }
        }
        .padding(.leading, 12)
        .padding(.trailing, 6)
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .glassEffect(.regular, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.32), lineWidth: 0.9)
        )
    }
}
