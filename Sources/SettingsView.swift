import SwiftUI
import AppKit

struct SettingsView: View {
    let controller: AppController

    var body: some View {
        let model = controller.model
        let ui = controller.ui

        VStack(spacing: 12) {
            headerBar(model: model, ui: ui)

            if ui.showResetAllConfirmation {
                resetConfirmationBar(ui: ui)
            }

            if model.shouldShowPermissionBanner {
                permissionBar(model: model)
            }

            if let err = model.activeErrorMessage {
                errorBar(message: err, model: model)
            }

            // Main visual stage (centered remote + 6 floating Liquid Glass cards)
            ZStack(alignment: .topLeading) {
                connectorLayer(model: model, ui: ui)
                    .allowsHitTesting(false)

                KeyMappingColumn(side: .left, controller: controller)
                    .offset(x: RemoteLayout.leftColumnX, y: 0)

                RemoteVisualView(
                    pressedKeys: model.pressedKeys,
                    editingKey: ui.editingKey,
                    hoveredKey: ui.hoveredKey,
                    isDimmed: model.isDimmed,
                    onHoverKey: { ui.hoveredKey = $0 },
                    onSelectKey: { controller.toggleEditing(for: $0) }
                )
                .offset(x: RemoteLayout.remoteX, y: RemoteLayout.remoteTopY)

                KeyMappingColumn(side: .right, controller: controller)
                    .offset(x: RemoteLayout.rightColumnX, y: 0)
            }
            .frame(width: RemoteLayout.panelWidth, height: RemoteLayout.stageHeight, alignment: .topLeading)

            if let editingKey = ui.editingKey {
                KeyEditorBar(key: editingKey, controller: controller)
                    .transition(.opacity)
            }
        }
        .padding(.top, ui.headerTopPadding)
        .padding(.bottom, 16)
        .frame(width: RemoteLayout.panelWidth)
        .onAppear {
            controller.onMenuOrWindowOpened()
        }
        .onDisappear {
            controller.clearWindowTransientState()
        }
    }

    // MARK: - Minimal Floating Liquid Glass Header (Aligned to Unified Titlebar y = 26pt)

    private func headerBar(model: AppModel, ui: UIState) -> some View {
        ZStack {
            // Center: sleek Liquid Glass status capsule — dot + battery only (zero redundant text)
            HStack(spacing: 8) {
                Circle()
                    .fill(statusDotColor(model: model))
                    .frame(width: 7, height: 7)
                    .help(model.connectionSummary)

                HStack(spacing: 4) {
                    Image(systemName: model.batterySymbolName)
                        .font(.system(size: 13))
                    Text(model.batteryText)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .fixedSize()
                }
                .foregroundStyle(model.isLowBattery ? Color.red : Color.primary.opacity(0.85))
            }
            .padding(.horizontal, 12)
            .frame(height: RemoteLayout.headerHeight)
            .glassEffect(.regular, in: .capsule)
            .help(model.menuStatusLine)

            // Right: inset floating Liquid Glass control pill (matches left 19pt traffic-light margin)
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
                                controller.syncWindowHeight()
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

    // MARK: - Non-Overlapping Glass Notice Bars

    private func resetConfirmationBar(ui: UIState) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.counterclockwise")
                .font(.caption)
                .foregroundStyle(.orange)
            Text("确定恢复全部 13 颗按键为默认映射？")
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer()
            Button("取消") {
                ui.showResetAllConfirmation = false
                controller.syncWindowHeight()
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)

            Button("恢复默认") {
                controller.resetToDefaults()
            }
            .buttonStyle(.plain)
            .font(.caption.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.red.opacity(0.85), in: Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .frame(width: RemoteLayout.panelWidth - RemoteLayout.horizontalMargin * 2)
        .glassEffect(.regular.tint(.orange.opacity(0.24)), in: .capsule)
    }

    private func permissionBar(model: AppModel) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
            Text("缺少：\(model.missingPermissions.joined(separator: "、"))")
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 6)

            if !model.hasInputMonitoring {
                compactPillButton("输入监控") { controller.openInputMonitoringSettings() }
            }
            if !model.hasPostEventAccess {
                compactPillButton("设备控制") { controller.openAccessibilitySettings() }
            }
            if model.needsBluetoothPermissionBanner {
                compactPillButton("蓝牙") { controller.openBluetoothSettings() }
            }
            compactPillButton("刷新") { controller.refreshPermissionsAndSync() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .frame(width: RemoteLayout.panelWidth - RemoteLayout.horizontalMargin * 2)
        .glassEffect(.regular.tint(.orange.opacity(0.24)), in: .capsule)
    }

    private func errorBar(message: String, model: AppModel) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .help(message)
            Spacer(minLength: 6)
            if case .failed = model.mappingState {
                compactPillButton("重试") { controller.retryMappingSync() }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .frame(width: RemoteLayout.panelWidth - RemoteLayout.horizontalMargin * 2)
        .glassEffect(.regular, in: .capsule)
    }

    private func compactPillButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.glass)
            .controlSize(.small)
            .fixedSize()
    }

    // MARK: - Active-Only Connector Layer

    private func activeConnectorKeys(model: AppModel, ui: UIState) -> [(key: RemoteKey, emphasized: Bool)] {
        if !model.pressedKeys.isEmpty {
            return RemoteKey.allCases.compactMap { key in
                model.pressedKeys.contains(key) ? (key, true) : nil
            }
        }
        if let editing = ui.editingKey {
            return [(editing, true)]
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
