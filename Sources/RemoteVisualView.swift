import SwiftUI

// MARK: - D-Pad Sector Shape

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

    let pressedKeys: Set<RemoteKey>
    let editingKey: RemoteKey?
    let hoveredKey: RemoteKey?
    let isDimmed: Bool
    let onHoverKey: (RemoteKey?) -> Void
    let onSelectKey: (RemoteKey) -> Void

    private var dpadTilt: (x: CGFloat, y: CGFloat, angle: Double) {
        if pressedKeys.contains(.up) { return (1, 0, 5.0) }
        if pressedKeys.contains(.down) { return (-1, 0, 5.0) }
        if pressedKeys.contains(.left) { return (0, -1, 5.0) }
        if pressedKeys.contains(.right) { return (0, 1, 5.0) }
        return (0, 0, 0)
    }

    private var volumeTilt: Double {
        if pressedKeys.contains(.volumeUp) { return 6.0 }
        if pressedKeys.contains(.volumeDown) { return -6.0 }
        return 0
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Soft separation halo in Dark Mode
            if colorScheme == .dark {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                    .frame(width: RemoteLayout.remoteWidth + 8, height: RemoteLayout.remoteVisibleHeight - 20)
                    .blur(radius: 14)
                    .offset(x: -4, y: 4)
            }

            remoteChassis
                .drawingGroup()
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.28),
                    radius: 18,
                    x: 0,
                    y: 10
                )

            // Interactive button layer on top of static chassis
            roundButton(.power, center: RemoteLayout.remoteButtonCenter(for: .power))
            roundButton(.voice, center: RemoteLayout.remoteButtonCenter(for: .voice))

            dpadWheel
                .position(RemoteLayout.dpadCenter)

            okButton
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
        .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteVisibleHeight, alignment: .topLeading)
        .opacity(isDimmed ? 0.52 : 1.0)
        .animation(.easeOut(duration: 0.2), value: isDimmed)
    }

    // MARK: - Chassis

    private var remoteChassis: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return ZStack(alignment: .top) {
            shape
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.24),
                            Color(white: 0.16),
                            Color(white: 0.12),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    // Subtle cylindrical curvature shading left-to-right
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.black.opacity(0.24),
                                Color.white.opacity(0.05),
                                Color.clear,
                                Color.black.opacity(0.24),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                )
                .overlay(
                    // Specular top-bright / bottom-dim rim
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.34 : 0.24),
                                Color.white.opacity(colorScheme == .dark ? 0.12 : 0.06),
                                Color.black.opacity(0.35),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                )
                .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteBodyHeight)
        }
        .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteVisibleHeight, alignment: .top)
        .clipped()
        .mask(
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0.0),
                    .init(
                        color: .black,
                        location: (RemoteLayout.remoteVisibleHeight - RemoteLayout.remoteFadeHeight) / RemoteLayout.remoteVisibleHeight
                    ),
                    .init(color: .clear, location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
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
                // Subtle outer recess
                Circle()
                    .fill(Color.black.opacity(0.45))
                    .frame(width: size + 2, height: size + 2)

                // Tactile convex cap
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(white: pressed ? 0.18 : (hovered ? 0.34 : 0.28)),
                                Color(white: pressed ? 0.12 : (hovered ? 0.23 : 0.18)),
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
                                        Color.white.opacity(pressed ? 0.08 : 0.26),
                                        Color.black.opacity(0.45),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.8
                            )
                    )
                    .overlay(
                        Circle()
                            .fill(Color.accentColor.opacity(pressed ? 0.28 : (selected ? 0.16 : 0)))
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
            .shadow(
                color: Color.accentColor.opacity(pressed ? 0.55 : (selected ? 0.35 : 0)),
                radius: pressed ? 7 : 5
            )
            .scaleEffect(pressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: pressed ? 0.1 : 0.22), value: pressed)
            .animation(.easeOut(duration: 0.15), value: selected)
            .animation(.easeOut(duration: 0.12), value: hovered)
        }
        .buttonStyle(.plain)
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
        if key == .tv {
            Text("TV")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(fg)
        } else {
            Image(systemName: RemoteLayout.symbolName(for: key))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(key == .power && !emphasized ? Color.red.opacity(0.82) : fg)
        }
    }

    // MARK: - D-Pad Wheel

    private var dpadWheel: some View {
        let outer = RemoteLayout.dpadOuterDiameter
        let inner = RemoteLayout.dpadInnerDiameter
        let tilt = dpadTilt

        return ZStack {
            // Outer recessed groove
            Circle()
                .fill(Color.black.opacity(0.55))
                .frame(width: outer + 4, height: outer + 4)

            // Continuous matte frosted ring
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            Color(white: 0.25),
                            Color(white: 0.31),
                            Color(white: 0.21),
                            Color(white: 0.29),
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
                                    Color.white.opacity(0.28),
                                    Color.white.opacity(0.06),
                                    Color.black.opacity(0.45),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )

            // 4 interactive directional sectors
            dpadSector(.up, start: .degrees(-135), end: .degrees(-45), dotOffset: CGSize(width: 0, height: -39))
            dpadSector(.right, start: .degrees(-45), end: .degrees(45), dotOffset: CGSize(width: 39, height: 0))
            dpadSector(.down, start: .degrees(45), end: .degrees(135), dotOffset: CGSize(width: 0, height: 39))
            dpadSector(.left, start: .degrees(135), end: .degrees(225), dotOffset: CGSize(width: -39, height: 0))

            // 2pt dark seam around OK center
            Circle()
                .fill(Color.black.opacity(0.7))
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

    private func dpadSector(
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
                            ? Color.accentColor.opacity(0.22)
                            : (hovered ? Color.white.opacity(0.10) : Color.clear))
                )
                .overlay(
                    sector.stroke(
                        Color.accentColor.opacity(pressed ? 0.9 : (selected ? 0.7 : 0)),
                        lineWidth: pressed || selected ? 1.2 : 0
                    )
                )
                .contentShape(sector)
                .onTapGesture {
                    onSelectKey(key)
                }
                .onHover { inside in
                    if inside {
                        onHoverKey(key)
                    } else if hoveredKey == key {
                        onHoverKey(nil)
                    }
                }

            Circle()
                .fill(
                    pressed || selected
                        ? Color.white.opacity(0.95)
                        : Color.white.opacity(hovered ? 0.72 : 0.42)
                )
                .frame(width: 3.5, height: 3.5)
                .offset(dotOffset)
                .allowsHitTesting(false)
        }
        .frame(width: RemoteLayout.dpadOuterDiameter, height: RemoteLayout.dpadOuterDiameter)
        .animation(.easeOut(duration: pressed ? 0.1 : 0.22), value: pressed)
        .animation(.easeOut(duration: 0.14), value: selected)
        .animation(.easeOut(duration: 0.12), value: hovered)
    }

    // MARK: - Center OK Button

    private var okButton: some View {
        let key: RemoteKey = .ok
        let pressed = pressedKeys.contains(key)
        let selected = (editingKey == key)
        let hovered = (hoveredKey == key)
        let size = RemoteLayout.okDiameter

        return Button {
            onSelectKey(key)
        } label: {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(white: pressed ? 0.17 : (hovered ? 0.34 : 0.28)),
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
                                    Color.white.opacity(pressed ? 0.08 : 0.28),
                                    Color.black.opacity(0.45),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.9
                        )
                )
                .overlay(
                    Circle()
                        .fill(Color.accentColor.opacity(pressed ? 0.30 : (selected ? 0.16 : 0)))
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            Color.accentColor.opacity(pressed ? 0.95 : (selected ? 0.85 : 0)),
                            lineWidth: pressed || selected ? 1.5 : 0
                        )
                )
                .shadow(
                    color: Color.accentColor.opacity(pressed ? 0.55 : (selected ? 0.35 : 0)),
                    radius: pressed ? 7 : 5
                )
                .scaleEffect(pressed ? 0.96 : 1.0)
                .animation(.easeOut(duration: pressed ? 0.1 : 0.22), value: pressed)
                .animation(.easeOut(duration: 0.14), value: selected)
                .animation(.easeOut(duration: 0.12), value: hovered)
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .onHover { inside in
            if inside {
                onHoverKey(key)
            } else if hoveredKey == key {
                onHoverKey(nil)
            }
        }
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
                .fill(Color.black.opacity(0.48))
                .frame(width: w + 2, height: h + 2)

            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.28),
                            Color(white: 0.20),
                            Color(white: 0.28),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: w, height: h)
                .overlay(
                    VStack(spacing: 0) {
                        // Upper half: Volume +
                        ZStack {
                            Rectangle()
                                .fill(
                                    upPressed
                                        ? Color.accentColor.opacity(0.32)
                                        : (upSelected
                                            ? Color.accentColor.opacity(0.18)
                                            : (upHovered ? Color.white.opacity(0.09) : Color.clear))
                                )
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(upPressed || upSelected || upHovered ? 0.96 : 0.72))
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

                        // Lower half: Volume -
                        ZStack {
                            Rectangle()
                                .fill(
                                    downPressed
                                        ? Color.accentColor.opacity(0.32)
                                        : (downSelected
                                            ? Color.accentColor.opacity(0.18)
                                            : (downHovered ? Color.white.opacity(0.09) : Color.clear))
                                )
                            Image(systemName: "minus")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(downPressed || downSelected || downHovered ? 0.96 : 0.72))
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
                            (upPressed || downPressed || upSelected || downSelected)
                                ? Color.accentColor.opacity(0.85)
                                : Color.white.opacity(0.22),
                            lineWidth: (upPressed || downPressed || upSelected || downSelected) ? 1.4 : 0.8
                        )
                )
                .shadow(
                    color: Color.accentColor.opacity((upPressed || downPressed) ? 0.45 : ((upSelected || downSelected) ? 0.28 : 0)),
                    radius: 6
                )
        }
        .rotation3DEffect(
            .degrees(volumeTilt),
            axis: (x: 1, y: 0, z: 0),
            perspective: 0.5
        )
        .animation(.easeOut(duration: 0.14), value: volumeTilt)
        .animation(.easeOut(duration: 0.14), value: upSelected || downSelected)
    }
}
