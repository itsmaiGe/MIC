import SwiftUI
import AppKit

// MARK: - Rock-Solid First-Click AppKit Hit Overlay (Never Swallowed by Window Drag or Inactive Focus)

struct FirstClickHitButton: NSViewRepresentable {
    var cornerRadius: CGFloat = 8
    var isEnabled: Bool = true
    var tooltip: String? = nil
    var hoverAlpha: CGFloat = 0.08
    var action: () -> Void

    func makeNSView(context: Context) -> FirstClickNSView {
        let view = FirstClickNSView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ nsView: FirstClickNSView, context: Context) {
        nsView.cornerRadius = cornerRadius
        nsView.isControlEnabled = isEnabled
        nsView.hoverAlpha = hoverAlpha
        nsView.toolTip = tooltip
        nsView.onTap = action
        nsView.refreshLayer()
    }
}

final class FirstClickNSView: NSView {
    var cornerRadius: CGFloat = 8
    var isControlEnabled: Bool = true
    var hoverAlpha: CGFloat = 0.08
    var onTap: (() -> Void)?

    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isPressed = false

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshLayer()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard isControlEnabled else { return }
        isHovered = true
        refreshLayer()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
        refreshLayer()
    }

    override func mouseDown(with event: NSEvent) {
        guard isControlEnabled else { return }
        isPressed = true
        refreshLayer()
    }

    override func mouseUp(with event: NSEvent) {
        let wasPressed = isPressed
        isPressed = false
        let loc = convert(event.locationInWindow, from: nil)
        let inside = bounds.contains(loc)
        isHovered = inside
        refreshLayer()
        if wasPressed && inside && isControlEnabled {
            onTap?()
        }
    }

    func refreshLayer() {
        layer?.cornerRadius = cornerRadius
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if !isControlEnabled {
                layer?.backgroundColor = NSColor.clear.cgColor
            } else if isPressed {
                layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(hoverAlpha * 1.7).cgColor
            } else if isHovered {
                layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(hoverAlpha).cgColor
            } else {
                layer?.backgroundColor = NSColor.clear.cgColor
            }
        }
    }
}

// MARK: - Unified Monochrome Liquid Glass Surface & Controls (Zero Mixed Legacy Styles)

struct MonochromeSwitch: View {
    @Environment(\.colorScheme) private var colorScheme
    let isOn: Bool
    let isEnabled: Bool
    let onToggle: (Bool) -> Void

    var body: some View {
        let trackFill: Color = isOn
            ? Color.primary.opacity(colorScheme == .dark ? 0.88 : 0.84)
            : Color.primary.opacity(0.15)
        let thumbFill: Color = isOn
            ? (colorScheme == .dark ? Color.black.opacity(0.92) : Color.white)
            : Color.white.opacity(colorScheme == .dark ? 0.82 : 0.96)

        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule(style: .continuous)
                .fill(trackFill)
                .frame(width: 34, height: 19)

            Circle()
                .fill(thumbFill)
                .frame(width: 15, height: 15)
                .shadow(color: Color.black.opacity(0.16), radius: 1.5, y: 0.8)
                .padding(.horizontal, 2)
        }
        .animation(.easeOut(duration: 0.16), value: isOn)
        .overlay {
            FirstClickHitButton(cornerRadius: 10, isEnabled: isEnabled, hoverAlpha: 0.0) {
                onToggle(!isOn)
            }
        }
        .opacity(isEnabled ? 1.0 : 0.38)
    }
}

struct FloatingMenuCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let width: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: RemoteLayout.menuCornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 2) {
            content
        }
        .padding(6)
        .frame(width: width)
        .glassEffect(
            .regular.tint(colorScheme == .light ? Color.white.opacity(0.68) : Color.black.opacity(0.32)),
            in: shape
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .light ? 0.12 : 0.38),
            radius: 16,
            x: 0,
            y: 6
        )
    }
}

struct FloatingMenuRow: View {
    let title: String
    var systemImage: String? = nil
    var isSelected: Bool = false
    var hasSubmenu: Bool = false
    var isDestructive: Bool = false
    let action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(isDestructive ? Color.red : (isSelected ? Color.primary : Color.secondary))
                    .frame(width: 15)
            } else {
                Image(systemName: "checkmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .opacity(isSelected ? 1.0 : 0.0)
                    .frame(width: 15)
            }

            Text(title)
                .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isDestructive ? Color.red : Color.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if hasSubmenu {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            FirstClickHitButton(cornerRadius: 8, hoverAlpha: 0.075, action: action)
        }
    }
}

