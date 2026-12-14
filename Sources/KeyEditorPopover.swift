import SwiftUI
import AppKit

// MARK: - Rock-Solid First-Click AppKit Hit Overlay (Zero Stale Hover on View Reuse)

struct FirstClickHitButton: NSViewRepresentable {
    var cornerRadius: CGFloat = 8
    var inset: CGFloat = 0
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
        nsView.highlightInset = inset
        nsView.isControlEnabled = isEnabled
        nsView.hoverAlpha = hoverAlpha
        nsView.toolTip = tooltip
        nsView.onTap = action
        nsView.refreshLayer()
    }
}

final class FirstClickNSView: NSView {
    var cornerRadius: CGFloat = 8
    var highlightInset: CGFloat = 0
    var isControlEnabled: Bool = true
    var hoverAlpha: CGFloat = 0.08
    var onTap: (() -> Void)?

    private let highlightLayer = CALayer()
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isPressed = false

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        highlightLayer.cornerCurve = .continuous
        layer?.addSublayer(highlightLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlightLayer.frame = bounds.insetBy(dx: highlightInset, dy: highlightInset)
        CATransaction.commit()
    }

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
        // 先清掉悬停态再触发回调，避免切换菜单或视图复用时把旧悬停带到新行上
        isHovered = false
        refreshLayer()
        if wasPressed && inside && isControlEnabled {
            onTap?()
        }
    }

    func refreshLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlightLayer.frame = bounds.insetBy(dx: highlightInset, dy: highlightInset)
        highlightLayer.cornerRadius = cornerRadius
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if !isControlEnabled {
                highlightLayer.backgroundColor = NSColor.clear.cgColor
            } else if isPressed {
                highlightLayer.backgroundColor = NSColor.labelColor.withAlphaComponent(hoverAlpha * 1.7).cgColor
            } else if isHovered {
                highlightLayer.backgroundColor = NSColor.labelColor.withAlphaComponent(hoverAlpha).cgColor
            } else {
                highlightLayer.backgroundColor = NSColor.clear.cgColor
            }
        }
        CATransaction.commit()
    }
}

// MARK: - Unified Liquid Glass Surface Helper (Guarantees Backing Alpha >= 0.08 So Transparent Window Never Passes Clicks Through)

extension View {
    func floatingGlassSurface<S: Shape>(in shape: S, colorScheme: ColorScheme) -> some View {
        let hitAnchor = colorScheme == .dark
            ? Color(white: 0.14).opacity(0.08)
            : Color(white: 0.96).opacity(0.08)
        return self
            .background(hitAnchor, in: shape)
            .glassEffect(.regular, in: shape)
    }
}

// MARK: - Pure Untinted Liquid Glass Menu Surface & Row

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
        .floatingGlassSurface(in: shape, colorScheme: colorScheme)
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
        HStack(spacing: 7) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isDestructive ? Color.red : (isSelected ? Color.primary : Color.secondary))
                    .frame(width: 14)
            } else {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .opacity(isSelected ? 1.0 : 0.0)
                    .frame(width: 14)
            }

            Text(title)
                .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isDestructive ? Color.red : Color.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if hasSubmenu {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            FirstClickHitButton(cornerRadius: 8, hoverAlpha: 0.08, action: action)
        }
    }
}

// MARK: - Seamless Direct-on-Window Liquid Glass Key Editor (No Outer Box Wall, No Duplicate Controls)

struct KeyFocusEditorCard: View {
    @Environment(\.colorScheme) private var colorScheme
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

        Group {
            if let slot = activeSlot {
                actionPickerMenu(slot: slot, binding: binding)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                slotsEditor(model: model, binding: binding)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .frame(width: RemoteLayout.focusEditorWidth)
        .onDisappear {
            controller.cancelShortcutRecording()
        }
    }

    // MARK: - Pure Two-Slot Controls Floating Directly on Unified Window Glass

    private func slotsEditor(model: AppModel, binding: KeyBinding) -> some View {
        let isRecordingSingle = (model.recorderTarget == RecorderTarget(key: key, slot: .single))
        let isRecordingDouble = (model.recorderTarget == RecorderTarget(key: key, slot: .double))
        let isRecordingAny = model.isRecordingShortcut

        return GlassEffectContainer(spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                if isRecordingSingle {
                    ShortcutRecorderInlineView {
                        controller.cancelShortcutRecording()
                    }
                } else {
                    pickerPill(
                        slotLabel: "单按",
                        title: binding.single.displayTitle(isDoubleSlot: false),
                        isEmpty: binding.single == .none,
                        isEnabled: !isRecordingAny
                    ) {
                        controller.toggleActionDropdown(for: key, slot: .single)
                    }
                }

                if isRecordingDouble {
                    ShortcutRecorderInlineView {
                        controller.cancelShortcutRecording()
                    }
                } else {
                    pickerPill(
                        slotLabel: "双击",
                        title: binding.double.displayTitle(isDoubleSlot: true),
                        isEmpty: binding.double == .none,
                        isEnabled: !binding.isFn && !isRecordingAny
                    ) {
                        controller.toggleActionDropdown(for: key, slot: .double)
                    }
                }
            }
        }
    }

