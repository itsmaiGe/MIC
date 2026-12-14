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

// MARK: - Main Settings View (Unified Monochrome Liquid Glass + Whole-Remote 3D Focus)

struct SettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let controller: AppController

    var body: some View {
        let model = controller.model
        let ui = controller.ui
        let isFocused = (ui.editingKey != nil)
        let isDockMoreOpen = !isFocused && (ui.activeDropdown == .dockMore)
        let hasModalOverlay = !isFocused && (ui.showResetAllConfirmation || (ui.showPermissionSheet && model.shouldShowPermissionBanner))
        let shouldBlurRemote = hasModalOverlay || isDockMoreOpen
        let hasDropdown = (ui.activeDropdown != nil)
        let focusAnim: Animation = reduceMotion
            ? .easeOut(duration: 0.16)
            : .spring(response: 0.44, dampingFraction: 0.86)
        let fastAnim: Animation = reduceMotion
            ? .easeOut(duration: 0.12)
            : .easeInOut(duration: 0.18)

        ZStack(alignment: .topLeading) {
            // Tap empty area in focus mode to return smoothly to portrait overview
            if isFocused {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if ui.activeDropdown != nil {
                            ui.closeDropdown()
                        } else {
                            controller.closeEditor()
                        }
                    }
            }

            // Full-width unified stage (NEVER clipped at x=276 -> zero vertical split seam between left & right!)
            let stageWidth = isFocused ? RemoteLayout.focusWidth : RemoteLayout.overviewWidth
            let tilt = reduceMotion ? (pitch: 0.0, yaw: 0.0, roll: 0.0) : RemoteLayout.focusTilt(for: ui.editingKey)
            let targetCenter = RemoteLayout.remoteCenter(for: ui.editingKey)
            let overflow = RemoteLayout.focusOverflow(for: ui.editingKey)
            let focusAnchor = UnitPoint(
                x: targetCenter.x / stageWidth,
                y: RemoteLayout.focusSpotlightY / RemoteLayout.panelHeight
            )

            RemoteVisualView(
                pressedKeys: model.pressedKeys,
                editingKey: ui.editingKey,
                hoveredKey: (hasModalOverlay || hasDropdown) ? nil : ui.hoveredKey,
                isDimmed: model.isDimmed,
                onHoverKey: { ui.hoveredKey = (hasModalOverlay || hasDropdown) ? nil : $0 },
                onSelectKey: { controller.selectKey($0) }
            )
            .scaleEffect(isFocused ? RemoteLayout.focusZoomScale : 1.0)
            .position(targetCenter)
            .frame(width: stageWidth, height: RemoteLayout.panelHeight)
            .modifier(
                PerspectiveTiltEffect(
                    yaw: tilt.yaw,
                    pitch: tilt.pitch,
                    roll: tilt.roll,
                    anchor: focusAnchor
                )
            )
            .mask(smoothFeatherMask(fadeTop: overflow.top, fadeBottom: overflow.bottom))
            .blur(radius: shouldBlurRemote ? 7 : 0)
            .opacity(shouldBlurRemote ? 0.22 : 1.0)
            .allowsHitTesting(!hasModalOverlay && !isDockMoreOpen)

            // Unified Bottom Liquid Glass Floating Dock
            if !isFocused && !hasModalOverlay {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    bottomFloatingDock(model: model, ui: ui)
                        .padding(.bottom, 14)
                }
                .frame(width: RemoteLayout.overviewWidth, height: RemoteLayout.panelHeight)
                .transition(.opacity.combined(with: .offset(y: 6)))
                .animation(fastAnim, value: ui.hoveredKey)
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

            // Pure Untinted Liquid Glass Dock More Menu (Remote behind softens into bokeh, zero glass-on-glass)
            if isDockMoreOpen {
                FirstClickHitButton(cornerRadius: 0, hoverAlpha: 0.0) {
                    ui.closeDropdown()
                }
                .frame(width: RemoteLayout.overviewWidth, height: RemoteLayout.panelHeight)

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    HStack {
                        Spacer(minLength: 0)
                        dockMoreFloatingMenu(model: model, ui: ui)
                        Spacer(minLength: 0)
                    }
                    .padding(.bottom, 52)
                }
                .frame(width: RemoteLayout.overviewWidth, height: RemoteLayout.panelHeight)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
            }

            // Centered Liquid Glass Modal Overlays (Permission Checklist / Reset All)
            if hasModalOverlay {
                FirstClickHitButton(cornerRadius: 0, hoverAlpha: 0.0) {
                    if ui.showResetAllConfirmation {
                        ui.showResetAllConfirmation = false
                    } else if ui.showPermissionSheet {
                        controller.dismissPermissionSheet()
                    }
                }
                .frame(width: RemoteLayout.overviewWidth, height: RemoteLayout.panelHeight)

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
        .animation(fastAnim, value: hasModalOverlay)
        .animation(fastAnim, value: ui.activeDropdown)
        .animation(fastAnim, value: ui.activeSubmenu)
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

    // MARK: - Unified Bottom Floating Liquid Glass Dock (Steady Width + Smooth Crossfade + Inset Hover)

    private func bottomFloatingDock(model: AppModel, ui: UIState) -> some View {
        ZStack {
            if let hoveredKey = ui.hoveredKey, ui.activeDropdown == nil {
                hoverHudPill(for: hoveredKey, model: model)
                    .transition(.opacity)
            } else {
                idleDockPill(model: model, ui: ui)
                    .transition(.opacity)
            }
        }
        .frame(width: RemoteLayout.dockWidth, height: RemoteLayout.dockHeight)
        .glassEffect(.regular, in: .capsule)
        .animation(reduceMotion ? .easeOut(duration: 0.12) : .easeInOut(duration: 0.18), value: ui.hoveredKey != nil)
    }

    /// 悬停速览只显示映射结果本身（不重复显示按键名和图标）
    private func hoverHudPill(for key: RemoteKey, model: AppModel) -> some View {
        Text(keyMappingSummary(for: key, config: model.config))
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.primary)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 14)
    }

    private func idleDockPill(model: AppModel, ui: UIState) -> some View {
        HStack(spacing: 0) {
            if model.shouldShowPermissionBanner {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 6.5, height: 6.5)
                    Text("需授权")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: RemoteLayout.dockHeight)
                .overlay {
                    FirstClickHitButton(
                        cornerRadius: 13,
                        inset: 3,
                        tooltip: "点击查看并开启所需系统权限",
                        hoverAlpha: 0.08
                    ) {
                        controller.openPermissionSheet()
                    }
                }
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
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                            .frame(width: 20, height: 20)
                            .overlay {
                                FirstClickHitButton(cornerRadius: 9, inset: 2, tooltip: err, hoverAlpha: 0.08) {
                                    if case .failed = model.mappingState {
                                        controller.retryMappingSync()
                                    } else {
                                        controller.refreshPermissionsAndSync()
                                    }
                                }
                            }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: RemoteLayout.dockHeight)
                .help(model.menuStatusLine)
            }

            Rectangle()
                .fill(Color.primary.opacity(0.14))
                .frame(width: 0.5, height: 14)

            Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(model.isPaused ? Color.orange : Color.primary)
                .frame(width: 32, height: RemoteLayout.dockHeight)
                .overlay {
                    FirstClickHitButton(
                        cornerRadius: 13,
                        inset: 3,
                        tooltip: model.isPaused ? "恢复映射" : "暂停映射",
                        hoverAlpha: 0.09
                    ) {
                        controller.togglePause()
                    }
                }

            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ui.activeDropdown == .dockMore ? Color.primary : Color.primary.opacity(0.85))
                .frame(width: 32, height: RemoteLayout.dockHeight)
                .overlay {
                    FirstClickHitButton(
                        cornerRadius: 13,
                        inset: 3,
                        tooltip: "更多选项",
                        hoverAlpha: 0.09
                    ) {
                        controller.toggleDockMoreMenu()
                    }
                }
                .padding(.trailing, 2)
        }
    }

    // MARK: - Compact Pure Liquid Glass Dock More Menu

    private func dockMoreFloatingMenu(model: AppModel, ui: UIState) -> some View {
        let launchTitle: String = (model.launchAtLoginStatus == .requiresApproval)
            ? "开机自启（需批准）"
            : "开机自启"

        return FloatingMenuCard(width: 162) {
            FloatingMenuRow(title: launchTitle, isSelected: model.launchAtLogin) {
                controller.setLaunchAtLogin(!model.launchAtLogin)
                ui.closeDropdown()
            }
            .id("dock-launch")

            if model.shouldShowPermissionBanner {
                FloatingMenuRow(title: "查看系统权限…", systemImage: "hand.raised") {
                    controller.openPermissionSheet()
                }
                .id("dock-perm")
            }

            Divider()
                .opacity(0.15)
                .padding(.vertical, 2)

            FloatingMenuRow(title: "恢复全部默认…", systemImage: "arrow.counterclockwise") {
                ui.closeDropdown()
                ui.showPermissionSheet = false
                ui.showResetAllConfirmation = true
            }
            .id("dock-reset")

            FloatingMenuRow(title: "显示配置文件", systemImage: "folder") {
                ui.closeDropdown()
                controller.revealConfigFile()
            }
            .id("dock-config")

            Divider()
                .opacity(0.15)
                .padding(.vertical, 2)

            FloatingMenuRow(title: "退出 MIC", systemImage: "power", isDestructive: true) {
                ui.closeDropdown()
                controller.quitApp()
            }
            .id("dock-quit")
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
            return s
        case (nil, let d?):
            return "双击 \(d)"
        case (let s?, let d?):
            return "\(s) / 双击 \(d)"
        }
    }

    /// 宽幅 C1 连续余弦/三次平滑渐隐遮罩：只在真正超出窗口边界的一侧柔和融进玻璃景深，绝无生硬横切线
    private func smoothFeatherMask(fadeTop: Bool, fadeBottom: Bool) -> LinearGradient {
        guard fadeTop || fadeBottom else {
            return LinearGradient(colors: [.black, .black], startPoint: .top, endPoint: .bottom)
        }

        func smoothstep(_ t: Double) -> Double {
            let x = max(0.0, min(1.0, t))
            return x * x * (3.0 - 2.0 * x)
        }

        var stops: [Gradient.Stop] = []

        if fadeTop {
            // 顶部在红绿灯下方（y=33pt）起，用 112pt 宽幅三次 S 曲线柔和融出，消除马赫带
            let topStart = 0.072
            let topEnd = 0.314
            stops.append(.init(color: .clear, location: 0.0))
            for i in 0...7 {
                let t = Double(i) / 7.0
                let loc = topStart + (topEnd - topStart) * t
                stops.append(.init(color: .black.opacity(smoothstep(t)), location: loc))
            }
        } else {
            stops.append(.init(color: .black, location: 0.0))
        }

        if fadeBottom {
            // 底部用 124pt 宽幅三次 S 曲线柔和融进窗口下缘
            let botStart = 0.720
            let botEnd = 0.988
            for i in 0...7 {
                let t = Double(i) / 7.0
                let loc = botStart + (botEnd - botStart) * t
                stops.append(.init(color: .black.opacity(1.0 - smoothstep(t)), location: loc))
            }
            stops.append(.init(color: .clear, location: 1.0))
        } else {
            stops.append(.init(color: .black, location: 1.0))
        }

        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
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
                    .foregroundStyle(.secondary)
                Text("需要系统权限")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .overlay {
                        FirstClickHitButton(cornerRadius: 12, tooltip: "立即重新检测权限", hoverAlpha: 0.08) {
                            controller.refreshPermissionsAndSync()
                        }
                    }
            }

            GlassEffectContainer(spacing: 8) {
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
            }

            HStack {
                Text("授权后切回自动生效")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("稍后")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .overlay {
                        FirstClickHitButton(cornerRadius: 10, hoverAlpha: 0.08) {
                            controller.dismissPermissionSheet()
                        }
                    }
            }
        }
        .padding(16)
        .frame(width: 236)
        .glassEffect(.regular, in: .rect(cornerRadius: RemoteLayout.cardCornerRadius, style: .continuous))
    }

    private func permissionRow(
        title: String,
        subtitle: String,
        granted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let ctaBg: Color = colorScheme == .dark ? Color.white.opacity(0.90) : Color.primary.opacity(0.88)
        let ctaFg: Color = colorScheme == .dark ? Color.black : Color.white

        return HStack(spacing: 8) {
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
                Text("开启")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ctaFg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(ctaBg, in: Capsule())
                    .overlay {
                        FirstClickHitButton(cornerRadius: 12, hoverAlpha: 0.14, action: action)
                    }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .glassEffect(.clear, in: .rect(cornerRadius: 11, style: .continuous))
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
                Text("取消")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .glassEffect(.clear, in: .rect(cornerRadius: 10, style: .continuous))
                    .overlay {
                        FirstClickHitButton(cornerRadius: 10, hoverAlpha: 0.08) {
                            ui.showResetAllConfirmation = false
                        }
                    }

                Text("恢复默认")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Color.red.opacity(0.88), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay {
                        FirstClickHitButton(cornerRadius: 9, hoverAlpha: 0.14) {
                            controller.resetToDefaults()
                        }
                    }
            }
        }
        .padding(16)
        .frame(width: 232)
        .glassEffect(.regular, in: .rect(cornerRadius: RemoteLayout.cardCornerRadius, style: .continuous))
    }
}
