import Foundation
import CoreGraphics
import QuartzCore

enum RemoteLayout {
    // Borderless transparent floating canvas (zero visible frame, generous shadow & vertical spotlight travel)
    static let overviewWidth: CGFloat = 264
    static let overviewHeight: CGFloat = 478
    static let focusWidth: CGFloat = 500
    static let focusHeight: CGFloat = 740

    static let remoteWidth: CGFloat = 140
    static let remoteHeight: CGFloat = 368
    static let remoteCornerRadius: CGFloat = 28
    static let remoteTopY: CGFloat = 36

    // Bottom floating dock dimensions (steady width prevents abrupt jump on hover)
    static let dockWidth: CGFloat = 154
    static let dockHeight: CGFloat = 32
    static let dockOffsetBelowRemoteCenter: CGFloat = 216

    // Whole-remote close-up 3D spotlight (1.44x = 202x530, >2.0x area, 100% intact, ZERO fade mask)
    // Right-side mapping menu stays fixed at focusSpotlightY; remote glides up/down to bring the clicked key to the menu!
    static let focusZoomScale: CGFloat = 1.44
    static let focusEditorWidth: CGFloat = 168
    static let focusEditorTrailingMargin: CGFloat = 34
    static let focusSpotlightY: CGFloat = focusHeight / 2

    // Concentric Liquid Glass radii
    static let cardCornerRadius: CGFloat = 18
    static let menuCornerRadius: CGFloat = 16

    static let remoteOverviewCenter = CGPoint(
        x: overviewWidth / 2,
        y: remoteTopY + remoteHeight / 2
    )

    static let remoteExpandedNeutralCenter = CGPoint(
        x: 152,
        y: focusSpotlightY
    )

    static var focusEditorCenterX: CGFloat {
        focusWidth - focusEditorTrailingMargin - focusEditorWidth / 2
    }

    static func stageSize(isCanvasExpanded: Bool) -> CGSize {
        isCanvasExpanded
            ? CGSize(width: focusWidth, height: focusHeight)
            : CGSize(width: overviewWidth, height: overviewHeight)
    }

    /// 菜单固定在垂直中轴 focusSpotlightY；遥控器随点击按键上下平移动画，把所选按键送到菜单旁，同时保证整机与阴影绝不裁切
    static func remoteCenter(for editingKey: RemoteKey?, isCanvasExpanded: Bool) -> CGPoint {
        guard isCanvasExpanded else {
            return remoteOverviewCenter
        }
        guard let key = editingKey else {
            return remoteExpandedNeutralCenter
        }
        let buttonY = remoteButtonCenter(for: key).y
        let idealY = focusSpotlightY - (buttonY - remoteHeight / 2) * focusZoomScale
        let halfZoomedHeight = (remoteHeight * focusZoomScale) / 2
        let safeMargin: CGFloat = 26
        let clampedY = min(
            max(idealY, halfZoomedHeight + safeMargin),
            focusHeight - halfZoomedHeight - safeMargin
        )
        return CGPoint(x: remoteExpandedNeutralCenter.x, y: clampedY)
    }

    // Remote local coordinates (origin = top-left of 140x368 body)
    static let dpadCenter = CGPoint(x: 70, y: 134)
    static let dpadFrameSize: CGFloat = 110
    static let dpadOuterDiameter: CGFloat = 106
    static let dpadInnerDiameter: CGFloat = 48
    static let okDiameter: CGFloat = 44
    static let roundButtonDiameter: CGFloat = 30
    static let volumeRockerRect = CGRect(x: 85, y: 217, width: 30, height: 72)

    static let wheelKeys: Set<RemoteKey> = [.up, .down, .left, .right, .ok]

    static func remoteButtonCenter(for key: RemoteKey) -> CGPoint {
        switch key {
        case .power: return CGPoint(x: 40, y: 38)
        case .voice: return CGPoint(x: 100, y: 38)
        case .up: return CGPoint(x: 70, y: 96)
        case .down: return CGPoint(x: 70, y: 172)
        case .left: return CGPoint(x: 32, y: 134)
        case .right: return CGPoint(x: 108, y: 134)
        case .ok: return CGPoint(x: 70, y: 134)
        case .back: return CGPoint(x: 40, y: 232)
        case .home: return CGPoint(x: 40, y: 274)
        case .menu: return CGPoint(x: 40, y: 316)
        case .volumeUp: return CGPoint(x: 100, y: 235)
        case .volumeDown: return CGPoint(x: 100, y: 271)
        case .tv: return CGPoint(x: 100, y: 316)
        }
    }

