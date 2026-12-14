import SwiftUI
import AppKit

// MARK: - iOS-Style Battery Indicator (Numeric Value Inside Body, No '%' Sign)

private struct InlineBatteryIcon: View {
    @Environment(\.colorScheme) private var colorScheme

    let level: Int?
    let isLow: Bool

    private let bodyWidth: CGFloat = 29
    private let bodyHeight: CGFloat = 14.5

    var body: some View {
        let clamped = level.map { max(0, min(100, $0)) }
        let ratio = CGFloat(clamped ?? 0) / 100.0
        let fillWidth = clamped == nil ? 0 : max(3, (bodyWidth - 3) * ratio)
        let fillColor: Color = {
            if isLow { return Color.red }
            return colorScheme == .dark ? Color.white.opacity(0.90) : Color.primary.opacity(0.84)
        }()
        let textOnFill: Color = {
            if isLow { return .white }
            return colorScheme == .dark ? Color.black.opacity(0.92) : .white
        }()
        let textOnEmpty: Color = colorScheme == .dark ? Color.white.opacity(0.88) : Color.primary.opacity(0.82)
        let label = clamped.map { "\($0)" } ?? "—"

        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4.2, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.11))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4.2, style: .continuous)
                            .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.34 : 0.28), lineWidth: 1)
                    )

                if clamped != nil {
                    RoundedRectangle(cornerRadius: 2.8, style: .continuous)
                        .fill(fillColor)
                        .frame(width: fillWidth, height: bodyHeight - 3)
                        .padding(.leading, 1.5)
                }

                // Dual-layer split contrast text (iOS battery inside-number legibility)
                Text(label)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(clamped == nil ? .secondary : textOnEmpty)
                    .frame(width: bodyWidth, height: bodyHeight)

                if clamped != nil {
                    Text(label)
                        .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(textOnFill)
                        .frame(width: bodyWidth, height: bodyHeight)
                        .mask(alignment: .leading) {
                            Rectangle()
                                .frame(width: fillWidth + 1.5, height: bodyHeight)
                        }
                }
            }
            .frame(width: bodyWidth, height: bodyHeight)

            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.42 : 0.34))
                .frame(width: 2, height: 5)
        }
    }
}

// MARK: - Main Settings View (Portrait Showcase -> Smooth Horizontal Focus Expansion)

