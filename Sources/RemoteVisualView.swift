import SwiftUI
import AppKit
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

// MARK: - Unified True-3D Perspective Projection (Single Matrix Shared with AppKit Hit Layer)

struct PerspectiveTiltEffect: GeometryEffect {
    var yaw: Double
    var pitch: Double
    var roll: Double
    var anchor: UnitPoint

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, CGFloat>> {
        get {
            AnimatablePair(
                AnimatablePair(yaw, pitch),
                AnimatablePair(roll, anchor.y)
            )
        }
        set {
            yaw = newValue.first.first
            pitch = newValue.first.second
            roll = newValue.second.first
            anchor = UnitPoint(x: anchor.x, y: newValue.second.second)
        }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let anchorPoint = CGPoint(x: size.width * anchor.x, y: size.height * anchor.y)
        let m = RemoteLayout.perspectiveTransform(yaw: yaw, pitch: pitch, roll: roll, anchorPoint: anchorPoint)
        return ProjectionTransform(m)
    }
}

// MARK: - Native AppKit Remote Interaction Layer (Exact Inverse-3D Hit Test + performDrag)

struct RemoteInteractionOverlay: NSViewRepresentable {
    let editingKey: RemoteKey?
    let isCanvasExpanded: Bool
    let reduceMotion: Bool
    let isEnabled: Bool
    let suppressHover: Bool
    let onHoverKey: (RemoteKey?) -> Void
    let onSelectKey: (RemoteKey) -> Void
    let onWindowDragged: () -> Void

    func makeNSView(context: Context) -> RemoteInteractionNSView {
        let view = RemoteInteractionNSView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ nsView: RemoteInteractionNSView, context: Context) {
        nsView.editingKey = editingKey
        nsView.isCanvasExpanded = isCanvasExpanded
        nsView.reduceMotion = reduceMotion
        nsView.isInteractionEnabled = isEnabled
        nsView.suppressHover = suppressHover
        nsView.onHoverKey = onHoverKey
        nsView.onSelectKey = onSelectKey
        nsView.onWindowDragged = onWindowDragged
        if !isEnabled {
            nsView.clearTransientInteraction(asyncNotify: true)
        } else if suppressHover {
            nsView.clearHoverOnly(asyncNotify: true)
        }
    }
}

final class RemoteInteractionNSView: NSView {
    var editingKey: RemoteKey?
    var isCanvasExpanded: Bool = false
    var reduceMotion: Bool = false
    var isInteractionEnabled: Bool = true
    var suppressHover: Bool = false
    var onHoverKey: ((RemoteKey?) -> Void)?
    var onSelectKey: ((RemoteKey) -> Void)?
    var onWindowDragged: (() -> Void)?

    private var trackingArea: NSTrackingArea?
    private var downEvent: NSEvent?
    private var downScreenPoint: NSPoint?
    private var pressedKey: RemoteKey?
    private var lastHoveredKey: RemoteKey?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func clearTransientInteraction(asyncNotify: Bool = false) {
        resetPointerState()
        clearHoverOnly(asyncNotify: asyncNotify)
    }

