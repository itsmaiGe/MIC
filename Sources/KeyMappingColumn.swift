import SwiftUI

struct KeyMappingColumn: View {
    @Environment(\.colorScheme) private var colorScheme

    let side: MappingSide
    let controller: AppController

    var body: some View {
        let groups = RemoteLayout.groups(for: side)
        ZStack(alignment: .topLeading) {
            ForEach(groups) { group in
                groupCard(group)
                    .offset(x: 0, y: RemoteLayout.remoteTopY + group.topY)
            }
        }
        .frame(width: RemoteLayout.columnWidth, height: RemoteLayout.stageHeight, alignment: .topLeading)
    }

    private func groupCard(_ group: MappingGroup) -> some View {
        let shape = RoundedRectangle(cornerRadius: RemoteLayout.cardCornerRadius, style: .continuous)
        return VStack(spacing: 0) {
            ForEach(Array(group.keys.enumerated()), id: \.element.id) { idx, key in
                let isLast = (idx == group.keys.count - 1)
                keyRow(key)
                    .overlay(alignment: .bottom) {
                        if !isLast {
                            Rectangle()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08))
                                .frame(height: 0.5)
                                .padding(.horizontal, 10)
                        }
                    }
            }
        }
        .frame(width: RemoteLayout.columnWidth)
        .background(
            shape.fill(Color.primary.opacity(colorScheme == .dark ? 0.065 : 0.045))
        )
        .overlay(
            shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.09), lineWidth: 0.5)
        )
        .clipShape(shape)
    }

    private func keyRow(_ key: RemoteKey) -> some View {
        let model = controller.model
        let ui = controller.ui
        let binding = model.config.binding(for: key)
        let isPressed = model.pressedKeys.contains(key)
        let isSelected = (ui.editingKey == key)
        let isHovered = (ui.hoveredKey == key)

        let fullTooltip: String = {
            if let sec = binding.secondarySummary {
                return "\(key.displayName)：\(binding.single.displayTitle())（\(sec)）"
            }
            return "\(key.displayName)：\(binding.single.displayTitle())"
        }()

        return Button {
            controller.toggleEditing(for: key)
        } label: {
            HStack(spacing: 8) {
                if side == .left {
                    actionBadges(binding: binding, alignTrailing: true)
                    keyNameLabel(key: key, alignment: .trailing)
                    keyIcon(key: key, active: isPressed || isSelected)
                } else {
                    keyIcon(key: key, active: isPressed || isSelected)
                    keyNameLabel(key: key, alignment: .leading)
                    actionBadges(binding: binding, alignTrailing: false)
                }
            }
            .padding(.horizontal, 10)
            .frame(width: RemoteLayout.columnWidth, height: RemoteLayout.rowHeight)
            .background(
                RoundedRectangle(cornerRadius: RemoteLayout.rowHighlightRadius, style: .continuous)
                    .fill(rowHighlightColor(pressed: isPressed, selected: isSelected, hovered: isHovered))
                    .padding(3)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(fullTooltip)
        .onHover { inside in
            if inside {
                ui.hoveredKey = key
            } else if ui.hoveredKey == key {
                ui.hoveredKey = nil
            }
        }
        .animation(.easeOut(duration: isPressed ? 0.1 : 0.22), value: isPressed)
        .animation(.easeOut(duration: 0.12), value: isSelected)
        .animation(.easeOut(duration: 0.1), value: isHovered)
    }

    private func keyNameLabel(key: RemoteKey, alignment: Alignment) -> some View {
        Text(key.displayName)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .frame(width: 42, alignment: alignment)
    }

    private func actionBadges(binding: KeyBinding, alignTrailing: Bool) -> some View {
        HStack(spacing: 5) {
            if alignTrailing {
                Spacer(minLength: 0)
                secondaryBadge(for: binding)
                primaryActionBadge(for: binding)
            } else {
                primaryActionBadge(for: binding)
                secondaryBadge(for: binding)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func primaryActionBadge(for binding: KeyBinding) -> some View {
        let title = compactPrimaryTitle(for: binding.single)
        let isEmpty = (binding.single == .none)
        return Text(title)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(isEmpty ? .secondary : .primary)
            .lineLimit(1)
            .truncationMode(.tail)
            .layoutPriority(2)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(isEmpty ? 0.04 : 0.08))
            )
    }

    @ViewBuilder
    private func secondaryBadge(for binding: KeyBinding) -> some View {
        if let text = binding.secondarySummary {
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
        }
    }

    private func compactPrimaryTitle(for action: KeyAction) -> String {
        switch action {
        case .rightClick(.contextKey): return "菜单键"
        case .rightClick(.mouseCursor): return "右键 · 鼠标"
        case .none: return "无"
        default: return action.displayTitle()
        }
    }

    private func keyIcon(key: RemoteKey, active: Bool) -> some View {
        Image(systemName: RemoteLayout.symbolName(for: key))
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(active ? Color.accentColor : Color.secondary)
            .frame(width: 18, height: 18)
    }

    private func rowHighlightColor(pressed: Bool, selected: Bool, hovered: Bool) -> Color {
        if pressed { return Color.accentColor.opacity(0.24) }
        if selected { return Color.accentColor.opacity(0.15) }
        if hovered { return Color.primary.opacity(0.06) }
        return .clear
    }
}
