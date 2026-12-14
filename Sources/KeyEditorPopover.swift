import SwiftUI
import AppKit

/// 特写模式右侧的液态玻璃按键编辑卡
struct KeyFocusEditorCard: View {
    let key: RemoteKey
    let controller: AppController

    var body: some View {
        let model = controller.model
        let binding = model.config.binding(for: key)
        let isDefault = (binding == AppConfig.defaultBinding(for: key))
        let isRecordingSingle = (model.recorderTarget == RecorderTarget(key: key, slot: .single))
        let isRecordingDouble = (model.recorderTarget == RecorderTarget(key: key, slot: .double))
        let isRecordingAny = model.isRecordingShortcut

        VStack(alignment: .leading, spacing: 14) {
            // Header: circular back button + key icon & title
            HStack(spacing: 8) {
                Button {
                    controller.closeEditor()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .background(
                            Circle()
                                .fill(Color.primary.opacity(0.07))
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6)
                                )
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("返回总览 (Esc)")

                HStack(spacing: 6) {
                    Image(systemName: RemoteLayout.symbolName(for: key))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    Text(key.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                }

                Spacer(minLength: 4)
            }

            Divider()
                .opacity(0.16)

            // Single press
            VStack(alignment: .leading, spacing: 6) {
                Text("单按")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                if isRecordingSingle {
                    ShortcutRecorderInlineView {
                        controller.cancelShortcutRecording()
                    }
                } else {
                    HStack(spacing: 6) {
                        ActionPickerField(
                            current: binding.single,
                            allowFn: true,
                            isDoubleSlot: false,
                            isEnabled: !isRecordingAny,
                            onSelect: { action in
                                controller.updateAction(for: key, slot: .single, action: action)
                            },
                            onStartRecord: {
                                controller.startShortcutRecording(for: key, slot: .single)
                            }
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)

                        quickRecordButton(
                            disabled: isRecordingAny,
                            tooltip: "直接录制单按快捷键"
                        ) {
                            controller.startShortcutRecording(for: key, slot: .single)
                        }
                    }
                }
            }

            // Double click
            VStack(alignment: .leading, spacing: 6) {
                Text("双击")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                if isRecordingDouble {
                    ShortcutRecorderInlineView {
                        controller.cancelShortcutRecording()
                    }
                } else {
                    HStack(spacing: 6) {
                        ActionPickerField(
                            current: binding.double,
                            allowFn: false,
                            isDoubleSlot: true,
                            isEnabled: !binding.isFn && !isRecordingAny,
                            onSelect: { action in
                                controller.updateAction(for: key, slot: .double, action: action)
                            },
                            onStartRecord: {
                                controller.startShortcutRecording(for: key, slot: .double)
                            }
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)

                        quickRecordButton(
                            disabled: binding.isFn || isRecordingAny,
                            tooltip: "直接录制双击快捷键"
                        ) {
                            controller.startShortcutRecording(for: key, slot: .double)
                        }
                    }
                }
            }

            // Repeat on hold
            HStack {
                Text("长按连发")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.primary)
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: { binding.repeatOnHold },
                        set: { controller.updateRepeat(for: key, enabled: $0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .disabled(!binding.canRepeat || isRecordingAny)
            .opacity(binding.canRepeat ? 1.0 : 0.42)

            // Contextual note
            if binding.isFn {
                Text("Fn 由系统直接处理")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else if binding.double != .none {
                Text("设了双击时，单按延迟约 \(model.config.timing.doubleClickMs)ms")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Divider()
                .opacity(0.16)

            // Footer: reset this key
            HStack {
                Spacer()
                Button("恢复此键默认") {
                    controller.resetKey(key)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isDefault || isRecordingAny ? Color.secondary.opacity(0.45) : Color.accentColor)
                .disabled(isDefault || isRecordingAny)
            }
        }
        .padding(16)
        .frame(width: RemoteLayout.focusEditorWidth)
        .glassEffect(.regular, in: .rect(cornerRadius: RemoteLayout.editorCornerRadius, style: .continuous))
        .onDisappear {
            controller.cancelShortcutRecording()
        }
    }

    private func quickRecordButton(
        disabled: Bool,
        tooltip: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: "keyboard")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(disabled ? Color.secondary.opacity(0.45) : Color.primary.opacity(0.82))
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.065))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.75)
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1.0)
        .help(tooltip)
    }
}

// MARK: - Full-Area Clickable Native Action Picker (100% Hit Box + Hover + Checkmark Menu)

private struct ActionPickerField: NSViewRepresentable {
    let current: KeyAction
    let allowFn: Bool
    let isDoubleSlot: Bool
    let isEnabled: Bool
    let onSelect: (KeyAction) -> Void
    let onStartRecord: () -> Void

    func makeNSView(context: Context) -> ActionPickerNSView {
        let view = ActionPickerNSView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ nsView: ActionPickerNSView, context: Context) {
        nsView.configure(
            current: current,
            allowFn: allowFn,
            isDoubleSlot: isDoubleSlot,
            isEnabled: isEnabled,
            onSelect: onSelect,
            onStartRecord: onStartRecord
        )
    }
}

