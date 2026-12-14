import Foundation
import CoreGraphics

enum RemoteLayout {
    // Borderless transparent floating canvas (zero visible frame, generous shadow & 3D tilt room)
    static let overviewWidth: CGFloat = 264
    static let focusWidth: CGFloat = 442
    static let panelHeight: CGFloat = 478

    static let remoteWidth: CGFloat = 140
    static let remoteHeight: CGFloat = 368
    static let remoteTopY: CGFloat = 36

    // Bottom floating dock dimensions (steady width prevents abrupt jump on hover)
    static let dockWidth: CGFloat = 154
    static let dockHeight: CGFloat = 32

    // Whole-remote gentle 3D tilt focus (1.10x = 154x405 -> 100% intact, ZERO cropping, ZERO fade mask)
    static let focusZoomScale: CGFloat = 1.10
    static let focusEditorWidth: CGFloat = 168
    static let focusEditorTrailingMargin: CGFloat = 30
    static let focusSpotlightY: CGFloat = 239

    // Concentric Liquid Glass radii
    static let cardCornerRadius: CGFloat = 18
    static let menuCornerRadius: CGFloat = 16

    static let remoteOverviewCenter = CGPoint(
        x: overviewWidth / 2,
        y: remoteTopY + remoteHeight / 2
    )

    static let remoteFocusCenter = CGPoint(
        x: overviewWidth / 2,
        y: focusSpotlightY
    )

    static var focusEditorCenterX: CGFloat {
        focusWidth - focusEditorTrailingMargin - focusEditorWidth / 2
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

    /// 整机悬浮 3D 侧倾视角（单位：度）：随点击按键自然朝向该键微倾
    static func focusTilt(for key: RemoteKey?) -> (pitch: Double, yaw: Double, roll: Double) {
        guard let key else { return (0, 0, 0) }
        switch key {
        case .power:      return (9, 17, -2.4)
        case .voice:      return (9, -17, 2.4)
        case .up:         return (12, 8, -1.2)
        case .down:       return (-11, -8, 1.2)
        case .left:       return (4, 18, -1.6)
        case .right:      return (4, -18, 1.6)
        case .ok:         return (7, 12, -1.2)
        case .back:       return (-5, 17, -1.8)
        case .home:       return (-7, 17, -1.8)
        case .menu:       return (-9, 17, -2.0)
        case .volumeUp:   return (-5, -18, 2.0)
        case .volumeDown: return (-7, -18, 2.0)
        case .tv:         return (-9, -17, 2.0)
        }
    }

    static func remoteCenter(for editingKey: RemoteKey?) -> CGPoint {
        editingKey == nil ? remoteOverviewCenter : remoteFocusCenter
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
