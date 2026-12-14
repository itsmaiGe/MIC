import Foundation
import CoreGraphics

enum RemoteLayout {
    // Portrait showcase in overview -> compact horizontal expansion in focus mode
    static let overviewWidth: CGFloat = 276
    static let focusWidth: CGFloat = 464
    static let panelHeight: CGFloat = 464

    static let remoteWidth: CGFloat = 140
    static let remoteHeight: CGFloat = 368
    static let remoteTopY: CGFloat = 38

    // Bottom floating dock dimensions (steady width prevents abrupt jump on hover)
    static let dockWidth: CGFloat = 154
    static let dockHeight: CGFloat = 32

    // True local close-up zoom (1.66x): full width stays 100% unclipped horizontally
    static let focusZoomScale: CGFloat = 1.66
    static let focusEditorWidth: CGFloat = 168
    static let focusEditorTrailingMargin: CGFloat = 18
    static let focusSpotlightY: CGFloat = 234

    // Concentric Liquid Glass radii
    static let cardCornerRadius: CGFloat = 18
    static let menuCornerRadius: CGFloat = 16

    static let remoteOverviewCenter = CGPoint(
        x: overviewWidth / 2,
        y: remoteTopY + remoteHeight / 2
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

    /// 针对每颗按键的局部特写 3D 视角（单位：度）
    static func focusTilt(for key: RemoteKey?) -> (pitch: Double, yaw: Double, roll: Double) {
        guard let key else { return (0, 0, 0) }
        switch key {
        case .power:      return (10, 18, -2.8)
        case .voice:      return (10, -18, 2.8)
        case .up:         return (14, 10, -1.6)
        case .down:       return (-13, -10, 1.6)
        case .left:       return (5, 18, -1.8)
        case .right:      return (5, -18, 1.8)
        case .ok:         return (8, 13, -1.6)
        case .back:       return (-6, 17, -2.0)
        case .home:       return (-8, 17, -2.0)
        case .menu:       return (-10, 17, -2.2)
        case .volumeUp:   return (-5, -18, 2.2)
        case .volumeDown: return (-8, -18, 2.2)
        case .tv:         return (-10, -17, 2.2)
        }
    }

    /// 局部放大特写中心坐标：左右双向限位确保整段宽度完整可见，上下温和限位让首尾端自然露圆角
    static func remoteCenter(for editingKey: RemoteKey?) -> CGPoint {
        guard let key = editingKey else {
            return remoteOverviewCenter
        }
        let btn = remoteButtonCenter(for: key)
        let dx = btn.x - remoteWidth / 2
        let dy = btn.y - remoteHeight / 2

        let halfW = (remoteWidth / 2) * focusZoomScale   // ~116.2
        let halfH = (remoteHeight / 2) * focusZoomScale  // ~305.4

        let minCenterX = 20 + halfW                      // ~136.2
        let maxCenterX = 262 - halfW                     // ~145.8
        let idealX = 141 - dx * 0.22
        let centerX = min(max(idealX, minCenterX), maxCenterX)

        let minCenterY = (panelHeight - 44) - halfH      // 下端键（菜单/TV）露出完整圆润底边（y=420）
        let maxCenterY = 56 + halfH                      // 上端键（电源/语音）露出完整圆润顶边（y=56）
        let idealY = focusSpotlightY - dy * focusZoomScale
        let centerY = min(max(idealY, minCenterY), maxCenterY)

        return CGPoint(x: centerX, y: centerY)
    }

    /// 仅在机身真正超出窗口上下缘的一侧施加柔滑景深渐隐，未超出的一侧保持 100% 实心清透
    static func focusOverflow(for editingKey: RemoteKey?) -> (top: Bool, bottom: Bool) {
        guard let key = editingKey else { return (false, false) }
        let center = remoteCenter(for: key)
        let halfH = (remoteHeight / 2) * focusZoomScale
        let topEdge = center.y - halfH
        let bottomEdge = center.y + halfH
        return (top: topEdge < 44, bottom: bottomEdge > panelHeight - 40)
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