    /// 整机放大特写 3D 侧倾视角（单位：度）：
    /// 全程保持自然手持仰角（pitch 恒为正，杜绝下半区倒扣压顶感），左右列随按键自然侧转，中轴三键（上/确定/下）保持一致视角不突变
    static func focusTilt(for key: RemoteKey?) -> (pitch: Double, yaw: Double, roll: Double) {
        guard let key else { return (0, 0, 0) }
        switch key {
        case .power:      return (6, 17, -1.6)
        case .voice:      return (6, -17, 1.6)
        case .up:         return (7, 10, -1.0)
        case .left:       return (8, 18, -1.6)
        case .ok:         return (8, 10, -1.0)
        case .right:      return (8, -18, 1.6)
        case .down:       return (9, 10, -1.0)
        case .back:       return (10, 17, -1.6)
        case .volumeUp:   return (10, -17, 1.6)
        case .home:       return (11, 17, -1.6)
        case .volumeDown: return (11, -17, 1.6)
        case .menu:       return (12, 17, -1.6)
        case .tv:         return (12, -17, 1.6)
        }
    }

    /// 统一的 3D 透视变换矩阵（绘制层与 AppKit 命中层共享同一真相源）
    static func perspectiveTransform(yaw: Double, pitch: Double, roll: Double, anchorPoint: CGPoint) -> CATransform3D {
        guard abs(yaw) > 0.01 || abs(pitch) > 0.01 || abs(roll) > 0.01 else {
            return CATransform3DIdentity
        }
        var rot = CATransform3DIdentity
        rot.m34 = -1.0 / 680.0
        rot = CATransform3DRotate(rot, CGFloat(yaw * .pi / 180.0), 0, 1, 0)
        rot = CATransform3DRotate(rot, CGFloat(pitch * .pi / 180.0), 1, 0, 0)
        rot = CATransform3DRotate(rot, CGFloat(roll * .pi / 180.0), 0, 0, 1)

        let toOrigin = CATransform3DMakeTranslation(-anchorPoint.x, -anchorPoint.y, 0)
        let back = CATransform3DMakeTranslation(anchorPoint.x, anchorPoint.y, 0)
        return CATransform3DConcat(CATransform3DConcat(toOrigin, rot), back)
    }

    /// 将舞台坐标系（左上角原点）中的鼠标点通过精确 3×3 逆透视单应矩阵反算到遥控器 140×368 局部坐标
    static func remoteLocalPoint(
        fromStagePoint stagePoint: CGPoint,
        editingKey: RemoteKey?,
        isCanvasExpanded: Bool,
        reduceMotion: Bool
    ) -> CGPoint? {
        let isFocused = (editingKey != nil)
        let center = remoteCenter(for: editingKey, isCanvasExpanded: isCanvasExpanded)
        let scale: CGFloat = isFocused ? focusZoomScale : 1.0

        var unprojected = stagePoint
        if isFocused && !reduceMotion {
            let tilt = focusTilt(for: editingKey)
            let m = perspectiveTransform(yaw: tilt.yaw, pitch: tilt.pitch, roll: tilt.roll, anchorPoint: center)
            // Extract 3x3 homogeneous projection matrix (row-vector convention: [x, y, 1] * H = [x', y', w'])
            let a = Double(m.m11), b = Double(m.m12), c = Double(m.m14)
            let d = Double(m.m21), e = Double(m.m22), f = Double(m.m24)
            let g = Double(m.m41), h = Double(m.m42), k = Double(m.m44)

            let det = a * (e * k - f * h) - b * (d * k - f * g) + c * (d * h - e * g)
            guard abs(det) > 1e-12 else { return nil }
            let invDet = 1.0 / det

            // Adjugate / det = H^-1
            let i11 = (e * k - f * h) * invDet
            let i12 = (c * h - b * k) * invDet
            let i13 = (b * f - c * e) * invDet
            let i21 = (f * g - d * k) * invDet
            let i22 = (a * k - c * g) * invDet
            let i23 = (c * d - a * f) * invDet
            let i31 = (d * h - e * g) * invDet
            let i32 = (b * g - a * h) * invDet
            let i33 = (a * e - b * d) * invDet

            let px = Double(stagePoint.x)
            let py = Double(stagePoint.y)
            let w = px * i13 + py * i23 + i33
            guard abs(w) > 1e-9 else { return nil }
            unprojected = CGPoint(
                x: (px * i11 + py * i21 + i31) / w,
                y: (px * i12 + py * i22 + i32) / w
            )
        }

        return CGPoint(
            x: (unprojected.x - center.x) / scale + remoteWidth / 2,
            y: (unprojected.y - center.y) / scale + remoteHeight / 2
        )
    }

