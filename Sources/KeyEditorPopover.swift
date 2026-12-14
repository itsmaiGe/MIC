import SwiftUI

/// Action Button 特写模式右侧的独立液态玻璃按键编辑卡
struct KeyFocusEditorCard: View {
    let key: RemoteKey
    let controller: AppController

    var body: some View {
        let model = controller.model
        let binding = model.config.binding(for: key)
        let isDefault = (binding == AppConfig.defaultBinding(for: key))
        let isRecordingSingle = (model.recorderTarget == RecorderTarget(key: key, slot: .single))
        let isRecordingDouble = (model.recorderTarget == RecorderTarget(key: key, slot: .double))
        let isRecordingAny = model.isRecordingShortcut

        VStack(alignment: .leading, spacing: 14) {
            // Header: back button + key icon + key name
            HStack(spacing: 8) {
                Button {
                    controller.closeEditor()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text("全部")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("返回总览")

                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    Image(systemName: RemoteLayout.symbolName(for: key))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    Text(key.displayName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                }
            }

            Divider()
                .opacity(0.18)

            // Single press
            VStack(alignment: .leading, spacing: 6) {
                Text("单按")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                    .disabled(isRecordingAny)
                }
            }

            // Double click
            VStack(alignment: .leading, spacing: 6) {
                Text("双击")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if isRecordingDouble {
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
                    .disabled(binding.isFn || isRecordingAny)
                    .opacity(binding.isFn ? 0.45 : 1.0)
                }
            }

            // Repeat on hold
            HStack {
                Text("长按连发")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.primary)
                Spacer()
                Toggle(
                    "",
                    isOn: Binding(
                        get: { binding.repeatOnHold },
                        set: { controller.updateRepeat(for: key, enabled: $0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .disabled(!binding.canRepeat || isRecordingAny)
            .opacity(binding.canRepeat ? 1.0 : 0.45)

            // Contextual note
            if binding.isFn {
                Text("Fn 由系统直接处理")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if binding.double != .none {
                Text("设了双击时，单按延迟约 \(model.config.timing.doubleClickMs)ms")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()
                .opacity(0.18)

            // Footer: reset this key
            HStack {
                Spacer()
                Button("恢复此键默认") {
                    controller.resetKey(key)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(isDefault || isRecordingAny ? Color.secondary.opacity(0.45) : Color.accentColor)
                .disabled(isDefault || isRecordingAny)
            }
        }
        .padding(16)
        .frame(width: RemoteLayout.focusEditorWidth)
        .glassEffect(.regular, in: .rect(cornerRadius: RemoteLayout.editorCornerRadius, style: .continuous))
        .onDisappear {
            controller.cancelShortcutRecording()
        }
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
            HStack(spacing: 6) {
                Text(current.displayTitle(isDoubleSlot: isDoubleSlot))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }
}
