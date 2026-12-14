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

        let nc = NotificationCenter.default
        let obs1 = nc.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stop()
            onCancel()
        }
        let obs2 = nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stop()
            onCancel()
        }
        focusObservers = [obs1, obs2]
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
            Text("请按下快捷键…")
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Button("取消", action: onCancel)
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(Color.accentColor.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(Color.accentColor.opacity(0.6), lineWidth: 1)
                )
        )
    }
}