struct SettingsView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let controller: AppController

    var body: some View {
        let model = controller.model
        let ui = controller.ui
        let isFocused = (ui.editingKey != nil)
        let hasModalOverlay = !isFocused && (ui.showResetAllConfirmation || (ui.showPermissionSheet && model.shouldShowPermissionBanner))
        let focusAnim: Animation = reduceMotion
            ? .easeOut(duration: 0.16)
            : .spring(response: 0.44, dampingFraction: 0.86)
        let dockAnim: Animation = reduceMotion
            ? .easeOut(duration: 0.12)
            : .easeInOut(duration: 0.18)

        ZStack(alignment: .topLeading) {
            // Tap empty area in focus mode to return smoothly to portrait overview
            if isFocused {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        controller.closeEditor()
                    }
            }

            // Left Showcase Stage (width pinned to overviewWidth = 276pt so expansion feels rock-solid)
            let tilt = reduceMotion ? (pitch: 0.0, yaw: 0.0, roll: 0.0) : RemoteLayout.focusTilt(for: ui.editingKey)
            let targetCenter = RemoteLayout.remoteCenter(for: ui.editingKey)
            let focusAnchor = UnitPoint(
                x: targetCenter.x / RemoteLayout.overviewWidth,
                y: RemoteLayout.focusSpotlightY / RemoteLayout.panelHeight
            )

            RemoteVisualView(
                pressedKeys: model.pressedKeys,
                editingKey: ui.editingKey,
                hoveredKey: hasModalOverlay ? nil : ui.hoveredKey,
                isDimmed: model.isDimmed,
                onHoverKey: { ui.hoveredKey = hasModalOverlay ? nil : $0 },
                onSelectKey: { controller.selectKey($0) }
            )
            .scaleEffect(isFocused ? RemoteLayout.focusZoomScale : 1.0)
            .position(targetCenter)
            .frame(width: RemoteLayout.overviewWidth, height: RemoteLayout.panelHeight)
            .rotation3DEffect(.degrees(tilt.yaw), axis: (x: 0, y: 1, z: 0), anchor: focusAnchor, perspective: 0.48)
            .rotation3DEffect(.degrees(tilt.pitch), axis: (x: 1, y: 0, z: 0), anchor: focusAnchor, perspective: 0.48)
            .rotationEffect(.degrees(tilt.roll), anchor: focusAnchor)
            .mask(
                LinearGradient(
                    stops: isFocused
                        ? [
                            .init(color: .clear, location: 0.0),
                            .init(color: .clear, location: 0.070),
                            .init(color: .black, location: 0.115),
                            .init(color: .black, location: 0.915),
                            .init(color: .clear, location: 0.985),
                        ]
                        : [
                            .init(color: .black, location: 0.0),
                            .init(color: .black, location: 1.0),
                        ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .blur(radius: hasModalOverlay ? 7 : 0)
            .opacity(hasModalOverlay ? 0.18 : 1.0)
            .allowsHitTesting(!hasModalOverlay)

            // Unified Bottom Liquid Glass Floating Dock (Overview only)
            if !isFocused && !hasModalOverlay {
                bottomFloatingDock(model: model, ui: ui)
                    .position(
                        x: RemoteLayout.overviewWidth / 2,
                        y: RemoteLayout.bottomDockCenterY
                    )
                    .transition(.opacity.combined(with: .offset(y: 6)))
                    .animation(dockAnim, value: ui.hoveredKey)
            }

            // Right-Side Liquid Glass Key Editor Card (Focus mode)
            if let editingKey = ui.editingKey {
                KeyFocusEditorCard(key: editingKey, controller: controller)
                    .position(
                        x: RemoteLayout.focusEditorCenterX,
                        y: RemoteLayout.focusSpotlightY
                    )
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(x: 16)),
                        removal: .opacity.combined(with: .offset(x: 10))
                    ))
            }

            // Centered Liquid Glass Modal Overlays (Permission Checklist / Reset All)
            if hasModalOverlay {
                Color.clear
                    .frame(width: RemoteLayout.overviewWidth, height: RemoteLayout.panelHeight)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if ui.showResetAllConfirmation {
                            ui.showResetAllConfirmation = false
                        } else if ui.showPermissionSheet {
                            controller.dismissPermissionSheet()
                        }
                    }

                if ui.showResetAllConfirmation {
                    resetConfirmationCard(ui: ui)
                        .position(x: RemoteLayout.overviewWidth / 2, y: RemoteLayout.panelHeight / 2)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else if ui.showPermissionSheet && model.shouldShowPermissionBanner {
                    permissionChecklistCard(model: model)
                        .position(x: RemoteLayout.overviewWidth / 2, y: RemoteLayout.panelHeight / 2)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .animation(focusAnim, value: ui.editingKey)
        .animation(dockAnim, value: hasModalOverlay)
        .onExitCommand {
            controller.handleEscapeKey()
        }
        .onAppear {
            controller.onMenuOrWindowOpened()
        }
        .onDisappear {
            controller.clearWindowTransientState()
        }
    }

    // MARK: - Unified Bottom Floating Liquid Glass Dock (Status + Controls / Hover HUD)

    private func bottomFloatingDock(model: AppModel, ui: UIState) -> some View {
        GlassEffectContainer(spacing: 0) {
            Group {
                if let hoveredKey = ui.hoveredKey {
                    hoverHudPill(for: hoveredKey, model: model)
                } else {
                    idleDockPill(model: model, ui: ui)
                }
            }
            .frame(height: 30)
            .background(WindowDragBlocker())
            .glassEffect(.regular, in: .capsule)
        }
    }

    private func hoverHudPill(for key: RemoteKey, model: AppModel) -> some View {
        let summary = keyMappingSummary(for: key, config: model.config)
        return HStack(spacing: 6) {
            Image(systemName: RemoteLayout.symbolName(for: key))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.accentColor)

            Text(key.displayName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.primary)

            Text("·")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.tertiary)

            Text(summary)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 13)
        .frame(maxWidth: RemoteLayout.overviewWidth - 36)
    }

    private func idleDockPill(model: AppModel, ui: UIState) -> some View {
        HStack(spacing: 0) {
            // Left: Device Status or Permission Entry
            if model.shouldShowPermissionBanner {
                Button {
                    controller.openPermissionSheet()
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 6.5, height: 6.5)
                        Text("需授权")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.primary)
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 10)
                    .frame(height: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("点击查看并开启所需系统权限")
            } else {
                HStack(spacing: 7) {
                    Circle()
                        .fill(statusDotColor(model: model))
                        .frame(width: 6.5, height: 6.5)

                    InlineBatteryIcon(
                        level: model.batteryLevel,
                        isLow: model.isLowBattery
                    )

                    if let err = model.activeErrorMessage {
                        Button {
                            if case .failed = model.mappingState {
                                controller.retryMappingSync()
                            } else {
                                controller.refreshPermissionsAndSync()
                            }
                        } label: {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.orange)
                        }
                        .buttonStyle(.plain)
                        .help(err)
                    }
                }
                .padding(.leading, 12)
                .padding(.trailing, 10)
                .frame(height: 30)
                .help(model.menuStatusLine)
            }

            Rectangle()
                .fill(Color.primary.opacity(0.14))
                .frame(width: 0.5, height: 14)

            // Pause / Resume
            Button {
                controller.togglePause()
            } label: {
                Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(model.isPaused ? Color.accentColor : Color.primary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(model.isPaused ? "恢复映射" : "暂停映射")

            // More Options (full-area clickable NativeMenu)
            DockMoreMenuButton(controller: controller)
                .frame(width: 30, height: 30)
                .padding(.trailing, 3)
                .help("更多选项")
        }
    }

    private func keyMappingSummary(for key: RemoteKey, config: AppConfig) -> String {
        let binding = config.binding(for: key)
        if binding.isFn {
            return "Fn"
        }
        let singleText = binding.single == .none ? nil : binding.single.displayTitle(isDoubleSlot: false)
        let doubleText = binding.double == .none ? nil : binding.double.displayTitle(isDoubleSlot: true)

        switch (singleText, doubleText) {
        case (nil, nil):
            return "未设置"
        case (let s?, nil):
            return binding.repeatOnHold && binding.canRepeat ? "\(s) · 连发" : s
        case (nil, let d?):
            return "双击 \(d)"
        case (let s?, let d?):
            return "\(s) / 双击 \(d)"
        }
    }

    private func statusDotColor(model: AppModel) -> Color {
        if !model.isConnected { return .gray }
        if model.isPaused { return .orange }
        if case .failed = model.mappingState { return .red }
        return .green
    }

    // MARK: - Centered Liquid Glass Permission Checklist Card

    private func permissionChecklistCard(model: AppModel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.circle.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.orange)
                Text("需要系统权限")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Button {
                    controller.refreshPermissionsAndSync()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("立即重新检测权限")
            }

            VStack(spacing: 8) {
                permissionRow(
                    title: "输入监控",
                    subtitle: "读取遥控器按键",
                    granted: model.hasInputMonitoring,
                    action: { controller.openInputMonitoringSettings() }
                )

                permissionRow(
                    title: "设备控制",
                    subtitle: "辅助功能 · 发送按键",
                    granted: model.hasPostEventAccess,
                    action: { controller.openAccessibilitySettings() }
                )

                if model.needsBluetoothPermissionBanner {
                    permissionRow(
                        title: "蓝牙",
                        subtitle: "读取遥控器电量",
                        granted: false,
                        action: { controller.openBluetoothSettings() }
                    )
                }
            }

            HStack {
                Text("授权后切回自动生效")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("稍后") {
                    controller.dismissPermissionSheet()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .contentShape(Capsule())
            }
        }
        .padding(16)
        .frame(width: 236)
        .glassEffect(.regular, in: .rect(cornerRadius: RemoteLayout.editorCornerRadius, style: .continuous))
    }

    private func permissionRow(
        title: String,
        subtitle: String,
        granted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if granted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.green)
            } else {
                Button("开启", action: action)
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.accentColor, in: Capsule())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                )
        )
    }

    // MARK: - Centered Reset Confirmation Card

    private func resetConfirmationCard(ui: UIState) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("恢复全部默认？")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("将重置全部 13 颗按键的映射设置。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Button {
                    ui.showResetAllConfirmation = false
                } label: {
                    Text("取消")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    controller.resetToDefaults()
                } label: {
                    Text("恢复默认")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.red.opacity(0.88), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(width: 232)
        .glassEffect(.regular, in: .rect(cornerRadius: RemoteLayout.editorCornerRadius, style: .continuous))
    }
}

