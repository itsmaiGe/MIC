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

// MARK: - Sculpted Anodized Silver & Matte Black RC003 Remote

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
        // Reveals sleek machined aluminum side thickness opposite the tilt direction
        return CGSize(
            width: -sin(yawRad) * 16.0,
            height: sin(pitchRad) * 12.0
        )
    }

    var body: some View {
        let sideOffset = focusSideOffset
        ZStack(alignment: .topLeading) {
            // Machined silver aluminum side-edge thickness (reveals cleanly when tilted in Focus Mode)
            if abs(sideOffset.width) > 0.2 || abs(sideOffset.height) > 0.2 {
                sideThicknessExtrusion(offset: sideOffset)
            }

            remoteChassis
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.50 : 0.22),
                    radius: editingKey != nil ? 16 : 13,
                    x: sideOffset.width * 0.55,
                    y: editingKey != nil ? 10 : 7
                )

            // Top row: metallic silver Power & Voice buttons
            silverTopButton(.power, center: RemoteLayout.remoteButtonCenter(for: .power))
            silverTopButton(.voice, center: RemoteLayout.remoteButtonCenter(for: .voice))

            // Matte black D-pad ring + OK center disc (single polar hit layer)
            unifiedWheel
                .position(RemoteLayout.dpadCenter)

            // Lower matte black circular buttons with crisp white icons
            blackRoundButton(.back, center: RemoteLayout.remoteButtonCenter(for: .back))
            blackRoundButton(.home, center: RemoteLayout.remoteButtonCenter(for: .home))
            blackRoundButton(.menu, center: RemoteLayout.remoteButtonCenter(for: .menu))

            // Matte black tall volume rocker capsule (+ / -)
            volumeRocker
                .position(
                    x: RemoteLayout.volumeRockerRect.midX,
                    y: RemoteLayout.volumeRockerRect.midY
                )

            blackRoundButton(.tv, center: RemoteLayout.remoteButtonCenter(for: .tv))
        }
        .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight, alignment: .topLeading)
        .opacity(isDimmed ? 0.68 : 1.0)
        .animation(.easeOut(duration: 0.18), value: isDimmed)
    }

    // MARK: - Side Thickness Extrusion (Machined Brushed Silver Aluminum Edge)

    private func sideThicknessExtrusion(offset: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: RemoteLayout.remoteCornerRadius, style: .continuous)
        let isLeftSideExposed = offset.width < 0
        return ZStack {
            ForEach([1.0, 0.86, 0.72, 0.58, 0.44, 0.30, 0.16], id: \.self) { t in
                shape
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.74, green: 0.755, blue: 0.775),
                                Color(red: 0.61, green: 0.625, blue: 0.645),
                                Color(red: 0.52, green: 0.535, blue: 0.555),
                                Color(red: 0.65, green: 0.665, blue: 0.685),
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
                                        Color.white.opacity(0.68),
                                        Color.white.opacity(0.18),
                                        Color.black.opacity(0.30),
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

    // MARK: - Anodized Silver Chassis (Flat Top & Bottom, Crisp Metallic Bevel)

    private var remoteChassis: some View {
        let shape = RoundedRectangle(cornerRadius: RemoteLayout.remoteCornerRadius, style: .continuous)
        return shape
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.89, green: 0.895, blue: 0.905),
                        Color(red: 0.825, green: 0.832, blue: 0.845),
                        Color(red: 0.765, green: 0.772, blue: 0.785),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                // Subtle cylindrical aluminum sheen across the width
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.08),
                            Color.white.opacity(0.28),
                            Color.white.opacity(0.06),
                            Color.black.opacity(0.09),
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
                            Color.white.opacity(0.88),
                            Color.white.opacity(0.30),
                            Color.black.opacity(0.22),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.0
                )
            )
            .overlay(
                shape.stroke(
                    Color.black.opacity(colorScheme == .dark ? 0.36 : 0.14),
                    lineWidth: 0.5
                )
            )
            .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight)
    }

    // MARK: - Top Row Silver Metallic Buttons (Power & Voice)

    private func silverTopButton(_ key: RemoteKey, center: CGPoint) -> some View {
        let pressed = pressedKeys.contains(key)
        let selected = (editingKey == key)
        let hovered = (hoveredKey == key)
        let size = RemoteLayout.topButtonDiameter

        let topColor: Color = pressed
            ? Color(red: 0.77, green: 0.78, blue: 0.795)
            : (hovered ? Color(red: 0.97, green: 0.975, blue: 0.985) : Color(red: 0.925, green: 0.93, blue: 0.94))
        let bottomColor: Color = pressed
            ? Color(red: 0.69, green: 0.70, blue: 0.715)
            : (hovered ? Color(red: 0.87, green: 0.88, blue: 0.89) : Color(red: 0.81, green: 0.82, blue: 0.835))

        let glyphColor: Color = {
            if pressed || selected { return Color.accentColor }
            return Color(white: hovered ? 0.06 : 0.16)
        }()

        return Button {
            onSelectKey(key)
        } label: {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.24))
                    .frame(width: size + 2, height: size + 2)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [topColor, bottomColor],
                            center: UnitPoint(x: 0.36, y: 0.30),
                            startRadius: 1,
                            endRadius: size * 0.68
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(pressed ? 0.30 : 0.86),
                                        Color.black.opacity(0.22),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.8
                            )
                    )
                    .overlay(
                        Circle()
                            .fill(Color.accentColor.opacity(pressed ? 0.24 : (selected ? 0.14 : 0)))
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                Color.accentColor.opacity(pressed ? 0.96 : (selected ? 0.92 : 0)),
                                lineWidth: pressed || selected ? 1.6 : 0
                            )
                    )

                Image(systemName: RemoteLayout.symbolName(for: key))
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(glyphColor)
                    .scaleEffect(0.5)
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

    // MARK: - Lower Matte Black Circular Buttons (Back, Home, Menu, TV)

    private func blackRoundButton(_ key: RemoteKey, center: CGPoint) -> some View {
        let pressed = pressedKeys.contains(key)
        let selected = (editingKey == key)
        let hovered = (hoveredKey == key)
        let size = RemoteLayout.lowerButtonDiameter

        return Button {
            onSelectKey(key)
        } label: {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.48))
                    .frame(width: size + 2, height: size + 2)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(white: pressed ? 0.14 : (hovered ? 0.28 : 0.22)),
                                Color(white: pressed ? 0.10 : (hovered ? 0.20 : 0.15)),
                            ],
                            center: UnitPoint(x: 0.36, y: 0.30),
                            startRadius: 1,
                            endRadius: size * 0.68
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(pressed ? 0.06 : 0.20),
                                        Color.black.opacity(0.48),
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
                                Color.accentColor.opacity(pressed ? 0.96 : (selected ? 0.90 : 0)),
                                lineWidth: pressed || selected ? 1.6 : 0
                            )
                    )

                blackButtonGlyph(for: key, emphasized: pressed || selected || hovered)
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
    private func blackButtonGlyph(for key: RemoteKey, emphasized: Bool) -> some View {
        let fg = Color.white.opacity(emphasized ? 0.98 : 0.86)
        if key == .tv {
            Text("TV")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(fg)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(fg, lineWidth: 1.7)
                )
                .scaleEffect(0.5)
        } else {
            Image(systemName: RemoteLayout.symbolName(for: key))
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(fg)
                .scaleEffect(0.5)
        }
    }

    // MARK: - Unified Matte Black D-Pad + OK Wheel (Single Polar Hit Layer)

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
                .fill(Color.black.opacity(0.48))
                .frame(width: outer + 3, height: outer + 3)

            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            Color(white: 0.21),
                            Color(white: 0.25),
                            Color(white: 0.17),
                            Color(white: 0.23),
                            Color(white: 0.18),
                            Color(white: 0.24),
                            Color(white: 0.21),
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
                                    Color.white.opacity(0.20),
                                    Color.white.opacity(0.05),
                                    Color.black.opacity(0.45),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.9
                        )
                )

            dpadSectorArtwork(.up, start: .degrees(-135), end: .degrees(-45), dotOffset: CGSize(width: 0, height: -37))
            dpadSectorArtwork(.right, start: .degrees(-45), end: .degrees(45), dotOffset: CGSize(width: 37, height: 0))
            dpadSectorArtwork(.down, start: .degrees(45), end: .degrees(135), dotOffset: CGSize(width: 0, height: 37))
            dpadSectorArtwork(.left, start: .degrees(135), end: .degrees(225), dotOffset: CGSize(width: -37, height: 0))

            Circle()
                .fill(Color.black.opacity(0.74))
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
                        ? Color.accentColor.opacity(0.38)
                        : (selected
                            ? Color.accentColor.opacity(0.24)
                            : (hovered ? Color.white.opacity(0.11) : Color.clear))
                )
                .overlay(
                    sector.stroke(
                        Color.accentColor.opacity(pressed ? 0.92 : (selected ? 0.78 : 0)),
                        lineWidth: pressed || selected ? 1.2 : 0
                    )
                )

            Circle()
                .fill(
                    pressed || selected
                        ? Color.white.opacity(0.95)
                        : Color.white.opacity(hovered ? 0.72 : 0.30)
                )
                .frame(width: 3.2, height: 3.2)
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
                        Color(white: pressed ? 0.13 : (hovered ? 0.28 : 0.22)),
                        Color(white: pressed ? 0.095 : (hovered ? 0.19 : 0.15)),
                    ],
                    center: UnitPoint(x: 0.36, y: 0.30),
                    startRadius: 2,
                    endRadius: size * 0.68
                )
            )
            .frame(width: size, height: size)
            .overlay(
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(pressed ? 0.06 : 0.20),
                                Color.black.opacity(0.48),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.85
                    )
            )
            .overlay(
                Circle()
                    .fill(Color.accentColor.opacity(pressed ? 0.30 : (selected ? 0.18 : 0)))
            )
            .overlay(
                Circle()
                    .strokeBorder(
                        Color.accentColor.opacity(pressed ? 0.96 : (selected ? 0.90 : 0)),
                        lineWidth: pressed || selected ? 1.6 : 0
                    )
            )
            .scaleEffect(pressed && !reduceMotion ? 0.96 : 1.0)
            .animation(.easeOut(duration: pressed ? 0.1 : 0.2), value: pressed)
            .animation(.easeOut(duration: 0.12), value: selected)
            .animation(.easeOut(duration: 0.1), value: hovered)
    }

    // MARK: - Matte Black Volume Rocker Capsule (+ / -)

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
            Capsule(style: .circular)
                .fill(Color.black.opacity(0.48))
                .frame(width: w + 2, height: h + 2)

            Capsule(style: .circular)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.23),
                            Color(white: 0.17),
                            Color(white: 0.21),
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
                                        ? Color.accentColor.opacity(0.32)
                                        : (upSelected
                                            ? Color.accentColor.opacity(0.20)
                                            : (upHovered ? Color.white.opacity(0.11) : Color.clear))
                                )
                            Image(systemName: "plus")
                                .font(.system(size: 21, weight: .medium))
                                .foregroundStyle(Color.white.opacity(upPressed || upSelected || upHovered ? 0.98 : 0.86))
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
                                        ? Color.accentColor.opacity(0.32)
                                        : (downSelected
                                            ? Color.accentColor.opacity(0.20)
                                            : (downHovered ? Color.white.opacity(0.11) : Color.clear))
                                )
                            Image(systemName: "minus")
                                .font(.system(size: 21, weight: .medium))
                                .foregroundStyle(Color.white.opacity(downPressed || downSelected || downHovered ? 0.98 : 0.86))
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
                    .clipShape(Capsule(style: .circular))
                )
                .overlay(
                    Capsule(style: .circular)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.20),
                                    Color.black.opacity(0.48),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.8
                        )
                )
                .overlay(
                    Capsule(style: .circular)
                        .strokeBorder(
                            Color.accentColor.opacity(
                                (upPressed || downPressed) ? 0.94 : ((upSelected || downSelected) ? 0.84 : 0)
                            ),
                            lineWidth: (upPressed || downPressed || upSelected || downSelected) ? 1.5 : 0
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
