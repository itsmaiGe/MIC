import SwiftUI

struct KeyMappingColumn: View {
    @Environment(\.colorScheme) private var colorScheme

    let side: MappingSide
    let controller: AppController

    var body: some View {
        let groups = RemoteLayout.groups(for: side)
        GlassEffectContainer(spacing: 10) {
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
                let isLast = (idx == group.keys.count - 1)
                keyRow(key)
                    .overlay(alignment: .bottom) {
                        if !isLast {
                            Rectangle()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08))
                                .frame(height: 0.5)
                                .padding(.horizontal, 12)
                        }
                    }
            }
        }
        .frame(width: RemoteLayout.columnWidth)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: RemoteLayout.cardCornerRadius, style: .continuous))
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
            HStack(spacing: 10) {
                if side == .left {
                    // Pure icon + action (zero redundant key name text)
                    actionContent(binding: binding, alignTrailing: true)
                    keyIcon(key: key, active: isPressed || isSelected)
                } else {
                    keyIcon(key: key, active: isPressed || isSelected)
                    actionContent(binding: binding, alignTrailing: false)
                }
            }
            .padding(.horizontal, 12)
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

    private func actionContent(binding: KeyBinding, alignTrailing: Bool) -> some View {
        HStack(spacing: 6) {
            if alignTrailing {
                Spacer(minLength: 0)
                secondaryText(for: binding)
                primaryText(for: binding)
            } else {
                primaryText(for: binding)
                secondaryText(for: binding)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func primaryText(for binding: KeyBinding) -> some View {
        let title = compactPrimaryTitle(for: binding.single)
        let isEmpty = (binding.single == .none)
        return Text(title)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(isEmpty ? .tertiary : .primary)
            .lineLimit(1)
            .truncationMode(.tail)
            .layoutPriority(2)
    }

    @ViewBuilder
    private func secondaryText(for binding: KeyBinding) -> some View {
        if let text = binding.secondarySummary {
            Text(text)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .layoutPriority(1)
        }
    }

    private func compactPrimaryTitle(for action: KeyAction) -> String {
        switch action {
        case .rightClick(.contextKey): return "菜单键"
        case .rightClick(.mouseCursor): return "鼠标右键"
        case .none: return "—"
        default: return action.displayTitle()
        }
    }

    private func keyIcon(key: RemoteKey, active: Bool) -> some View {
        Image(systemName: RemoteLayout.symbolName(for: key))
            .font(.system(size: 12.5, weight: .medium))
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