final class ActionPickerNSView: NSView {
    private var currentAction: KeyAction = .none
    private var allowFn: Bool = false
    private var isDoubleSlot: Bool = false
    private var isControlEnabled: Bool = true
    private var onSelect: ((KeyAction) -> Void)?
    private var onStartRecord: (() -> Void)?

    private let titleLabel = NSTextField(labelWithString: "")
    private let chevronView = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isMenuOpen = false

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75

        titleLabel.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let chevronCfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
        chevronView.image = NSImage(systemSymbolName: "chevron.up.chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(chevronCfg)
        chevronView.contentTintColor = .secondaryLabelColor
        chevronView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(titleLabel)
        addSubview(chevronView)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevronView.leadingAnchor, constant: -6),

            chevronView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            chevronView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        refreshAppearance()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(
        current: KeyAction,
        allowFn: Bool,
        isDoubleSlot: Bool,
        isEnabled: Bool,
        onSelect: @escaping (KeyAction) -> Void,
        onStartRecord: @escaping () -> Void
    ) {
        self.currentAction = current
        self.allowFn = allowFn
        self.isDoubleSlot = isDoubleSlot
        self.isControlEnabled = isEnabled
        self.onSelect = onSelect
        self.onStartRecord = onStartRecord

        titleLabel.stringValue = current.displayTitle(isDoubleSlot: isDoubleSlot)
        titleLabel.textColor = (current == .none) ? .secondaryLabelColor : .labelColor
        alphaValue = isEnabled ? 1.0 : 0.42
        if !isEnabled {
            isHovered = false
        }
        refreshAppearance()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard isControlEnabled else { return }
        isHovered = true
        refreshAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        refreshAppearance()
    }

    override func mouseDown(with event: NSEvent) {
        guard isControlEnabled else { return }
        isMenuOpen = true
        refreshAppearance()

        let menu = buildMenu()
        menu.minimumWidth = max(bounds.width, 168)
        let anchor = NSPoint(x: 0, y: bounds.height + 4)
        menu.popUp(positioning: nil, at: anchor, in: self)

        isMenuOpen = false
        isHovered = bounds.contains(convert(window?.mouseLocationOutsideOfEventStream ?? .zero, from: nil))
        refreshAppearance()
    }

    private func refreshAppearance() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let fillAlpha: CGFloat
            let borderAlpha: CGFloat
            if isMenuOpen {
                fillAlpha = 0.14
                borderAlpha = 0.30
            } else if isHovered && isControlEnabled {
                fillAlpha = 0.105
                borderAlpha = 0.24
            } else {
                fillAlpha = 0.065
                borderAlpha = 0.15
            }
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(fillAlpha).cgColor
            layer?.borderColor = NSColor.labelColor.withAlphaComponent(borderAlpha).cgColor
        }
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        let recordItem = NSMenuItem(title: "录制快捷键…", action: #selector(handleRecord), keyEquivalent: "")
        recordItem.target = self
        menu.addItem(recordItem)

        if allowFn {
            let fnItem = makeActionItem(title: "Fn（按住说话）", action: .fn)
            menu.addItem(fnItem)
        }

        menu.addItem(.separator())

        // Right-click submenu
        let rightClickMenu = NSMenu(title: "右键")
        var rightClickSelected = false
        for mode in RightClickMode.allCases {
            let act: KeyAction = .rightClick(mode)
            if act == currentAction { rightClickSelected = true }
            rightClickMenu.addItem(makeActionItem(title: mode.displayName, action: act))
        }
        let rightClickRoot = NSMenuItem(title: "右键", action: nil, keyEquivalent: "")
        rightClickRoot.submenu = rightClickMenu
        rightClickRoot.state = rightClickSelected ? .on : .off
        menu.addItem(rightClickRoot)

        // System submenu
        let systemMenu = NSMenu(title: "系统")
        var systemSelected = false
        for sys in SystemAction.allCases {
            let act: KeyAction = .system(sys)
            if act == currentAction { systemSelected = true }
            systemMenu.addItem(makeActionItem(title: sys.displayName, action: act))
        }
        let systemRoot = NSMenuItem(title: "系统", action: nil, keyEquivalent: "")
        systemRoot.submenu = systemMenu
        systemRoot.state = systemSelected ? .on : .off
        menu.addItem(systemRoot)

        // Media submenu
        let mediaMenu = NSMenu(title: "媒体")
        var mediaSelected = false
        for media in MediaAction.allCases {
            let act: KeyAction = .media(media)
            if act == currentAction { mediaSelected = true }
            mediaMenu.addItem(makeActionItem(title: media.displayName, action: act))
        }
        let mediaRoot = NSMenuItem(title: "媒体", action: nil, keyEquivalent: "")
        mediaRoot.submenu = mediaMenu
        mediaRoot.state = mediaSelected ? .on : .off
        menu.addItem(mediaRoot)

        menu.addItem(.separator())

        menu.addItem(makeActionItem(title: "不做任何事", action: .none))

        return menu
    }

    private func makeActionItem(title: String, action: KeyAction) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(handleActionItem(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = action
        item.state = (action == currentAction) ? .on : .off
        return item
    }

    @objc private func handleRecord() {
        onStartRecord?()
    }

    @objc private func handleActionItem(_ sender: NSMenuItem) {
        guard let action = sender.representedObject as? KeyAction else { return }
        onSelect?(action)
    }
}
