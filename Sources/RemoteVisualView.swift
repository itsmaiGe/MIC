import SwiftUI

// MARK: - D-Pad Sector Drawing Shape (Pure Artwork Only)

private struct AnnularSector: Shape {
    let innerRadius: CGFloat
    let outerRadius: CGFloat
    let startAngle: Angle
    let endAngle: Angle

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.addArc(center: center, radius: outerRadius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        path.addArc(center: center, radius: innerRadius, startAngle: endAngle, endAngle: startAngle, clockwise: true)
        path.closeSubpath()
        return path
    }
}

// MARK: - Sculpted Vector RC003 Remote

struct RemoteVisualView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pressedKeys: Set<RemoteKey>
    let editingKey: RemoteKey?
    let hoveredKey: RemoteKey?
    let isDimmed: Bool
    let onHoverKey: (RemoteKey?) -> Void
    let onSelectKey: (RemoteKey) -> Void

    private var dpadTilt: (x: CGFloat, y: CGFloat, angle: Double) {
        guard !reduceMotion else { return (0, 0, 0) }
        if pressedKeys.contains(.up) { return (1, 0, 4.5) }
        if pressedKeys.contains(.down) { return (-1, 0, 4.5) }
        if pressedKeys.contains(.left) { return (0, -1, 4.5) }
        if pressedKeys.contains(.right) { return (0, 1, 4.5) }
        return (0, 0, 0)
    }

    private var volumeTilt: Double {
        guard !reduceMotion else { return 0 }
        if pressedKeys.contains(.volumeUp) { return 5.0 }
        if pressedKeys.contains(.volumeDown) { return -5.0 }
        return 0
    }

    private var focusSideOffset: CGSize {
        guard !reduceMotion, let key = editingKey else { return .zero }
        let tilt = RemoteLayout.focusTilt(for: key)
        let yawRad = tilt.yaw * .pi / 180.0
        let pitchRad = tilt.pitch * .pi / 180.0
        // Reveals sleek matte/metallic side thickness opposite the tilt direction
        return CGSize(
            width: -sin(yawRad) * 16.0,
            height: sin(pitchRad) * 12.0
        )
    }

    var body: some View {
        let sideOffset = focusSideOffset
        ZStack(alignment: .topLeading) {
            // Subtle extruded side-edge silhouette (only reveals when tilted in Focus Mode)
            if abs(sideOffset.width) > 0.2 || abs(sideOffset.height) > 0.2 {
                sideThicknessExtrusion(offset: sideOffset)
            }

            remoteChassis
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.20),
                    radius: editingKey != nil ? 16 : 12,
                    x: sideOffset.width * 0.6,
                    y: editingKey != nil ? 10 : 6
                )

            roundButton(.power, center: RemoteLayout.remoteButtonCenter(for: .power))
            roundButton(.voice, center: RemoteLayout.remoteButtonCenter(for: .voice))

            // 方向环与 OK 键使用统一固定极坐标命中层，彻底消除重叠扇形抢事件
            unifiedWheel
                .position(RemoteLayout.dpadCenter)

            roundButton(.back, center: RemoteLayout.remoteButtonCenter(for: .back))
            roundButton(.home, center: RemoteLayout.remoteButtonCenter(for: .home))
            roundButton(.menu, center: RemoteLayout.remoteButtonCenter(for: .menu))

            volumeRocker
                .position(
                    x: RemoteLayout.volumeRockerRect.midX,
                    y: RemoteLayout.volumeRockerRect.midY
                )

            roundButton(.tv, center: RemoteLayout.remoteButtonCenter(for: .tv))
        }
        .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight, alignment: .topLeading)
        .opacity(isDimmed ? 0.72 : 1.0)
        .animation(.easeOut(duration: 0.18), value: isDimmed)
    }

    // MARK: - Side Thickness Extrusion (Action Button Side-Profile Depth)

    private func sideThicknessExtrusion(offset: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        let isLeftSideExposed = offset.width < 0
        return ZStack {
            // Smooth multi-step depth extrusion (zero corner ridges at macro zoom)
            ForEach([1.0, 0.86, 0.72, 0.58, 0.44, 0.30, 0.16], id: \.self) { t in
                shape
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(white: 0.33),
                                Color(white: 0.21),
                                Color(white: 0.14),
                                Color(white: 0.23),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay {
                        if t > 0.95 {
                            shape.strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.32),
                                        Color.white.opacity(0.08),
                                        Color.black.opacity(0.42),
                                    ],
                                    startPoint: isLeftSideExposed ? .leading : .trailing,
                                    endPoint: isLeftSideExposed ? .trailing : .leading
                                ),
                                lineWidth: 0.9
                            )
                        }
                    }
                    .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight)
                    .offset(x: offset.width * t, y: offset.height * t)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Chassis

    private var remoteChassis: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return shape
            .fill(
                LinearGradient(
                    colors: [
                        Color(white: 0.23),
                        Color(white: 0.16),
                        Color(white: 0.12),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.20),
                            Color.white.opacity(0.04),
                            Color.clear,
                            Color.black.opacity(0.20),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.30 : 0.22),
                            Color.white.opacity(colorScheme == .dark ? 0.10 : 0.06),
                            Color.black.opacity(0.32),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            )
            .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight)
    }

    // MARK: - Round Button

    private func roundButton(_ key: RemoteKey, center: CGPoint) -> some View {
        let pressed = pressedKeys.contains(key)
        let selected = (editingKey == key)
        let hovered = (hoveredKey == key)
        let size = RemoteLayout.roundButtonDiameter

        return Button {
            onSelectKey(key)
        } label: {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.42))
                    .frame(width: size + 2, height: size + 2)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(white: pressed ? 0.18 : (hovered ? 0.33 : 0.27)),
                                Color(white: pressed ? 0.12 : (hovered ? 0.22 : 0.18)),
                            ],
                            center: UnitPoint(x: 0.38, y: 0.32),
                            startRadius: 1,
                            endRadius: size * 0.65
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(pressed ? 0.08 : 0.24),
                                        Color.black.opacity(0.40),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.8
                            )
                    )
                    .overlay(
                        Circle()
                            .fill(Color.accentColor.opacity(pressed ? 0.30 : (selected ? 0.18 : 0)))
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                Color.accentColor.opacity(pressed ? 0.95 : (selected ? 0.85 : 0)),
                                lineWidth: pressed || selected ? 1.5 : 0
                            )
                    )

                roundButtonGlyph(for: key, emphasized: pressed || selected || hovered)
            }
            .scaleEffect(pressed && !reduceMotion ? 0.94 : 1.0)
            .animation(.easeOut(duration: pressed ? 0.1 : 0.2), value: pressed)
            .animation(.easeOut(duration: 0.12), value: selected)
            .animation(.easeOut(duration: 0.1), value: hovered)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(key.displayName)
        .contentShape(Circle())
        .onHover { inside in
            if inside {
                onHoverKey(key)
            } else if hoveredKey == key {
                onHoverKey(nil)
            }
        }
        .position(center)
    }

    @ViewBuilder
    private func roundButtonGlyph(for key: RemoteKey, emphasized: Bool) -> some View {
        let fg = Color.white.opacity(emphasized ? 0.96 : 0.72)
        // Render at 2x font size scaled 0.5x so macro 2.05x close-up stays razor-sharp
        if key == .tv {
            Text("TV")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(fg)
                .scaleEffect(0.5)
        } else {
            Image(systemName: RemoteLayout.symbolName(for: key))
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(key == .power && !emphasized ? Color.red.opacity(0.84) : fg)
                .scaleEffect(0.5)
        }
    }

    // MARK: - Unified D-Pad + OK Wheel (Single Polar Hit Layer)

    private var unifiedWheel: some View {
        let frameSize = RemoteLayout.dpadFrameSize
        return ZStack {
            wheelArtwork
                .allowsHitTesting(false)

            okArtwork
                .allowsHitTesting(false)

            // 唯一且不随按压倾斜的交互命中层
            Color.clear
                .frame(width: frameSize, height: frameSize)
                .contentShape(Circle())
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case .active(let point):
                        let hit = RemoteLayout.wheelKey(at: point)
                        if let hit {
                            if hoveredKey != hit {
                                onHoverKey(hit)
                            }
                        } else if let current = hoveredKey, RemoteLayout.wheelKeys.contains(current) {
                            onHoverKey(nil)
                        }
                    case .ended:
                        if let current = hoveredKey, RemoteLayout.wheelKeys.contains(current) {
                            onHoverKey(nil)
                        }
                    }
                }
                .gesture(
                    SpatialTapGesture(coordinateSpace: .local)
                        .onEnded { value in
                            if let key = RemoteLayout.wheelKey(at: value.location) {
                                onSelectKey(key)
                            }
                        }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("方向盘与确认键")
        }
        .frame(width: frameSize, height: frameSize)
    }

    private var wheelArtwork: some View {
        let outer = RemoteLayout.dpadOuterDiameter
        let inner = RemoteLayout.dpadInnerDiameter
        let tilt = dpadTilt

        return ZStack {
            Circle()
                .fill(Color.black.opacity(0.50))
                .frame(width: outer + 4, height: outer + 4)

            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            Color(white: 0.25),
                            Color(white: 0.30),
                            Color(white: 0.21),
                            Color(white: 0.28),
                            Color(white: 0.22),
                            Color(white: 0.28),
                            Color(white: 0.25),
                        ],
                        center: .center
                    )
                )
                .frame(width: outer, height: outer)
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.26),
                                    Color.white.opacity(0.06),
                                    Color.black.opacity(0.42),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )

            dpadSectorArtwork(.up, start: .degrees(-135), end: .degrees(-45), dotOffset: CGSize(width: 0, height: -38))
            dpadSectorArtwork(.right, start: .degrees(-45), end: .degrees(45), dotOffset: CGSize(width: 38, height: 0))
            dpadSectorArtwork(.down, start: .degrees(45), end: .degrees(135), dotOffset: CGSize(width: 0, height: 38))
            dpadSectorArtwork(.left, start: .degrees(135), end: .degrees(225), dotOffset: CGSize(width: -38, height: 0))

            Circle()
                .fill(Color.black.opacity(0.68))
                .frame(width: inner, height: inner)
        }
        .frame(width: outer + 4, height: outer + 4)
        .rotation3DEffect(
            .degrees(tilt.angle),
            axis: (x: tilt.x, y: tilt.y, z: 0),
            perspective: 0.5
        )
        .animation(.easeOut(duration: 0.14), value: tilt.angle)
    }

    private func dpadSectorArtwork(
        _ key: RemoteKey,
        start: Angle,
        end: Angle,
        dotOffset: CGSize
    ) -> some View {
        let outerR = RemoteLayout.dpadOuterDiameter / 2
        let innerR = RemoteLayout.dpadInnerDiameter / 2
        let pressed = pressedKeys.contains(key)
        let selected = (editingKey == key)
        let hovered = (hoveredKey == key)
        let sector = AnnularSector(innerRadius: innerR, outerRadius: outerR, startAngle: start, endAngle: end)

        return ZStack {
            sector
                .fill(
                    pressed
                        ? Color.accentColor.opacity(0.40)
                        : (selected
                            ? Color.accentColor.opacity(0.24)
                            : (hovered ? Color.white.opacity(0.11) : Color.clear))
                )
                .overlay(
                    sector.stroke(
                        Color.accentColor.opacity(pressed ? 0.92 : (selected ? 0.72 : 0)),
                        lineWidth: pressed || selected ? 1.2 : 0
                    )
                )

            Circle()
                .fill(
                    pressed || selected
                        ? Color.white.opacity(0.95)
                        : Color.white.opacity(hovered ? 0.78 : 0.44)
                )
                .frame(width: 3.5, height: 3.5)
                .offset(dotOffset)
        }
        .frame(width: RemoteLayout.dpadOuterDiameter, height: RemoteLayout.dpadOuterDiameter)
        .animation(.easeOut(duration: pressed ? 0.1 : 0.2), value: pressed)
        .animation(.easeOut(duration: 0.12), value: selected)
        .animation(.easeOut(duration: 0.1), value: hovered)
    }

    private var okArtwork: some View {
        let key: RemoteKey = .ok
        let pressed = pressedKeys.contains(key)
        let selected = (editingKey == key)
        let hovered = (hoveredKey == key)
        let size = RemoteLayout.okDiameter

        return Circle()
            .fill(
                RadialGradient(
                    colors: [
                        Color(white: pressed ? 0.17 : (hovered ? 0.34 : 0.27)),
                        Color(white: pressed ? 0.12 : (hovered ? 0.21 : 0.17)),
                    ],
                    center: UnitPoint(x: 0.36, y: 0.32),
                    startRadius: 2,
                    endRadius: size * 0.65
                )
            )
            .frame(width: size, height: size)
            .overlay(
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(pressed ? 0.08 : 0.26),
                                Color.black.opacity(0.42),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.9
                    )
            )
            .overlay(
                Circle()
                    .fill(Color.accentColor.opacity(pressed ? 0.32 : (selected ? 0.18 : 0)))
            )
            .overlay(
                Circle()
                    .strokeBorder(
                        Color.accentColor.opacity(pressed ? 0.95 : (selected ? 0.85 : 0)),
                        lineWidth: pressed || selected ? 1.5 : 0
                    )
            )
            .scaleEffect(pressed && !reduceMotion ? 0.96 : 1.0)
            .animation(.easeOut(duration: pressed ? 0.1 : 0.2), value: pressed)
            .animation(.easeOut(duration: 0.12), value: selected)
            .animation(.easeOut(duration: 0.1), value: hovered)
    }

    // MARK: - Volume Rocker Capsule

    private var volumeRocker: some View {
        let w = RemoteLayout.volumeRockerRect.width
        let h = RemoteLayout.volumeRockerRect.height
        let upPressed = pressedKeys.contains(.volumeUp)
        let downPressed = pressedKeys.contains(.volumeDown)
        let upSelected = (editingKey == .volumeUp)
        let downSelected = (editingKey == .volumeDown)
        let upHovered = (hoveredKey == .volumeUp)
        let downHovered = (hoveredKey == .volumeDown)

        return ZStack {
            Capsule(style: .continuous)
                .fill(Color.black.opacity(0.44))
                .frame(width: w + 2, height: h + 2)

            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.27),
                            Color(white: 0.20),
                            Color(white: 0.27),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: w, height: h)
                .overlay(
                    VStack(spacing: 0) {
                        ZStack {
                            Rectangle()
                                .fill(
                                    upPressed
                                        ? Color.accentColor.opacity(0.34)
                                        : (upSelected
                                            ? Color.accentColor.opacity(0.18)
                                            : (upHovered ? Color.white.opacity(0.10) : Color.clear))
                                )
                            Image(systemName: "plus")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(upPressed || upSelected || upHovered ? 0.96 : 0.72))
                                .scaleEffect(0.5)
                        }
                        .frame(width: w, height: h / 2)
                        .contentShape(Rectangle())
                        .onTapGesture { onSelectKey(.volumeUp) }
                        .onHover { inside in
                            if inside {
                                onHoverKey(.volumeUp)
                            } else if hoveredKey == .volumeUp {
                                onHoverKey(nil)
                            }
                        }

                        ZStack {
                            Rectangle()
                                .fill(
                                    downPressed
                                        ? Color.accentColor.opacity(0.34)
                                        : (downSelected
                                            ? Color.accentColor.opacity(0.18)
                                            : (downHovered ? Color.white.opacity(0.10) : Color.clear))
                                )
                            Image(systemName: "minus")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(downPressed || downSelected || downHovered ? 0.96 : 0.72))
                                .scaleEffect(0.5)
                        }
                        .frame(width: w, height: h / 2)
                        .contentShape(Rectangle())
                        .onTapGesture { onSelectKey(.volumeDown) }
                        .onHover { inside in
                            if inside {
                                onHoverKey(.volumeDown)
                            } else if hoveredKey == .volumeDown {
                                onHoverKey(nil)
                            }
                        }
                    }
                    .clipShape(Capsule(style: .continuous))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            Color.white.opacity(0.22),
                            lineWidth: 0.8
                        )
                )
        }
        .rotation3DEffect(
            .degrees(volumeTilt),
            axis: (x: 1, y: 0, z: 0),
            perspective: 0.5
        )
        .animation(.easeOut(duration: 0.14), value: volumeTilt)
        .animation(.easeOut(duration: 0.12), value: upSelected || downSelected)
    }
}
