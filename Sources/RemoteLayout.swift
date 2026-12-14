import Foundation
import CoreGraphics

enum RemoteLayout {
    // Portrait showcase in overview -> smooth rightward expansion in focus mode
    static let overviewWidth: CGFloat = 276
    static let focusWidth: CGFloat = 548
    static let panelHeight: CGFloat = 464

    static let remoteWidth: CGFloat = 140
    static let remoteHeight: CGFloat = 368
    static let remoteTopY: CGFloat = 38
    static let bottomDockCenterY: CGFloat = 435

    // Action Button close-up focus mode geometry (full remote width stays 100% unclipped)
    static let focusZoomScale: CGFloat = 1.66
    static let focusEditorWidth: CGFloat = 250
    static let focusEditorTrailingMargin: CGFloat = 16
    static let focusSpotlightY: CGFloat = 234

    // Concentric Liquid Glass radii
    static let windowCornerRadius: CGFloat = 22
    static let editorCornerRadius: CGFloat = 20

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

    /// 针对每颗按键的微倾斜 3D 视角（单位：度）
    static func focusTilt(for key: RemoteKey?) -> (pitch: Double, yaw: Double, roll: Double) {
        guard let key else { return (0, 0, 0) }
        switch key {
        case .power:      return (10, 18, -3.0)
        case .voice:      return (10, -18, 3.0)
        case .up:         return (15, 10, -1.8)
        case .down:       return (-14, -10, 1.8)
        case .left:       return (5, 19, -2.0)
        case .right:      return (5, -19, 2.0)
        case .ok:         return (9, 14, -1.8)
        case .back:       return (-6, 18, -2.2)
        case .home:       return (-8, 18, -2.2)
        case .menu:       return (-10, 18, -2.5)
        case .volumeUp:   return (-5, -20, 2.5)
        case .volumeDown: return (-8, -20, 2.5)
        case .tv:         return (-10, -18, 2.5)
        }
    }

    /// 遥控器在特写态的中心坐标：与总览中心（x=138）几乎原地放大微倾，左右双向安全限位，绝不被截断
    static func remoteCenter(for editingKey: RemoteKey?) -> CGPoint {
        guard let key = editingKey else {
            return remoteOverviewCenter
        }
        let btn = remoteButtonCenter(for: key)
        let dx = btn.x - remoteWidth / 2
        let dy = btn.y - remoteHeight / 2

        let halfW = (remoteWidth / 2) * focusZoomScale   // ~116.2
        let halfH = (remoteHeight / 2) * focusZoomScale  // ~305.4

        // 左侧视觉舞台宽 276pt（编辑卡从 x=282 开始）；左右各留安全边距
        let minCenterX = 20 + halfW                      // ~136.2（左缘永不 < 20pt）
        let maxCenterX = 266 - halfW                     // ~149.8（右缘含厚度挤出不碰编辑卡）
        let idealX = 143 - dx * 0.24
        let centerX = min(max(idealX, minCenterX), maxCenterX)

        // 垂直方向平滑聚焦对应区域，上端避开系统红绿灯（y=33），下端露出圆润底边
        let minCenterY = (panelHeight - 44) - halfH      // 下端键（菜单/TV）底边停在 y=420
        let maxCenterY = 56 + halfH                      // 上端键（电源/语音）顶边停在 y=56
        let idealY = focusSpotlightY - dy * focusZoomScale
        let centerY = min(max(idealY, minCenterY), maxCenterY)

        return CGPoint(x: centerX, y: centerY)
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
        // 1. 方向盘与中心 OK 键
        let wheelOriginX = dpadCenter.x - dpadFrameSize / 2
        let wheelOriginY = dpadCenter.y - dpadFrameSize / 2
        let wheelPoint = CGPoint(x: point.x - wheelOriginX, y: point.y - wheelOriginY)
        if let wheelHit = wheelKey(at: wheelPoint) {
            return wheelHit
        }

        // 2. 音量加减长条胶囊
        let rockerHitRect = volumeRockerRect.insetBy(dx: -1.5, dy: -1.5)
        if rockerHitRect.contains(point) {
            return point.y < volumeRockerRect.midY ? .volumeUp : .volumeDown
        }

        // 3. 六颗圆形独立键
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