    // MARK: - Compact Pure Liquid Glass Action Menu (Isolated Row IDs = Zero False Hover)

    private func actionPickerMenu(slot: BindingSlot, binding: KeyBinding) -> some View {
        let current = (slot == .single) ? binding.single : binding.double
        let allowFn = (slot == .single)
        let submenu = controller.ui.activeSubmenu
        let headerTitle = submenu?.title ?? (slot == .single ? "单按" : "双击")
        let scopeID = submenu.map { "sub-\($0.title)" } ?? "root-\(slot == .single ? "s" : "d")"

        return FloatingMenuCard(width: RemoteLayout.focusEditorWidth) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(headerTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .overlay {
                FirstClickHitButton(cornerRadius: 8, hoverAlpha: 0.07) {
                    if submenu != nil {
                        controller.ui.activeSubmenu = nil
                    } else {
                        controller.ui.closeDropdown()
                    }
                }
            }
            .id("\(scopeID)-header")

            Divider()
                .opacity(0.15)
                .padding(.vertical, 2)

            if let submenu {
                switch submenu {
                case .rightClick:
                    ForEach(RightClickMode.allCases, id: \.self) { mode in
                        let act: KeyAction = .rightClick(mode)
                        FloatingMenuRow(title: mode.displayName, isSelected: current == act) {
                            selectAction(act, slot: slot)
                        }
                        .id("\(scopeID)-\(mode.rawValue)")
                    }
                case .system:
                    ForEach(SystemAction.allCases, id: \.self) { sys in
                        let act: KeyAction = .system(sys)
                        FloatingMenuRow(title: sys.displayName, isSelected: current == act) {
                            selectAction(act, slot: slot)
                        }
                        .id("\(scopeID)-\(sys.rawValue)")
                    }
                case .media:
                    ForEach(MediaAction.allCases, id: \.self) { media in
                        let act: KeyAction = .media(media)
                        FloatingMenuRow(title: media.displayName, isSelected: current == act) {
                            selectAction(act, slot: slot)
                        }
                        .id("\(scopeID)-\(media.rawValue)")
                    }
                }
            } else {
                FloatingMenuRow(title: "录制快捷键…", systemImage: "keyboard") {
                    controller.ui.closeDropdown()
                    controller.startShortcutRecording(for: key, slot: slot)
                }
                .id("\(scopeID)-record")

                if allowFn {
                    FloatingMenuRow(title: "Fn", isSelected: current == .fn) {
                        selectAction(.fn, slot: slot)
                    }
                    .id("\(scopeID)-fn")
                }

                Divider()
                    .opacity(0.15)
                    .padding(.vertical, 2)

                FloatingMenuRow(title: "右键", isSelected: isRightClick(current), hasSubmenu: true) {
                    controller.ui.activeSubmenu = .rightClick
                }
                .id("\(scopeID)-rightClick")

                FloatingMenuRow(title: "系统", isSelected: isSystem(current), hasSubmenu: true) {
                    controller.ui.activeSubmenu = .system
                }
                .id("\(scopeID)-system")

                FloatingMenuRow(title: "媒体", isSelected: isMedia(current), hasSubmenu: true) {
                    controller.ui.activeSubmenu = .media
                }
                .id("\(scopeID)-media")

                Divider()
                    .opacity(0.15)
                    .padding(.vertical, 2)

                FloatingMenuRow(title: "不做任何事", isSelected: current == .none) {
                    selectAction(.none, slot: slot)
                }
                .id("\(scopeID)-none")
            }
        }
        .id(scopeID)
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

    private func pickerPill(
        slotLabel: String,
        title: String,
        isEmpty: Bool,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Text(slotLabel)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)

            Spacer(minLength: 4)

            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(isEmpty ? .secondary : .primary)
                .lineLimit(1)
                .truncationMode(.tail)

            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .floatingGlassSurface(
            in: RoundedRectangle(cornerRadius: 12, style: .continuous),
            colorScheme: colorScheme
        )
        .overlay {
            FirstClickHitButton(cornerRadius: 12, isEnabled: isEnabled, hoverAlpha: 0.07, action: action)
        }
        .opacity(isEnabled ? 1.0 : 0.42)
    }
}