    func clearHoverOnly(asyncNotify: Bool = false) {
        guard lastHoveredKey != nil else { return }
        lastHoveredKey = nil
        if asyncNotify {
            let cb = onHoverKey
            DispatchQueue.main.async { cb?(nil) }
        } else {
            onHoverKey?(nil)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isInteractionEnabled else { return nil }
        let localInSelf = convert(point, from: superview)
        guard let remotePt = RemoteLayout.remoteLocalPoint(
            fromStagePoint: localInSelf,
            editingKey: editingKey,
            isCanvasExpanded: isCanvasExpanded,
            reduceMotion: reduceMotion
        ) else {
            return nil
        }
        return RemoteLayout.isInsideRemoteBody(remotePt) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    private func remoteKey(for event: NSEvent) -> RemoteKey? {
        let stagePt = convert(event.locationInWindow, from: nil)
        guard let remotePt = RemoteLayout.remoteLocalPoint(
            fromStagePoint: stagePt,
            editingKey: editingKey,
            isCanvasExpanded: isCanvasExpanded,
            reduceMotion: reduceMotion
        ), RemoteLayout.isInsideRemoteBody(remotePt) else {
            return nil
        }
        return RemoteLayout.hitKey(at: remotePt)
    }

    private func updateHover(_ key: RemoteKey?) {
        let effectiveKey = suppressHover ? nil : key
        if lastHoveredKey != effectiveKey {
            lastHoveredKey = effectiveKey
            onHoverKey?(effectiveKey)
        }
    }

    private func resetPointerState() {
        downEvent = nil
        downScreenPoint = nil
        pressedKey = nil
    }

    override func mouseMoved(with event: NSEvent) {
        guard isInteractionEnabled else {
            updateHover(nil)
            return
        }
        updateHover(remoteKey(for: event))
    }

    override func mouseExited(with event: NSEvent) {
        updateHover(nil)
    }

    override func mouseDown(with event: NSEvent) {
        guard isInteractionEnabled else { return }
        downEvent = event
        downScreenPoint = NSEvent.mouseLocation
        pressedKey = remoteKey(for: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down = downEvent, let start = downScreenPoint else { return }
        let cur = NSEvent.mouseLocation
        guard hypot(cur.x - start.x, cur.y - start.y) > 5 else { return }

        // 先清状态，再交由 WindowServer 执行原生拖拽（期间系统可能不回调 mouseUp）
        resetPointerState()
        updateHover(nil)
        onWindowDragged?()
        window?.performDrag(with: down)
    }

    override func mouseUp(with event: NSEvent) {
        defer { resetPointerState() }
        guard isInteractionEnabled,
              downEvent != nil,
              let key = pressedKey,
              key == remoteKey(for: event) else {
            return
        }
        onSelectKey?(key)
    }
}

// MARK: - Sculpted Matte Black Vector RC003 Remote (Pure Artwork Only, 2x Metal Plane)

struct RemoteVisualView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pressedKeys: Set<RemoteKey>
    let editingKey: RemoteKey?
    let hoveredKey: RemoteKey?
    let isDimmed: Bool
    let isVoiceStreaming: Bool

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
        let supersample: CGFloat = 1.5

        ZStack {
            // 轻量 GPU 侧壁厚度层 + 阴影：置于静态 Metal 纹理之外，缩放/3D 旋转期间零离屏重绘
            sideThicknessExtrusion(offset: sideOffset)
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.44 : 0.22),
                    radius: editingKey != nil ? 14 : 10,
                    x: sideOffset.width * 0.55,
                    y: editingKey != nil ? 9 : 6
                )

            // 1.5x Retina 静态离屏机身+按键平面：仅在按键态切换时单次光栅化，缩放动画全程纯 GPU 120Hz 合成
            ZStack(alignment: .topLeading) {
                remoteChassis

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
            }
            .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight, alignment: .topLeading)
            .scaleEffect(supersample)
            .frame(
                width: RemoteLayout.remoteWidth * supersample,
                height: RemoteLayout.remoteHeight * supersample
            )
            .drawingGroup(opaque: false)
            .transaction { $0.animation = nil }
            .scaleEffect(1.0 / supersample)
            .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight)
        }
        .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight)
        .opacity(isDimmed ? 0.72 : 1.0)
        .animation(.easeOut(duration: 0.18), value: isDimmed)
        .allowsHitTesting(false)
    }

    // MARK: - Lightweight Sculpted Side Thickness Extrusion (2-Layer GPU)

    private func sideThicknessExtrusion(offset: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: RemoteLayout.remoteCornerRadius, style: .continuous)
        let isLeftSideExposed = offset.width < 0
        let hasThickness = abs(offset.width) > 0.2 || abs(offset.height) > 0.2
        return ZStack {
            shape
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.30),
                            Color(white: 0.19),
                            Color(white: 0.13),
                            Color(white: 0.21),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    if hasThickness {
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
                .offset(x: offset.width, y: offset.height)

            if hasThickness {
                shape
                    .fill(Color(white: 0.17))
                    .frame(width: RemoteLayout.remoteWidth, height: RemoteLayout.remoteHeight)
                    .offset(x: offset.width * 0.5, y: offset.height * 0.5)
            }
        }
    }

    // MARK: - Chassis

    private var remoteChassis: some View {
        let shape = RoundedRectangle(cornerRadius: RemoteLayout.remoteCornerRadius, style: .continuous)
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
        let micActive = (key == .voice && isVoiceStreaming)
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
                        .fill(micActive ? Color.green.opacity(0.24) : Color.white.opacity(pressed ? 0.22 : (selected ? 0.14 : 0)))
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            micActive ? Color.green.opacity(0.92) : Color.white.opacity(pressed ? 0.95 : (selected ? 0.85 : 0)),
                            lineWidth: (micActive || pressed || selected) ? 1.4 : 0
                        )
                )

            roundButtonGlyph(for: key, emphasized: micActive || pressed || selected || hovered, micActive: micActive)
        }
        .scaleEffect(pressed && !reduceMotion ? 0.94 : 1.0)
        .position(center)
    }

    @ViewBuilder
    private func roundButtonGlyph(for key: RemoteKey, emphasized: Bool, micActive: Bool) -> some View {
        let fg = micActive ? Color.green : Color.white.opacity(emphasized ? 0.98 : 0.72)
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
