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
    private var armWorkItem: DispatchWorkItem?

    deinit {
        stop()
    }

    func start(
        targetWindow: NSWindow?,
        onCapture: @escaping (ShortcutSpec) -> Void,
        onCancel: @escaping () -> Void
    ) {
        stop()

        // 等菜单完全关闭、目标窗口重新成为 keyWindow 后开始监听，避免菜单收起触发误取消
        let arm = DispatchWorkItem { [weak self, weak targetWindow] in
            guard let self else { return }
            self.armWorkItem = nil

            self.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self, weak targetWindow] event in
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
                for name in [
                    NSWindow.didResignKeyNotification,
                    NSWindow.willMiniaturizeNotification,
                    NSWindow.willCloseNotification,
                ] {
                    observers.append(
                        nc.addObserver(forName: name, object: win, queue: .main) { [weak self] _ in
                            self?.stop()
                            onCancel()
                        }
                    )
                }
            }
            self.focusObservers = observers
        }
        armWorkItem = arm
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: arm)
    }

    func stop() {
        armWorkItem?.cancel()
        armWorkItem = nil
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        let nc = NotificationCenter.default
        for obs in focusObservers {
            nc.removeObserver(obs)
        }
        focusObservers.removeAll()
    }
}

struct ShortcutRecorderInlineView: View {
    @Environment(\.colorScheme) private var colorScheme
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
        .floatingGlassSurface(
            in: RoundedRectangle(cornerRadius: 12, style: .continuous),
            colorScheme: colorScheme
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.32), lineWidth: 0.9)
        )
    }
}
