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

// MARK: - Pure Untinted Liquid Glass Menu Surface & Row (100% Unified Material)

struct FloatingMenuCard<Content: View>: View {
    let width: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: RemoteLayout.cardCornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 2) {
            content
        }
        .padding(8)
        .frame(width: width)
        .glassEffect(.regular, in: shape)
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
            FirstClickHitButton(cornerRadius: 8, hoverAlpha: 0.08, action: action)
        }
    }
}

// MARK: - Single Morphing Liquid Glass Key Editor Card (No Glass-on-Glass Stacking!)

struct KeyFocusEditorCard: View {
    let key: RemoteKey
    let controller: AppController

    var body: some View {
        let model = controller.model
        let ui = controller.ui
        let binding = model.config.binding(for: key)
        let activeSlot: BindingSlot? = {
            if case .actionPicker(let k, let slot) = ui.activeDropdown, k == key {
                return slot
            }
            return nil
        }()

        // One single pure Liquid Glass card that morphs cleanly in-place between [单按/双击] and [选项列表]
        Group {
            if let slot = activeSlot {
                actionPickerContent(slot: slot, binding: binding)
            } else {
                slotsOverviewContent(model: model, binding: binding)
            }
        }
        .frame(width: RemoteLayout.focusEditorWidth)
        .glassEffect(.regular, in: .rect(cornerRadius: RemoteLayout.cardCornerRadius, style: .continuous))
        .onDisappear {
            controller.cancelShortcutRecording()
        }
    }

    // MARK: - Default Two-Slot View (Single + Double)

    private func slotsOverviewContent(model: AppModel, binding: KeyBinding) -> some View {
        let isRecordingSingle = (model.recorderTarget == RecorderTarget(key: key, slot: .single))
        let isRecordingDouble = (model.recorderTarget == RecorderTarget(key: key, slot: .double))
        let isRecordingAny = model.isRecordingShortcut

        return GlassEffectContainer(spacing: 6) {
            VStack(alignment: .leading, spacing: 14) {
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
                                isEnabled: !isRecordingAny
                            ) {
                                controller.toggleActionDropdown(for: key, slot: .single)
                            }

                            quickRecordButton(
                                disabled: isRecordingAny,
                                tooltip: "录制快捷键"
                            ) {
                                controller.ui.closeDropdown()
                                controller.startShortcutRecording(for: key, slot: .single)
                            }
                        }
                    }
                }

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
                                isEnabled: !binding.isFn && !isRecordingAny
                            ) {
                                controller.toggleActionDropdown(for: key, slot: .double)
                            }

                            quickRecordButton(
                                disabled: binding.isFn || isRecordingAny,
                                tooltip: "录制快捷键"
                            ) {
                                controller.ui.closeDropdown()
                                controller.startShortcutRecording(for: key, slot: .double)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - In-Place Morphed Liquid Glass Action Picker

    private func actionPickerContent(slot: BindingSlot, binding: KeyBinding) -> some View {
        let current = (slot == .single) ? binding.single : binding.double
        let allowFn = (slot == .single)
        let submenu = controller.ui.activeSubmenu
        let headerTitle = submenu?.title ?? (slot == .single ? "单按" : "双击")

        return VStack(alignment: .leading, spacing: 2) {
            // Compact back header inside the same glass card
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(headerTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .overlay {
                FirstClickHitButton(cornerRadius: 8, hoverAlpha: 0.07) {
                    if submenu != nil {
                        controller.ui.activeSubmenu = nil
                    } else {
                        controller.ui.closeDropdown()
                    }
                }
            }

            Divider()
                .opacity(0.16)
                .padding(.vertical, 2)

            if let submenu {
                switch submenu {
                case .rightClick:
                    ForEach(RightClickMode.allCases, id: \.self) { mode in
                        let act: KeyAction = .rightClick(mode)
                        FloatingMenuRow(title: mode.displayName, isSelected: current == act) {
                            selectAction(act, slot: slot)
                        }
                    }
                case .system:
                    ForEach(SystemAction.allCases, id: \.self) { sys in
                        let act: KeyAction = .system(sys)
                        FloatingMenuRow(title: sys.displayName, isSelected: current == act) {
                            selectAction(act, slot: slot)
                        }
                    }
                case .media:
                    ForEach(MediaAction.allCases, id: \.self) { media in
                        let act: KeyAction = .media(media)
                        FloatingMenuRow(title: media.displayName, isSelected: current == act) {
                            selectAction(act, slot: slot)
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
                        selectAction(.fn, slot: slot)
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
                    selectAction(.none, slot: slot)
                }
            }
        }
        .padding(8)
    }

    private func selectAction(_ action: KeyAction, slot: BindingSlot) {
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

    // MARK: - Clear Liquid Glass Controls

    private func pickerBox(
        title: String,
        isEmpty: Bool,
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
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .glassEffect(.clear, in: .rect(cornerRadius: 10, style: .continuous))
        .overlay {
            FirstClickHitButton(cornerRadius: 10, isEnabled: isEnabled, hoverAlpha: 0.06, action: action)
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
            .glassEffect(.clear, in: .rect(cornerRadius: 10, style: .continuous))
            .overlay {
                FirstClickHitButton(cornerRadius: 10, isEnabled: !disabled, tooltip: tooltip, hoverAlpha: 0.07, action: action)
            }
            .opacity(disabled ? 0.42 : 1.0)
    }
}
