import SwiftUI
import AppKit

struct SettingsView: View {
    let controller: AppController

    var body: some View {
        let model = controller.model
        VStack(spacing: 0) {
            topStatusBar(model: model)
            Divider()

            if model.isStandby {
                standbyBanner(model: model)
                Divider()
            }

            if model.shouldShowPermissionBanner {
                permissionBanner(model: model)
                Divider()
            }

            tableHeader
            Divider()

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(RemoteKey.allCases) { key in
                        keyRow(key: key, model: model)
                        Divider()
                    }
                }
            }

            Divider()
            bottomBar(model: model)
        }
        .frame(minWidth: 480, idealWidth: 496, maxWidth: 620, minHeight: 540, idealHeight: 560)
        .onAppear {
            controller.onMenuOrWindowOpened()
        }
        .onDisappear {
            controller.cancelShortcutRecording()
        }
    }

    // MARK: - Top Bar

    private func topStatusBar(model: AppModel) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusDotColor(model: model))
                    .frame(width: 8, height: 8)
                Text(model.connectionSummary)
                    .font(.headline)
            }

            Text("电量 \(model.batteryText)")
                .font(.subheadline)
                .foregroundStyle(model.isLowBattery ? .red : .secondary)

            Spacer()

            Toggle(
                "开机自启",
                isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { controller.setLaunchAtLogin($0) }
                )
            )
            .toggleStyle(.checkbox)
            .font(.subheadline)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func statusDotColor(model: AppModel) -> Color {
        if model.isStandby { return .orange }
        if !model.isConnected { return .gray }
        if model.isPaused { return .yellow }
        return .green
    }

    // MARK: - Standby Banner

    private func standbyBanner(model: AppModel) -> some View {
        HStack(spacing: 10) {
            Text(
                model.isRemoteMicRunning
                    ? "检测到无线麦正在运行，MIC 当前待机（不写映射、不注入按键）。"
                    : "无线麦已退出，正在自动接管按键映射…"
            )
            .font(.caption)
            .foregroundStyle(.primary)
            Spacer()
            if model.isRemoteMicRunning {
                Button("退出无线麦并接管") {
                    controller.quitRemoteMicAndTakeOver()
                }
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.12))
    }

    // MARK: - Permission Banner

    private func permissionBanner(model: AppModel) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("缺少权限：\(model.missingPermissions.joined(separator: "、"))")
                    .font(.caption)
                    .fontWeight(.medium)
                if !model.canInjectEvents {
                    Text("缺输入监控或辅助功能时仅保留 Fn 映射，其余键保持系统原生。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !model.hasInputMonitoring {
                Button("输入监控") { controller.openInputMonitoringSettings() }
                    .controlSize(.small)
            }
            if !model.hasAccessibility {
                Button("辅助功能") { controller.openAccessibilitySettings() }
                    .controlSize(.small)
            }
            if model.needsBluetoothPermissionBanner {
                Button("蓝牙") { controller.openBluetoothSettings() }
                    .controlSize(.small)
            }
            Button("刷新") { controller.refreshPermissionsAndSync() }
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.yellow.opacity(0.12))
    }

    // MARK: - 13-Key Table

    private var tableHeader: some View {
        HStack(spacing: 8) {
            Text("按键")
                .frame(width: 66, alignment: .leading)
            Text("单按")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("双击")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("连发")
                .frame(width: 44, alignment: .center)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func keyRow(key: RemoteKey, model: AppModel) -> some View {
        let binding = model.config.binding(for: key)
        let isPressed = model.pressedKeys.contains(key)
        let isRecordingSingle = model.recorderTarget == RecorderTarget(key: key, slot: .single)
        let isRecordingDouble = model.recorderTarget == RecorderTarget(key: key, slot: .double)

        return HStack(spacing: 8) {
            Text(key.displayName)
                .font(.system(.body, weight: isPressed ? .semibold : .regular))
                .frame(width: 66, alignment: .leading)

            Group {
                if isRecordingSingle {
                    ShortcutRecorderInlineView {
                        controller.cancelShortcutRecording()
                    }
                } else {
                    actionMenu(
                        current: binding.single,
                        allowFn: true,
                        isDoubleSlot: false,
                        onSelect: { action in
                            controller.updateAction(for: key, slot: .single, action: action)
                        },
                        onStartRecord: {
                            controller.startShortcutRecording(for: key, slot: .single)
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Group {
                if binding.isFn {
                    Text("—")
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 8)
                } else if isRecordingDouble {
                    ShortcutRecorderInlineView {
                        controller.cancelShortcutRecording()
                    }
                } else {
                    actionMenu(
                        current: binding.double,
                        allowFn: false,
                        isDoubleSlot: true,
                        onSelect: { action in
                            controller.updateAction(for: key, slot: .double, action: action)
                        },
                        onStartRecord: {
                            controller.startShortcutRecording(for: key, slot: .double)
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Group {
                if binding.isFn {
                    Text("—")
                        .foregroundStyle(.tertiary)
                } else {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { binding.repeatOnHold },
                            set: { controller.updateRepeat(for: key, enabled: $0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.checkbox)
                }
            }
            .frame(width: 44, alignment: .center)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 5)
        .background(isPressed ? Color.accentColor.opacity(0.18) : Color.clear)
    }

    private func actionMenu(
        current: KeyAction,
        allowFn: Bool,
        isDoubleSlot: Bool,
        onSelect: @escaping (KeyAction) -> Void,
        onStartRecord: @escaping () -> Void
    ) -> some View {
        Menu {
            Button("录制快捷键…", action: onStartRecord)

            if allowFn {
                Button("Fn（按住说话）") { onSelect(.fn) }
            }

            Menu("右键") {
                ForEach(RightClickMode.allCases, id: \.self) { mode in
                    Button(mode.displayName) { onSelect(.rightClick(mode)) }
                }
            }

            Menu("系统") {
                ForEach(SystemAction.allCases, id: \.self) { act in
                    Button(act.displayName) { onSelect(.system(act)) }
                }
            }

            Menu("媒体") {
                ForEach(MediaAction.allCases, id: \.self) { act in
                    Button(act.displayName) { onSelect(.media(act)) }
                }
            }

            Divider()

            Button("不做任何事") { onSelect(.none) }
        } label: {
            Text(current.displayTitle(isDoubleSlot: isDoubleSlot))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .menuStyle(.borderlessButton)
        .controlSize(.small)
    }

    // MARK: - Bottom Bar

    private func bottomBar(model: AppModel) -> some View {
        HStack(spacing: 10) {
            if let note = model.statusNote {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button("恢复默认") {
                controller.resetToDefaults()
            }
            Button("显示配置文件") {
                controller.revealConfigFile()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