    /// 判断遥控器局部坐标是否落在圆角机身内（用于精准区分点击机身 vs 点击外部空白）
    static func isInsideRemoteBody(_ localPoint: CGPoint) -> Bool {
        let rect = CGRect(x: 0, y: 0, width: remoteWidth, height: remoteHeight)
        guard rect.contains(localPoint) else { return false }
        let r = remoteCornerRadius
        let innerRect = rect.insetBy(dx: r, dy: r)
        let clampedX = min(max(localPoint.x, innerRect.minX), innerRect.maxX)
        let clampedY = min(max(localPoint.y, innerRect.minY), innerRect.maxY)
        return hypot(localPoint.x - clampedX, localPoint.y - clampedY) <= r
    }

    /// 方向盘统一极坐标命中测试（在 110×110 局部坐标系中，圆心为 (55, 55)）
    static func wheelKey(at point: CGPoint) -> RemoteKey? {
        let half = dpadFrameSize / 2
        let dx = point.x - half
        let dy = point.y - half
        let radius = hypot(dx, dy)

        if radius <= okDiameter / 2 {
            return .ok
        }
        guard radius >= dpadInnerDiameter / 2, radius <= dpadOuterDiameter / 2 else {
            return nil
        }
        if abs(dx) > abs(dy) {
            return dx > 0 ? .right : .left
        }
        return dy > 0 ? .down : .up
    }

    /// 整机 13 键统一命中测试（在 140×368 局部坐标系中），确保与 3D 透视平面完全同步
    static func hitKey(at point: CGPoint) -> RemoteKey? {
        let wheelOriginX = dpadCenter.x - dpadFrameSize / 2
        let wheelOriginY = dpadCenter.y - dpadFrameSize / 2
        let wheelPoint = CGPoint(x: point.x - wheelOriginX, y: point.y - wheelOriginY)
        if let wheelHit = wheelKey(at: wheelPoint) {
            return wheelHit
        }

        let rockerHitRect = volumeRockerRect.insetBy(dx: -1.5, dy: -1.5)
        if rockerHitRect.contains(point) {
            return point.y < volumeRockerRect.midY ? .volumeUp : .volumeDown
        }

        let roundRadius = roundButtonDiameter / 2 + 2.0
        let roundKeys: [RemoteKey] = [.power, .voice, .back, .home, .menu, .tv]
        for key in roundKeys {
            let center = remoteButtonCenter(for: key)
            if hypot(point.x - center.x, point.y - center.y) <= roundRadius {
                return key
            }
        }

        return nil
    }

    static func symbolName(for key: RemoteKey) -> String {
        switch key {
        case .power: return "power"
        case .voice: return "mic.fill"
        case .up: return "chevron.up"
        case .down: return "chevron.down"
        case .left: return "chevron.left"
        case .right: return "chevron.right"
        case .ok: return "circle.inset.filled"
        case .back: return "arrow.uturn.backward"
        case .home: return "house"
        case .menu: return "line.3.horizontal"
        case .tv: return "tv"
        case .volumeUp: return "plus"
        case .volumeDown: return "minus"
        }
    }
}
