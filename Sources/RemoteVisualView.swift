import SwiftUI
import QuartzCore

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

// MARK: - Unified True-3D Perspective Projection (Single Matrix: Chassis + Icons Deform Together)

struct PerspectiveTiltEffect: GeometryEffect {
    var yaw: Double
    var pitch: Double
    var roll: Double
    var anchor: UnitPoint

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(yaw, AnimatablePair(pitch, roll)) }
        set {
            yaw = newValue.first
            pitch = newValue.second.first
            roll = newValue.second.second
        }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard abs(yaw) > 0.01 || abs(pitch) > 0.01 || abs(roll) > 0.01 else {
            return ProjectionTransform(.identity)
        }
        let ax = size.width * anchor.x
        let ay = size.height * anchor.y

        var rot = CATransform3DIdentity
        rot.m34 = -1.0 / 620.0
        rot = CATransform3DRotate(rot, CGFloat(yaw * .pi / 180.0), 0, 1, 0)
        rot = CATransform3DRotate(rot, CGFloat(pitch * .pi / 180.0), 1, 0, 0)
        rot = CATransform3DRotate(rot, CGFloat(roll * .pi / 180.0), 0, 0, 1)

        let toOrigin = CATransform3DMakeTranslation(-ax, -ay, 0)
        let back = CATransform3DMakeTranslation(ax, ay, 0)
        let combined = CATransform3DConcat(CATransform3DConcat(toOrigin, rot), back)
        return ProjectionTransform(combined)
    }
}

// MARK: - Sculpted Matte Black Vector RC003 Remote (Monochrome Platinum Spotlight + Rigid 3D Surface)

