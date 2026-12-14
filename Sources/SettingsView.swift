import SwiftUI
import AppKit

struct SettingsView: View {
    let controller: AppController

    var body: some View {
        let model = controller.model
        let ui = controller.ui

        VStack(spacing: 10) {
            headerBar(model: model, ui: ui)

            if ui.showResetAllConfirmation {
                resetConfirmationBar(ui: ui)
            }

            if model.shouldShowPermissionBanner || model.statusNote != nil {
                noticeBar(model: model)
            }

            // Main visual stage (never overlapped by banners or editor)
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
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 14)
        .frame(width: RemoteLayout.panelWidth)
        .animation(.easeOut(duration: 0.16), value: ui.editingKey)
        .animation(.easeOut(duration: 0.16), value: ui.showResetAllConfirmation)
        .animation(.easeOut(duration: 0.16), value: model.shouldShowPermissionBanner)
        .onAppear {
            controller.onMenuOrWindowOpened()
        }
        .onDisappear {
            controller.clearWindowTransientState()
        }
    }

    // MARK: - Unified Concentric Header Bar

    private func headerBar(model: AppModel, ui: UIState) -> some View {
        HStack(spacing: 12) {
            // Leave room for macOS traffic-light window buttons on the top-left
            Spacer()
                .frame(width: 58)

            Text("MIC")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .fixedSize()

            // Status & full battery readout (never truncated)
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusDotColor(model: model))
                        .frame(width: 7, height: 7)
                    Text(model.connectionSummary)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .fixedSize()
                }

                HStack(spacing: 4) {
                    Image(systemName: model.batterySymbolName)
                        .font(.system(size: 13))
                    Text(model.batteryText)
                        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                        .fixedSize()
                }
                .foregroundStyle(model.isLowBattery ? Color.red : Color.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: RemoteLayout.innerCornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )

            Spacer()

            // Uniform concentric icon controls (8pt corner radius matching panel curvature)
            HStack(spacing: 6) {
                Button {
                    controller.togglePause()
                } label: {
                    Image(systemName: model.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(model.isPaused ? Color.accentColor : Color.primary)
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: RemoteLayout.innerCornerRadius, style: .continuous)
                                .fill(model.isPaused ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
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
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: RemoteLayout.innerCornerRadius, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 28, height: 28)
                .help("更多选项")
            }
        }
        .padding(.horizontal, RemoteLayout.horizontalMargin)
    }

    private func statusDotColor(model: AppModel) -> Color {
        if !model.isConnected { return .gray }
        if model.isPaused { return .orange }
        return .green
    }

    // MARK: - Non-Overlapping Notice & Confirmation Bars

    private func resetConfirmationBar(ui: UIState) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.counterclockwise")
                .font(.caption)
                .foregroundStyle(.orange)
            Text("确定将全部 13 颗按键恢复为默认映射？")
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer()
            Button("取消") {
                ui.showResetAllConfirmation = false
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
            .background(Color.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: RemoteLayout.panelWidth - RemoteLayout.horizontalMargin * 2)
        .glassEffect(.regular.tint(.orange.opacity(0.22)), in: .rect(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func noticeBar(model: AppModel) -> some View {
        if model.shouldShowPermissionBanner {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                Text("缺少权限：\(model.missingPermissions.joined(separator: "、"))")
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .fixedSize()

                Spacer()

                if !model.hasInputMonitoring {
                    compactBarButton("输入监控") { controller.openInputMonitoringSettings() }
                }
                if !model.hasAccessibility {
                    compactBarButton("辅助功能") { controller.openAccessibilitySettings() }
                }
                if model.needsBluetoothPermissionBanner {
                    compactBarButton("蓝牙") { controller.openBluetoothSettings() }
                }
                compactBarButton("刷新") { controller.refreshPermissionsAndSync() }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(width: RemoteLayout.panelWidth - RemoteLayout.horizontalMargin * 2)
            .glassEffect(.regular.tint(.orange.opacity(0.22)), in: .rect(cornerRadius: 12, style: .continuous))
        } else if let note = model.statusNote {
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(width: RemoteLayout.panelWidth - RemoteLayout.horizontalMargin * 2)
            .glassEffect(.regular, in: .rect(cornerRadius: 12, style: .continuous))
        }
    }

    private func compactBarButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.caption.weight(.medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.09))
            )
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
        .frame(width: RemoteLayout.panelWidth, height: RemoteLayout.stageHeight)
        .animation(.easeOut(duration: 0.14), value: items.map(\.key))
    }
}
