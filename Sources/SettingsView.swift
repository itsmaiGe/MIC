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

                // Dual-layer split contrast text (exact iOS battery inside-number legibility)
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

// MARK: - Main Settings View (Fixed Size + Action Button Zoom Transition)

struct SettingsView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let controller: AppController

    var body: some View {
        let model = controller.model
        let ui = controller.ui
        let isFocused = (ui.editingKey != nil)
        let focusAnim: Animation = reduceMotion
            ? .easeOut(duration: 0.16)
            : .spring(response: 0.46, dampingFraction: 0.84)

        VStack(spacing: 6) {
            headerBar(model: model, ui: ui)

            // Fixed-size interactive stage (never resizes window)
            ZStack(alignment: .topLeading) {
                // Tap empty area in focus mode to smoothly return to overview
                if isFocused {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            controller.closeEditor()
                        }
                }

                // Active-only connector lines (overview mode only)
                connectorLayer(model: model, ui: ui)
                    .opacity(isFocused ? 0 : 1)
                    .allowsHitTesting(false)

                // Left 3 Liquid Glass mapping cards
                KeyMappingColumn(side: .left, controller: controller)
                    .offset(x: RemoteLayout.leftColumnX + (isFocused ? -30 : 0), y: 0)
                    .opacity(isFocused ? 0 : 1)
                    .allowsHitTesting(!isFocused)

                // Right 3 Liquid Glass mapping cards
                KeyMappingColumn(side: .right, controller: controller)
                    .offset(x: RemoteLayout.rightColumnX + (isFocused ? 30 : 0), y: 0)
                    .opacity(isFocused ? 0 : 1)
                    .allowsHitTesting(!isFocused)

                // Sculpted vector RC003 remote — smoothly zooms & tilts in 3D around the focused button like iOS Action Button
                let tilt = reduceMotion ? (pitch: 0.0, yaw: 0.0, roll: 0.0) : RemoteLayout.focusTilt(for: ui.editingKey)
                let focusAnchor = UnitPoint(
                    x: RemoteLayout.focusSpotlightCenter.x / RemoteLayout.panelWidth,
                    y: RemoteLayout.focusSpotlightCenter.y / RemoteLayout.stageHeight
                )
                RemoteVisualView(
                    pressedKeys: model.pressedKeys,
                    editingKey: ui.editingKey,
                    hoveredKey: ui.hoveredKey,
                    isDimmed: model.isDimmed,
                    onHoverKey: { ui.hoveredKey = $0 },
                    onSelectKey: { controller.selectKey($0) }
                )
                .scaleEffect(isFocused ? RemoteLayout.focusZoomScale : 1.0)
                .position(RemoteLayout.remoteCenter(for: ui.editingKey))
                .frame(width: RemoteLayout.panelWidth, height: RemoteLayout.stageHeight)
                .rotation3DEffect(.degrees(tilt.yaw), axis: (x: 0, y: 1, z: 0), anchor: focusAnchor, perspective: 0.48)
                .rotation3DEffect(.degrees(tilt.pitch), axis: (x: 1, y: 0, z: 0), anchor: focusAnchor, perspective: 0.48)
                .rotationEffect(.degrees(tilt.roll), anchor: focusAnchor)
                .mask(
                    LinearGradient(
                        stops: isFocused
                            ? [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.06),
                                .init(color: .black, location: 0.94),
                                .init(color: .clear, location: 1.0),
                            ]
                            : [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 1.0),
                            ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                // Soft right-side readability fade behind the focus editor when zoomed
                if isFocused {
                    LinearGradient(
                        colors: [Color.clear, Color(nsColor: .windowBackgroundColor).opacity(0.28)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 340, height: RemoteLayout.stageHeight)
                    .offset(x: RemoteLayout.panelWidth - 340, y: 0)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                // Right-side dedicated Liquid Glass editor card in Focus Mode
                if let editingKey = ui.editingKey {
                    KeyFocusEditorCard(key: editingKey, controller: controller)
                        .position(
                            x: RemoteLayout.panelWidth - RemoteLayout.horizontalMargin - RemoteLayout.focusEditorWidth / 2,
                            y: RemoteLayout.focusSpotlightCenter.y
                        )
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(x: 24)),
                            removal: .opacity.combined(with: .offset(x: 16))
                        ))
                }

                // Dedicated non-overlapping bottom strip (y = 380...408, strictly below remote y = 374)
                if !isFocused {
                    bottomStrip(model: model, ui: ui)
                        .frame(width: RemoteLayout.panelWidth, height: 28, alignment: .center)
                        .offset(y: RemoteLayout.stageHeight - 30)
                }
            }
            .frame(width: RemoteLayout.panelWidth, height: RemoteLayout.stageHeight, alignment: .topLeading)
            .clipped()
            .animation(focusAnim, value: ui.editingKey)
        }
        .padding(.top, ui.headerTopPadding)
        .padding(.bottom, 8)
        .frame(width: RemoteLayout.panelWidth, height: RemoteLayout.panelHeight, alignment: .top)
        .onAppear {
            controller.onMenuOrWindowOpened()
        }
        .onDisappear {
            controller.clearWindowTransientState()
        }
    }

    // MARK: - Minimal Header (Pure Status Info in Center, Interactive Liquid Glass Controls on Right)

    private func headerBar(model: AppModel, ui: UIState) -> some View {
        ZStack {
            // Center: Pure unadorned status readout (dot + iOS inline battery — NOT a button or box)
            HStack(spacing: 8) {
                Circle()
                    .fill(statusDotColor(model: model))
                    .frame(width: 7, height: 7)

                InlineBatteryIcon(
                    level: model.batteryLevel,
                    isLow: model.isLowBattery
                )
            }
            .help(model.menuStatusLine)

            // Right: Interactive Liquid Glass control capsule (symmetric 20pt margin)
            HStack {
                Spacer()
                GlassEffectContainer(spacing: 0) {
                    HStack(spacing: 0) {
                        Button {
                            controller.togglePause()
                        } label: {
                            Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(model.isPaused ? Color.accentColor : Color.primary)
                                .frame(width: 32, height: RemoteLayout.headerHeight)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(model.isPaused ? "恢复映射" : "暂停映射")

                        Rectangle()
                            .fill(Color.primary.opacity(0.12))
                            .frame(width: 0.5, height: 14)

                        Menu {
                            Toggle(
                                launchAtLoginLabel(status: model.launchAtLoginStatus),
                                isOn: Binding(
                                    get: { model.launchAtLogin },
                                    set: { controller.setLaunchAtLogin($0) }
                                )
                            )

                            Divider()

                            Button("恢复全部默认…") {
                                controller.closeEditor()
                                ui.showResetAllConfirmation = true
                            }

                            Button("在访达中显示配置文件") {
                                controller.revealConfigFile()
                            }

                            Divider()

                            Button("退出 MIC") {
                                controller.quitApp()
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(width: 32, height: RemoteLayout.headerHeight)
                                .contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .frame(width: 32, height: RemoteLayout.headerHeight)
                        .help("更多选项")
                    }
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
                .padding(.trailing, RemoteLayout.horizontalMargin)
            }
        }
        .frame(width: RemoteLayout.panelWidth, height: RemoteLayout.headerHeight)
    }

    private func launchAtLoginLabel(status: LaunchAtLoginStatus) -> String {
        switch status {
        case .requiresApproval: return "开机自启（需系统设置批准）"
        default: return "开机自启"
        }
    }

    private func statusDotColor(model: AppModel) -> Color {
        if !model.isConnected { return .gray }
        if model.isPaused { return .orange }
        if case .failed = model.mappingState { return .red }
        return .green
    }

    // MARK: - Dedicated Bottom Strip (Strictly Below Remote, Zero Overlap, Zero Window Resize)

    @ViewBuilder
    private func bottomStrip(model: AppModel, ui: UIState) -> some View {
        if ui.showResetAllConfirmation {
            HStack(spacing: 10) {
                Text("恢复全部 13 颗按键为默认？")
                    .font(.caption)
                    .foregroundStyle(.primary)
                Button("取消") {
                    ui.showResetAllConfirmation = false
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
                Button("恢复默认") {
                    controller.resetToDefaults()
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Color.red.opacity(0.85), in: Capsule())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .glassEffect(.regular.tint(.orange.opacity(0.22)), in: .capsule)
        } else if model.shouldShowPermissionBanner {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.orange)
                Text("需授权：\(model.missingPermissions.joined(separator: "、"))")
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if !model.hasInputMonitoring {
                    stripButton("输入监控") { controller.openInputMonitoringSettings() }
                }
                if !model.hasPostEventAccess {
                    stripButton("设备控制") { controller.openAccessibilitySettings() }
                }
                if model.needsBluetoothPermissionBanner {
                    stripButton("蓝牙") { controller.openBluetoothSettings() }
                }
                stripButton("刷新") { controller.refreshPermissionsAndSync() }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .glassEffect(.regular.tint(.orange.opacity(0.22)), in: .capsule)
        } else if let err = model.activeErrorMessage {
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .help(err)
                if case .failed = model.mappingState {
                    stripButton("重试") { controller.retryMappingSync() }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .glassEffect(.regular, in: .capsule)
        }
    }

    private func stripButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.accentColor)
            .fixedSize()
    }

    // MARK: - Active-Only Connector Layer

    private func activeConnectorKeys(model: AppModel, ui: UIState) -> [(key: RemoteKey, emphasized: Bool)] {
        guard ui.editingKey == nil else { return [] }
        if !model.pressedKeys.isEmpty {
            return RemoteKey.allCases.compactMap { key in
                model.pressedKeys.contains(key) ? (key, true) : nil
            }
        }
        if let hovered = ui.hoveredKey {
            return [(hovered, false)]
        }
        return []
    }

    private func connectorLayer(model: AppModel, ui: UIState) -> some View {
        let items = activeConnectorKeys(model: model, ui: ui)
        return ZStack {
            ForEach(items, id: \.key) { item in
                let start = RemoteLayout.remoteConnectorStart(for: item.key)
                let end = RemoteLayout.rowConnectorEnd(for: item.key)
                let side = RemoteLayout.side(for: item.key)
                let dy = abs(end.y - start.y)
                let dir: CGFloat = (side == .left) ? -1 : 1
                let midX = (start.x + end.x) / 2
                let bendX: CGFloat = (side == .left)
                    ? max(end.x + 5, min(start.x - 5, start.x + dir * min(dy, abs(start.x - midX))))
                    : min(end.x - 5, max(start.x + 5, start.x + dir * min(dy, abs(end.x - midX))))
                let bend = CGPoint(x: bendX, y: end.y)

                Path { path in
                    path.move(to: start)
                    if dy > 1.5 {
                        path.addLine(to: bend)
                    }
                    path.addLine(to: end)
                }
                .stroke(
                    item.emphasized ? Color.accentColor.opacity(0.85) : Color.secondary.opacity(0.45),
                    style: StrokeStyle(lineWidth: item.emphasized ? 1.5 : 1.0, lineCap: .round, lineJoin: .round)
                )

                Circle()
                    .fill(item.emphasized ? Color.accentColor : Color.secondary.opacity(0.6))
                    .frame(width: item.emphasized ? 4.5 : 3.5, height: item.emphasized ? 4.5 : 3.5)
                    .position(start)
            }
        }
        .frame(width: RemoteLayout.panelWidth, height: RemoteLayout.stageHeight)
        .animation(.easeOut(duration: 0.12), value: items.map(\.key))
    }
}
