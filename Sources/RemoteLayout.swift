import Foundation
import CoreGraphics

enum RemoteLayout {
    // Portrait showcase in overview -> smooth rightward expansion in focus mode
    static let overviewWidth: CGFloat = 276
    static let focusWidth: CGFloat = 548
    static let panelHeight: CGFloat = 464

    // Authentic Xiaomi RC003 proportions (138 × 35 mm ≈ 3.94:1, flat top & bottom with crisp small corners)
    static let remoteWidth: CGFloat = 98
    static let remoteHeight: CGFloat = 384
    static let remoteCornerRadius: CGFloat = 8.5
    static let remoteTopY: CGFloat = 28
    static let bottomDockCenterY: CGFloat = 436

    // Action Button close-up focus mode geometry (full remote width stays 100% unclipped)
    static let focusZoomScale: CGFloat = 2.08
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

    // Remote local coordinates (origin = top-left of 98×384 authentic RC003 body)
    static let topButtonDiameter: CGFloat = 22
    static let dpadCenter = CGPoint(x: 49, y: 79)
    static let dpadFrameSize: CGFloat = 86
    static let dpadOuterDiameter: CGFloat = 83
    static let dpadInnerDiameter: CGFloat = 42
    static let okDiameter: CGFloat = 38
    static let lowerButtonDiameter: CGFloat = 32
    static let volumeRockerRect = CGRect(x: 53, y: 132, width: 32, height: 69)

    static let wheelKeys: Set<RemoteKey> = [.up, .down, .left, .right, .ok]

    static func remoteButtonCenter(for key: RemoteKey) -> CGPoint {
        switch key {
        case .power:      return CGPoint(x: 24, y: 23)
        case .voice:      return CGPoint(x: 74, y: 23)
        case .up:         return CGPoint(x: 49, y: 48)
        case .down:       return CGPoint(x: 49, y: 110)
        case .left:       return CGPoint(x: 18, y: 79)
        case .right:      return CGPoint(x: 80, y: 79)
        case .ok:         return CGPoint(x: 49, y: 79)
        case .back:       return CGPoint(x: 29, y: 148)
        case .home:       return CGPoint(x: 29, y: 185)
        case .menu:       return CGPoint(x: 29, y: 222)
        case .volumeUp:   return CGPoint(x: 69, y: 149)
        case .volumeDown: return CGPoint(x: 69, y: 184)
        case .tv:         return CGPoint(x: 69, y: 222)
        }
    }

    /// 针对每颗按键的微倾斜 3D 视角（单位：度）
    static func focusTilt(for key: RemoteKey?) -> (pitch: Double, yaw: Double, roll: Double) {
        guard let key else { return (0, 0, 0) }
        switch key {
        case .power:      return (9, 17, -2.6)
        case .voice:      return (9, -17, 2.6)
        case .up:         return (13, 9, -1.6)
        case .down:       return (-12, -9, 1.6)
        case .left:       return (4, 18, -1.8)
        case .right:      return (4, -18, 1.8)
        case .ok:         return (8, 13, -1.6)
        case .back:       return (-5, 17, -2.0)
        case .home:       return (-7, 17, -2.0)
        case .menu:       return (-9, 17, -2.2)
        case .volumeUp:   return (-5, -18, 2.2)
        case .volumeDown: return (-7, -18, 2.2)
        case .tv:         return (-9, -17, 2.2)
        }
    }

    /// 遥控器在特写态的中心坐标：原地放大微倾，左右双向安全限位，绝不被截断
    static func remoteCenter(for editingKey: RemoteKey?) -> CGPoint {
        guard let key = editingKey else {
            return remoteOverviewCenter
        }
        let btn = remoteButtonCenter(for: key)
        let dx = btn.x - remoteWidth / 2
        let dy = btn.y - remoteHeight / 2

        let halfW = (remoteWidth / 2) * focusZoomScale   // ~101.9
        let halfH = (remoteHeight / 2) * focusZoomScale  // ~399.4

        // 左侧视觉舞台宽 276pt（编辑卡从 x=282 开始）；左右各留宽裕安全边距
        let minCenterX = 24 + halfW                      // ~125.9
        let maxCenterX = 262 - halfW                     // ~160.1
        let idealX = 143 - dx * 0.28
        let centerX = min(max(idealX, minCenterX), maxCenterX)

        // 垂直方向平滑聚焦对应按键，顶部避开原生红绿灯
        let minCenterY = (panelHeight - 36) - halfH
        let maxCenterY = 54 + halfH
        let idealY = focusSpotlightY - dy * focusZoomScale
        let centerY = min(max(idealY, minCenterY), maxCenterY)

        return CGPoint(x: centerX, y: centerY)
    }

    /// 方向盘统一极坐标命中测试（在 86×86 局部坐标系中，圆心为 (43, 43)）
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

    static func symbolName(for key: RemoteKey) -> String {
        switch key {
        case .power: return "power"
        case .voice: return "mic.fill"
        case .up: return "chevron.up"
        case .down: return "chevron.down"
        case .left: return "chevron.left"
        case .right: return "chevron.right"
        case .ok: return "circle.inset.filled"
        case .back: return "chevron.left"
        case .home: return "house"
        case .menu: return "line.3.horizontal"
        case .tv: return "tv"
        case .volumeUp: return "plus"
        case .volumeDown: return "minus"
        }
    }
}
