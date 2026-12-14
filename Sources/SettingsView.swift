import SwiftUI
import AppKit

struct SettingsView: View {
    let controller: AppController

    var body: some View {
        let model = controller.model
        let ui = controller.ui

        ZStack(alignment: .topLeading) {
            // Active-only connector line layer (zero lines at rest)
            connectorLayer(model: model, ui: ui)
                .allowsHitTesting(false)

            // Left mapping column (3 glass panels)
            KeyMappingColumn(side: .left, controller: controller)
                .offset(x: RemoteLayout.leftColumnX, y: 0)

            // Center sculpted RC003 remote
            RemoteVisualView(
                pressedKeys: model.pressedKeys,
                editingKey: ui.editingKey,
                hoveredKey: ui.hoveredKey,
                isDimmed: model.isDimmed,
                onHoverKey: { ui.hoveredKey = $0 },
                onSelectKey: { controller.toggleEditing(for: $0) }
            )
            .offset(x: RemoteLayout.remoteX, y: RemoteLayout.remoteTopY)

            // Right mapping column (3 glass panels)
            KeyMappingColumn(side: .right, controller: controller)
                .offset(x: RemoteLayout.rightColumnX, y: 0)

            // Conditional floating notice capsule over the faded lower handle area
            if model.shouldShowPermissionBanner || model.statusNote != nil {
                floatingNotice(model: model)
                    .frame(width: RemoteLayout.windowWidth, alignment: .center)
                    .offset(y: RemoteLayout.stageHeight - 46)
            }
        }
        .frame(width: RemoteLayout.windowWidth, height: RemoteLayout.stageHeight, alignment: .topLeading)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                toolbarStatus(model: model)
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    controller.togglePause()
                } label: {
                    Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
                }
                .help(model.isPaused ? "恢复映射" : "暂停映射")

                Menu {
                    Toggle(
                        "开机自启",
                        isOn: Binding(
                            get: { model.launchAtLogin },
                            set: { controller.setLaunchAtLogin($0) }
                        )
                    )

                    Divider()

                    Button("恢复全部默认…") {
                        ui.showResetAllConfirmation = true
                    }

                    Button("在访达中显示配置文件") {
                        controller.revealConfigFile()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .help("更多选项")
            }
        }
        .confirmationDialog(
            "恢复全部 13 颗按键为默认映射？",
            isPresented: Binding(
                get: { ui.showResetAllConfirmation },
                set: { ui.showResetAllConfirmation = $0 }
            ),
            titleVisibility: .visible
        ) {
            Button("恢复默认", role: .destructive) {
                controller.resetToDefaults()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("当前自定义的单按、双击与连发设置会被覆盖。")
        }
        .onAppear {
            controller.onMenuOrWindowOpened()
        }
        .onDisappear {
            controller.clearWindowTransientState()
        }
    }

    // MARK: - Toolbar Status

    private func toolbarStatus(model: AppModel) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusDotColor(model: model))
                    .frame(width: 7, height: 7)
                Text(model.connectionSummary)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
            }

            HStack(spacing: 4) {
                Image(systemName: model.batterySymbolName)
                    .font(.system(size: 13))
                Text(model.batteryText)
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
            }
            .foregroundStyle(model.isLowBattery ? Color.red : Color.secondary)
        }
        .padding(.horizontal, 6)
    }

    private func statusDotColor(model: AppModel) -> Color {
        if !model.isConnected { return .gray }
        if model.isPaused { return .orange }
        return .green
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
                let start = RemoteLayout.remoteAnchorPoint(for: item.key)
                let end = RemoteLayout.rowAnchorPoint(for: item.key)
                let side = RemoteLayout.side(for: item.key)
                let dy = abs(end.y - start.y)
                let dir: CGFloat = (side == .left) ? -1 : 1
                let rawBendX = start.x + dir * dy
                let bendX: CGFloat = (side == .left)
                    ? max(end.x + 6, rawBendX)
                    : min(end.x - 6, rawBendX)
                let bend = CGPoint(x: bendX, y: end.y)

                Path { path in
                    path.move(to: start)
                    if dy > 1.5 {
                        path.addLine(to: bend)
                    }
                    path.addLine(to: end)
                }
                .stroke(
                    item.emphasized ? Color.accentColor.opacity(0.85) : Color.secondary.opacity(0.42),
                    style: StrokeStyle(lineWidth: item.emphasized ? 1.5 : 1.0, lineCap: .round, lineJoin: .round)
                )

                Circle()
                    .fill(item.emphasized ? Color.accentColor : Color.secondary.opacity(0.6))
                    .frame(width: item.emphasized ? 5 : 4, height: item.emphasized ? 5 : 4)
                    .position(start)
            }
        }
        .frame(width: RemoteLayout.windowWidth, height: RemoteLayout.stageHeight)
        .animation(.easeOut(duration: 0.14), value: items.map(\.key))
    }

    // MARK: - Floating Notice Capsule

    @ViewBuilder
    private func floatingNotice(model: AppModel) -> some View {
        if model.shouldShowPermissionBanner {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                Text("缺少权限：\(model.missingPermissions.joined(separator: "、"))")
                    .font(.caption)
                    .foregroundStyle(.primary)

                if !model.hasInputMonitoring {
                    Button("输入监控") { controller.openInputMonitoringSettings() }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
                if !model.hasAccessibility {
                    Button("辅助功能") { controller.openAccessibilitySettings() }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
                if model.needsBluetoothPermissionBanner {
                    Button("蓝牙") { controller.openBluetoothSettings() }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
                Button("刷新") { controller.refreshPermissionsAndSync() }
                    .buttonStyle(.glass)
                    .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .glassEffect(.regular.tint(.orange.opacity(0.28)), in: .capsule)
        } else if let note = model.statusNote {
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
        }
    }
}