struct RemoteVisualView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pressedKeys: Set<RemoteKey>
    let editingKey: RemoteKey?
    let hoveredKey: RemoteKey?
    let isDimmed: Bool
    let onHoverKey: (RemoteKey?) -> Void
    let onSelectKey: (RemoteKey) -> Void
    let onDragChanged: () -> Void
    let onDragEnded: () -> Void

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
        return CGSize(
            width: -sin(yawRad) * 14.0,
            height: sin(pitchRad) * 10.0
        )
    }

    var body: some View {
        let sideOffset = focusSideOffset
        let padX: CGFloat = 28
        let padY: CGFloat = 28

        ZStack {
            // 1. Flattened 2x supersampled Metal plane: chassis + side wall + ALL 13 button icons
            //    deform together under the exact same 3D perspective matrix.
            ZStack(alignment: .topLeading) {
                if abs(sideOffset.width) > 0.2 || abs(sideOffset.height) > 0.2 {
                    sideThicknessExtrusion(offset: sideOffset)
                        .offset(x: padX, y: padY)
                }

                remoteChassis
                    .shadow(
                        color: Color.black.opacity(colorScheme == .dark ? 0.46 : 0.22),
                        radius: editingKey != nil ? 16 : 12,
                        x: sideOffset.width * 0.55,
                        y: editingKey != nil ? 10 : 7
                    )
                    .offset(x: padX, y: padY)

                ZStack(alignment: .topLeading) {
                    roundButtonArtwork(.power, center: RemoteLayout.remoteButtonCenter(for: .power))
                    roundButtonArtwork(.voice, center: RemoteLayout.remoteButtonCenter(for: .voice))

                    ZStack {
                        wheelArtwork
                        okArtwork
                    }
                    .frame(width: RemoteLayout.dpadFrameSize, height: RemoteLayout.dpadFrameSize)
                    .position(RemoteLayout.dpadCenter)

                    roundButtonArtwork(.back, center: RemoteLayout.remoteButtonCenter(for: .back))
                    roundButtonArtwork(.home, center: RemoteLayout.remoteButtonCenter(for: .home))
                    roundButtonArtwork(.menu, center: RemoteLayout.remoteButtonCenter(for: .menu))

                    volumeRockerArtwork
                        .position(
                            x: RemoteLayout.volumeRockerRect.midX,
                            y: RemoteLayout.volumeRockerRect.midY
                        )

                    roundButtonArtwork(.tv, center: RemoteLayout.remoteButtonCenter(for: .tv))
                }
                .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight, alignment: .topLeading)
                .offset(x: padX, y: padY)
            }
            .frame(
                width: RemoteLayout.remoteWidth + padX * 2,
                height: RemoteLayout.remoteHeight + padY * 2,
                alignment: .topLeading
            )
            .scaleEffect(2.0)
            .frame(
                width: (RemoteLayout.remoteWidth + padX * 2) * 2,
                height: (RemoteLayout.remoteHeight + padY * 2) * 2
            )
            .drawingGroup(opaque: false)
            .scaleEffect(0.5)
            .frame(
                width: RemoteLayout.remoteWidth + padX * 2,
                height: RemoteLayout.remoteHeight + padY * 2
            )
            .allowsHitTesting(false)

            // 2. Unified 13-key hit & window-drag layer in exact 140x368 local coordinates
            //    Drag > 5pt moves the borderless floating remote smoothly; tap <= 5pt selects the key.
            Color.clear
                .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight)
                .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case .active(let point):
                        let hit = RemoteLayout.hitKey(at: point)
                        if hoveredKey != hit {
                            onHoverKey(hit)
                        }
                    case .ended:
                        if hoveredKey != nil {
                            onHoverKey(nil)
                        }
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { value in
                            if hypot(value.translation.width, value.translation.height) > 5 {
                                onDragChanged()
                            }
                        }
                        .onEnded { value in
                            if hypot(value.translation.width, value.translation.height) > 5 {
                                onDragEnded()
                            } else if let key = RemoteLayout.hitKey(at: value.startLocation) {
                                onSelectKey(key)
                            }
                        }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("小米蓝牙遥控器")
        }
        .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight)
        .opacity(isDimmed ? 0.72 : 1.0)
        .animation(.easeOut(duration: 0.18), value: isDimmed)
    }

    // MARK: - Side Thickness Extrusion

    private func sideThicknessExtrusion(offset: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        let isLeftSideExposed = offset.width < 0
        return ZStack {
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

    // MARK: - Round Button Artwork (Monochrome Luminous Spotlight)

    private func roundButtonArtwork(_ key: RemoteKey, center: CGPoint) -> some View {
        let pressed = pressedKeys.contains(key)
        let selected = (editingKey == key)
        let hovered = (hoveredKey == key)
        let size = RemoteLayout.roundButtonDiameter

        return ZStack {
            Circle()
                .fill(Color.black.opacity(0.42))
                .frame(width: size + 2, height: size + 2)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(white: pressed ? 0.22 : (selected ? 0.36 : (hovered ? 0.33 : 0.27))),
                            Color(white: pressed ? 0.15 : (selected ? 0.25 : (hovered ? 0.22 : 0.18))),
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
                                    Color.white.opacity(pressed ? 0.10 : 0.24),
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
                        .fill(Color.white.opacity(pressed ? 0.22 : (selected ? 0.14 : 0)))
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            Color.white.opacity(pressed ? 0.95 : (selected ? 0.85 : 0)),
                            lineWidth: pressed || selected ? 1.4 : 0
                        )
                )

            roundButtonGlyph(for: key, emphasized: pressed || selected || hovered)
        }
        .scaleEffect(pressed && !reduceMotion ? 0.94 : 1.0)
        .position(center)
    }

    @ViewBuilder
    private func roundButtonGlyph(for key: RemoteKey, emphasized: Bool) -> some View {
        let fg = Color.white.opacity(emphasized ? 0.98 : 0.72)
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

    // MARK: - D-Pad + OK Artwork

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
                        ? Color.white.opacity(0.26)
                        : (selected
                            ? Color.white.opacity(0.18)
                            : (hovered ? Color.white.opacity(0.10) : Color.clear))
                )
                .overlay(
                    sector.stroke(
                        Color.white.opacity(pressed ? 0.90 : (selected ? 0.74 : 0)),
                        lineWidth: pressed || selected ? 1.2 : 0
                    )
                )

            Circle()
                .fill(
                    pressed || selected
                        ? Color.white
                        : Color.white.opacity(hovered ? 0.78 : 0.44)
                )
                .frame(width: 3.5, height: 3.5)
                .offset(dotOffset)
        }
        .frame(width: RemoteLayout.dpadOuterDiameter, height: RemoteLayout.dpadOuterDiameter)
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
                        Color(white: pressed ? 0.22 : (selected ? 0.36 : (hovered ? 0.34 : 0.27))),
                        Color(white: pressed ? 0.14 : (selected ? 0.24 : (hovered ? 0.21 : 0.17))),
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
                                Color.white.opacity(pressed ? 0.10 : 0.26),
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
                    .fill(Color.white.opacity(pressed ? 0.22 : (selected ? 0.14 : 0)))
            )
            .overlay(
                Circle()
                    .strokeBorder(
                        Color.white.opacity(pressed ? 0.95 : (selected ? 0.85 : 0)),
                        lineWidth: pressed || selected ? 1.4 : 0
                    )
            )
            .scaleEffect(pressed && !reduceMotion ? 0.96 : 1.0)
    }

    // MARK: - Volume Rocker Artwork

    private var volumeRockerArtwork: some View {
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
                .fill(Color.black.opacity(0.44))
                .frame(width: w + 2, height: h + 2)

            Capsule(style: .circular)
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
                                        ? Color.white.opacity(0.24)
                                        : (upSelected
                                            ? Color.white.opacity(0.16)
                                            : (upHovered ? Color.white.opacity(0.09) : Color.clear))
                                )
                            Image(systemName: "plus")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(upPressed || upSelected || upHovered ? 0.98 : 0.72))
                                .scaleEffect(0.5)
                        }
                        .frame(width: w, height: h / 2)

                        ZStack {
                            Rectangle()
                                .fill(
                                    downPressed
                                        ? Color.white.opacity(0.24)
                                        : (downSelected
                                            ? Color.white.opacity(0.16)
                                            : (downHovered ? Color.white.opacity(0.09) : Color.clear))
                                )
                            Image(systemName: "minus")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(downPressed || downSelected || downHovered ? 0.98 : 0.72))
                                .scaleEffect(0.5)
                        }
                        .frame(width: w, height: h / 2)
                    }
                    .clipShape(Capsule(style: .circular))
                )
                .overlay(
                    Capsule(style: .circular)
                        .strokeBorder(
                            Color.white.opacity(0.22),
                            lineWidth: 0.8
                        )
                )
                .overlay(
                    Capsule(style: .circular)
                        .strokeBorder(
                            Color.white.opacity(
                                (upPressed || downPressed) ? 0.95 : ((upSelected || downSelected) ? 0.82 : 0)
                            ),
                            lineWidth: (upPressed || downPressed || upSelected || downSelected) ? 1.4 : 0
                        )
                )
        }
        .rotation3DEffect(
            .degrees(volumeTilt),
            axis: (x: 1, y: 0, z: 0),
            perspective: 0.5
        )
    }
}