// MARK: - Key Focus Editor Card (Unified Monochrome Liquid Glass)

struct KeyFocusEditorCard: View {
    let key: RemoteKey
    let controller: AppController

    var body: some View {
        let model = controller.model
        let ui = controller.ui
        let binding = model.config.binding(for: key)
        let isDefault = (binding == AppConfig.defaultBinding(for: key))
        let isRecordingSingle = (model.recorderTarget == RecorderTarget(key: key, slot: .single))
        let isRecordingDouble = (model.recorderTarget == RecorderTarget(key: key, slot: .double))
        let isRecordingAny = model.isRecordingShortcut
        let singleMenuOpen = (ui.activeDropdown == .actionPicker(key: key, slot: .single))
        let doubleMenuOpen = (ui.activeDropdown == .actionPicker(key: key, slot: .double))

        VStack(alignment: .leading, spacing: 14) {
            // Header: circular back button + monochrome key badge & title
            HStack(spacing: 8) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle()
                            .fill(Color.primary.opacity(0.065))
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.6)
                            )
                    )
                    .overlay {
                        FirstClickHitButton(cornerRadius: 13, tooltip: "返回总览 (Esc)") {
                            controller.closeEditor()
                        }
                    }

                HStack(spacing: 6) {
                    Image(systemName: RemoteLayout.symbolName(for: key))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(key.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                }

                Spacer(minLength: 4)
            }

            Divider()
                .opacity(0.15)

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
                        pickerBox(
                            title: binding.single.displayTitle(isDoubleSlot: false),
                            isEmpty: binding.single == .none,
                            isActive: singleMenuOpen,
                            isEnabled: !isRecordingAny
                        ) {
                            controller.toggleActionDropdown(for: key, slot: .single)
                        }

                        quickRecordButton(
                            disabled: isRecordingAny,
                            tooltip: "直接录制单按快捷键"
                        ) {
                            controller.ui.closeDropdown()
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
                        pickerBox(
                            title: binding.double.displayTitle(isDoubleSlot: true),
                            isEmpty: binding.double == .none,
                            isActive: doubleMenuOpen,
                            isEnabled: !binding.isFn && !isRecordingAny
                        ) {
                            controller.toggleActionDropdown(for: key, slot: .double)
                        }

                        quickRecordButton(
                            disabled: binding.isFn || isRecordingAny,
                            tooltip: "直接录制双击快捷键"
                        ) {
                            controller.ui.closeDropdown()
                            controller.startShortcutRecording(for: key, slot: .double)
                        }
                    }
                }
            }

            // Repeat on hold (monochrome Liquid Glass switch — zero old blue toggle)
            HStack {
                Text("长按连发")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.primary)
                Spacer()
                MonochromeSwitch(
                    isOn: binding.repeatOnHold,
                    isEnabled: binding.canRepeat && !isRecordingAny
                ) { enabled in
                    controller.updateRepeat(for: key, enabled: enabled)
                }
            }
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
                .opacity(0.15)

            // Footer: reset this key
            HStack {
                Spacer()
                Text("恢复此键默认")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(isDefault || isRecordingAny ? Color.secondary.opacity(0.40) : Color.primary.opacity(0.80))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .overlay {
                        FirstClickHitButton(
                            cornerRadius: 6,
                            isEnabled: !(isDefault || isRecordingAny),
                            hoverAlpha: 0.06
                        ) {
                            controller.resetKey(key)
                        }
                    }
            }
        }
        .padding(16)
        .frame(width: RemoteLayout.focusEditorWidth)
        .glassEffect(.regular, in: .rect(cornerRadius: RemoteLayout.cardCornerRadius, style: .continuous))
        .onDisappear {
            controller.cancelShortcutRecording()
        }
    }

    private func pickerBox(
        title: String,
        isEmpty: Bool,
        isActive: Bool,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(isEmpty ? .secondary : .primary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(isActive ? Color.primary : Color.secondary)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(isActive ? 0.10 : 0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(
                            Color.primary.opacity(isActive ? 0.38 : 0.14),
                            lineWidth: isActive ? 1.0 : 0.75
                        )
                )
        )
        .overlay {
            FirstClickHitButton(cornerRadius: 9, isEnabled: isEnabled, hoverAlpha: 0.06, action: action)
        }
        .opacity(isEnabled ? 1.0 : 0.42)
    }

    private func quickRecordButton(
        disabled: Bool,
        tooltip: String,
        action: @escaping () -> Void
    ) -> some View {
        Image(systemName: "keyboard")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(disabled ? Color.secondary.opacity(0.45) : Color.primary.opacity(0.80))
            .frame(width: 32, height: 32)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                    )
            )
            .overlay {
                FirstClickHitButton(cornerRadius: 9, isEnabled: !disabled, tooltip: tooltip, hoverAlpha: 0.07, action: action)
            }
            .opacity(disabled ? 0.42 : 1.0)
    }
}

