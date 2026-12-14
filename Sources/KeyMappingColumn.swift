import SwiftUI

struct KeyMappingColumn: View {
    let side: MappingSide
    let controller: AppController

    var body: some View {
        let groups = RemoteLayout.groups(for: side)
        GlassEffectContainer(spacing: 8) {
            ZStack(alignment: .topLeading) {
                ForEach(groups) { group in
                    groupCard(group)
                        .offset(x: 0, y: RemoteLayout.remoteTopY + group.topY)
                }
            }
            .frame(width: RemoteLayout.columnWidth, height: RemoteLayout.stageHeight, alignment: .topLeading)
        }
    }

    private func groupCard(_ group: MappingGroup) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(group.keys.enumerated()), id: \.element.id) { idx, key in
                if idx > 0 {
                    Divider()
                        .opacity(0.16)
                        .padding(.horizontal, 10)
                }
                keyRow(key)
            }
        }
        .frame(width: RemoteLayout.columnWidth)
        .glassEffect(.regular, in: .rect(cornerRadius: 16, style: .continuous))
    }

    private func keyRow(_ key: RemoteKey) -> some View {
        let model = controller.model
        let ui = controller.ui
        let binding = model.config.binding(for: key)
        let isPressed = model.pressedKeys.contains(key)
        let isSelected = (ui.editingKey == key)
        let isHovered = (ui.hoveredKey == key)

        return Button {
            controller.toggleEditing(for: key)
        } label: {
            HStack(spacing: 8) {
                if side == .left {
                    rowText(key: key, binding: binding, alignment: .trailing)
                    keyIcon(key: key, active: isPressed || isSelected)
                } else {
                    keyIcon(key: key, active: isPressed || isSelected)
                    rowText(key: key, binding: binding, alignment: .leading)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: RemoteLayout.columnWidth, height: RemoteLayout.rowHeight)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(rowHighlightColor(pressed: isPressed, selected: isSelected, hovered: isHovered))
                    .padding(3)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside {
                ui.hoveredKey = key
            } else if ui.hoveredKey == key {
                ui.hoveredKey = nil
            }
        }
        .animation(.easeOut(duration: isPressed ? 0.1 : 0.26), value: isPressed)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .popover(
            isPresented: Binding(
                get: { ui.editingKey == key },
                set: { presented in
                    if !presented && ui.editingKey == key {
                        controller.closeEditor()
                    }
                }
            ),
            arrowEdge: side == .left ? .trailing : .leading
        ) {
            KeyEditorPopover(key: key, controller: controller)
        }
    }

    private func rowText(key: RemoteKey, binding: KeyBinding, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 1) {
            HStack(spacing: 6) {
                if alignment == .trailing {
                    Text(binding.single.displayTitle())
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(binding.single == .none ? .secondary : .primary)
                        .lineLimit(1)
                    Text(key.displayName)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text(key.displayName)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(binding.single.displayTitle())
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(binding.single == .none ? .secondary : .primary)
                        .lineLimit(1)
                }
            }

            if let secondary = binding.secondarySummary {
                Text(secondary)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment == .trailing ? .trailing : .leading)
    }

    private func keyIcon(key: RemoteKey, active: Bool) -> some View {
        Image(systemName: RemoteLayout.symbolName(for: key))
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(active ? Color.accentColor : Color.secondary)
            .frame(width: 20, height: 20)
    }

    private func rowHighlightColor(pressed: Bool, selected: Bool, hovered: Bool) -> Color {
        if pressed { return Color.accentColor.opacity(0.24) }
        if selected { return Color.accentColor.opacity(0.16) }
        if hovered { return Color.primary.opacity(0.06) }
        return .clear
    }
}
