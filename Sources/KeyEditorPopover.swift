import SwiftUI

struct KeyEditorBar: View {
    let key: RemoteKey
    let controller: AppController

    var body: some View {
        let model = controller.model
        let binding = model.config.binding(for: key)
        let isDefault = (binding == AppConfig.defaultBinding(for: key))
        let isRecordingSingle = (model.recorderTarget == RecorderTarget(key: key, slot: .single))
        let isRecordingDouble = (model.recorderTarget == RecorderTarget(key: key, slot: .double))
        let isRecordingAny = model.isRecordingShortcut

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: RemoteLayout.symbolName(for: key))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 22, height: 22)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                Text("编辑「\(key.displayName)」")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: true, vertical: false)

                if binding.isFn {
                    Text("Fn 由系统直接处理")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if binding.double != .none {
                    Text("设了双击时，单按会晚约 \(model.config.timing.doubleClickMs)ms")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button("恢复默认") {
                    controller.resetKey(key)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(isDefault || isRecordingAny ? Color.secondary.opacity(0.5) : Color.accentColor)
                .disabled(isDefault || isRecordingAny)

                Button {
                    controller.closeEditor()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("关闭编辑")
            }

            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Text("单按")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                    if isRecordingSingle {
                        ShortcutRecorderInlineView {
                            controller.cancelShortcutRecording()
                        }
                        .frame(width: 196)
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
                        .frame(width: 196)
                        .disabled(isRecordingAny)
                    }
                }

                HStack(spacing: 6) {
                    Text("双击")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                    if isRecordingDouble {
                        ShortcutRecorderInlineView {
                            controller.cancelShortcutRecording()
                        }
                        .frame(width: 196)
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
                        .frame(width: 196)
                        .disabled(binding.isFn || isRecordingAny)
                        .opacity(binding.isFn ? 0.45 : 1.0)
                    }
                }

                Spacer(minLength: 4)

                Toggle(
                    "长按连发",
                    isOn: Binding(
                        get: { binding.repeatOnHold },
                        set: { controller.updateRepeat(for: key, enabled: $0) }
                    )
                )
                .toggleStyle(.switch)
                .controlSize(.small)
                .fixedSize()
                .disabled(!binding.canRepeat || isRecordingAny)
                .opacity(binding.canRepeat ? 1.0 : 0.45)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: RemoteLayout.panelWidth - RemoteLayout.horizontalMargin * 2)
        .glassEffect(.regular, in: .rect(cornerRadius: RemoteLayout.cardCornerRadius, style: .continuous))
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
                    .font(.system(size: 12))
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
