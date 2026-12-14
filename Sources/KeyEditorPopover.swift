import SwiftUI

struct KeyEditorPopover: View {
    let key: RemoteKey
    let controller: AppController

    var body: some View {
        let model = controller.model
        let binding = model.config.binding(for: key)
        let isDefault = (binding == AppConfig.defaultBinding(for: key))
        let isRecordingSingle = (model.recorderTarget == RecorderTarget(key: key, slot: .single))
        let isRecordingDouble = (model.recorderTarget == RecorderTarget(key: key, slot: .double))

        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: RemoteLayout.symbolName(for: key))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 22, height: 22)
                    .background(Color.accentColor.opacity(0.14), in: Circle())
                Text(key.displayName)
                    .font(.headline)
                Spacer()
            }

            Divider()

            // Single press
            VStack(alignment: .leading, spacing: 5) {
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
                }
            }

            // Double click
            VStack(alignment: .leading, spacing: 5) {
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
                    .disabled(binding.isFn)
                    .opacity(binding.isFn ? 0.45 : 1.0)
                }
            }

            // Repeat on hold
            Toggle(
                "长按连发",
                isOn: Binding(
                    get: { binding.repeatOnHold },
                    set: { controller.updateRepeat(for: key, enabled: $0) }
                )
            )
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(binding.isFn)
            .opacity(binding.isFn ? 0.45 : 1.0)

            // Contextual explanation
            if binding.isFn {
                Text("Fn 由系统直接处理，按住说话零延迟。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if binding.double != .none {
                Text("设了双击时，单按会晚约 \(model.config.timing.doubleClickMs) 毫秒触发。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // Reset single key
            HStack {
                Spacer()
                Button("恢复此键默认") {
                    controller.resetKey(key)
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(isDefault ? .secondary : Color.accentColor)
                .disabled(isDefault)
            }
        }
        .padding(14)
        .frame(width: 260)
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
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .menuStyle(.borderedButton)
        .controlSize(.regular)
    }
}