// MARK: - Window Drag Blocker (Prevents isMovableByWindowBackground Stealing Pill Clicks)

private struct WindowDragBlocker: NSViewRepresentable {
    func makeNSView(context: Context) -> NonDraggableNSView { NonDraggableNSView() }
    func updateNSView(_ nsView: NonDraggableNSView, context: Context) {}
}

final class NonDraggableNSView: NSView {
    override var mouseDownCanMoveWindow: Bool { false }
}

// MARK: - Full-Hit-Area Native More Menu Button (Bottom Dock)

private struct DockMoreMenuButton: NSViewRepresentable {
    let controller: AppController

    func makeNSView(context: Context) -> DockMenuTriggerView {
        let view = DockMenuTriggerView()
        view.controller = controller
        return view
    }

    func updateNSView(_ nsView: DockMenuTriggerView, context: Context) {
        nsView.controller = controller
    }
}

final class DockMenuTriggerView: NSView {
    weak var controller: AppController?
    private let iconView = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isHovered = false

    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        iconView.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: "更多选项")?
            .withSymbolConfiguration(cfg)
        iconView.contentTintColor = .labelColor
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)
        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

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
        isHovered = true
        iconView.alphaValue = 0.72
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        iconView.alphaValue = 1.0
    }

    override func mouseDown(with event: NSEvent) {
        guard let controller else { return }
        let menu = NSMenu()

        let launchTitle: String = (controller.model.launchAtLoginStatus == .requiresApproval)
            ? "开机自启（需系统设置批准）"
            : "开机自启"
        let launchItem = NSMenuItem(title: launchTitle, action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.target = self
        launchItem.state = controller.model.launchAtLogin ? .on : .off
        menu.addItem(launchItem)

        if controller.model.shouldShowPermissionBanner {
            let permItem = NSMenuItem(title: "查看系统权限…", action: #selector(openPermissions), keyEquivalent: "")
            permItem.target = self
            menu.addItem(permItem)
        }

        menu.addItem(.separator())

        let resetItem = NSMenuItem(title: "恢复全部默认…", action: #selector(promptResetAll), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        let revealItem = NSMenuItem(title: "在访达中显示配置文件", action: #selector(revealConfig), keyEquivalent: "")
        revealItem.target = self
        menu.addItem(revealItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 MIC", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        let anchor = NSPoint(x: 0, y: -4)
        menu.popUp(positioning: nil, at: anchor, in: self)
        isHovered = false
        iconView.alphaValue = 1.0
    }

    @objc private func toggleLaunchAtLogin() {
        guard let controller else { return }
        controller.setLaunchAtLogin(!controller.model.launchAtLogin)
    }

    @objc private func openPermissions() {
        controller?.openPermissionSheet()
    }

    @objc private func promptResetAll() {
        guard let controller else { return }
        controller.closeEditor()
        controller.ui.showPermissionSheet = false
        controller.ui.showResetAllConfirmation = true
    }

    @objc private func revealConfig() {
        controller?.revealConfigFile()
    }

    @objc private func quitApp() {
        controller?.quitApp()
    }
}
