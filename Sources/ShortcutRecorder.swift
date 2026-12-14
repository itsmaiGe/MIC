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
        onCapture: @escaping (ShortcutSpec) -> Void,
        onCancel: @escaping () -> Void
    ) {
        stop()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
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

        // 不监听 NSWindow.didResignKeyNotification，避免在 Popover 内触发菜单关闭时误取消录制；
        // 应用失焦或 Popover 关闭时自然取消。
        let nc = NotificationCenter.default
        let obs = nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stop()
            onCancel()
        }
        focusObservers = [obs]
    }

    func stop() {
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
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "keyboard")
                .font(.caption)
                .foregroundStyle(Color.accentColor)
            Text("请按下快捷键…")
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(action: onCancel) {
                Image(systemName: "xmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("取消录制")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.accentColor.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.accentColor.opacity(0.65), lineWidth: 1)
                )
        )
    }
}