// MARK: - Unified Liquid Glass Action Picker Floating Dropdown

struct ActionPickerFloatingMenu: View {
    let key: RemoteKey
    let slot: BindingSlot
    let controller: AppController

    var body: some View {
        let binding = controller.model.config.binding(for: key)
        let current = (slot == .single) ? binding.single : binding.double
        let allowFn = (slot == .single)
        let submenu = controller.ui.activeSubmenu

        FloatingMenuCard(width: 222) {
            if let submenu {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(submenu.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.horizontal, 9)
                .frame(height: 26)
                .overlay {
                    FirstClickHitButton(cornerRadius: 8, hoverAlpha: 0.06) {
                        controller.ui.activeSubmenu = nil
                    }
                }

                Divider()
                    .opacity(0.16)
                    .padding(.vertical, 2)

                switch submenu {
                case .rightClick:
                    ForEach(RightClickMode.allCases, id: \.self) { mode in
                        let act: KeyAction = .rightClick(mode)
                        FloatingMenuRow(title: mode.displayName, isSelected: current == act) {
                            select(act)
                        }
                    }
                case .system:
                    ForEach(SystemAction.allCases, id: \.self) { sys in
                        let act: KeyAction = .system(sys)
                        FloatingMenuRow(title: sys.displayName, isSelected: current == act) {
                            select(act)
                        }
                    }
                case .media:
                    ForEach(MediaAction.allCases, id: \.self) { media in
                        let act: KeyAction = .media(media)
                        FloatingMenuRow(title: media.displayName, isSelected: current == act) {
                            select(act)
                        }
                    }
                }
            } else {
                FloatingMenuRow(title: "录制快捷键…", systemImage: "keyboard") {
                    controller.ui.closeDropdown()
                    controller.startShortcutRecording(for: key, slot: slot)
                }

                if allowFn {
                    FloatingMenuRow(title: "Fn（按住说话）", isSelected: current == .fn) {
                        select(.fn)
                    }
                }

                Divider()
                    .opacity(0.16)
                    .padding(.vertical, 2)

                FloatingMenuRow(title: "右键", isSelected: isRightClick(current), hasSubmenu: true) {
                    controller.ui.activeSubmenu = .rightClick
                }

                FloatingMenuRow(title: "系统", isSelected: isSystem(current), hasSubmenu: true) {
                    controller.ui.activeSubmenu = .system
                }

                FloatingMenuRow(title: "媒体", isSelected: isMedia(current), hasSubmenu: true) {
                    controller.ui.activeSubmenu = .media
                }

                Divider()
                    .opacity(0.16)
                    .padding(.vertical, 2)

                FloatingMenuRow(title: "不做任何事", isSelected: current == .none) {
                    select(.none)
                }
            }
        }
    }

    private func select(_ action: KeyAction) {
        controller.updateAction(for: key, slot: slot, action: action)
        controller.ui.closeDropdown()
    }

    private func isRightClick(_ action: KeyAction) -> Bool {
        if case .rightClick = action { return true }
        return false
    }

    private func isSystem(_ action: KeyAction) -> Bool {
        if case .system = action { return true }
        return false
    }

    private func isMedia(_ action: KeyAction) -> Bool {
        if case .media = action { return true }
        return false
    }
}
