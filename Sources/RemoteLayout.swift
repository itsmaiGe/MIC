import Foundation
import CoreGraphics

enum RemoteLayout {
    // Portrait showcase in overview -> smooth rightward expansion in focus mode
    static let overviewWidth: CGFloat = 276
    static let focusWidth: CGFloat = 548
    static let panelHeight: CGFloat = 464

    // Balanced sculptural silhouette: flat top & bottom with crisp metallic corners, zero wasted palm-rest gap
    static let remoteWidth: CGFloat = 134
    static let remoteHeight: CGFloat = 352
    static let remoteCornerRadius: CGFloat = 15
    static let remoteTopY: CGFloat = 44
    static let bottomDockCenterY: CGFloat = 434

    // Action Button close-up focus mode geometry (full remote width + thick side edge stay 100% unclipped)
    static let focusZoomScale: CGFloat = 1.68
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

    // Remote local coordinates (origin = top-left of 134×352 balanced RC003 body)
    static let topButtonDiameter: CGFloat = 26
    static let dpadCenter = CGPoint(x: 67, y: 126)
    static let dpadFrameSize: CGFloat = 108
    static let dpadOuterDiameter: CGFloat = 104
    static let dpadInnerDiameter: CGFloat = 48
    static let okDiameter: CGFloat = 44
    static let lowerButtonDiameter: CGFloat = 32
    static let volumeRockerRect = CGRect(x: 79, y: 206, width: 32, height: 75)

    static let wheelKeys: Set<RemoteKey> = [.up, .down, .left, .right, .ok]

    static func remoteButtonCenter(for key: RemoteKey) -> CGPoint {
        switch key {
        case .power:      return CGPoint(x: 37, y: 34)
        case .voice:      return CGPoint(x: 97, y: 34)
        case .up:         return CGPoint(x: 67, y: 88)
        case .down:       return CGPoint(x: 67, y: 164)
        case .left:       return CGPoint(x: 29, y: 126)
        case .right:      return CGPoint(x: 105, y: 126)
        case .ok:         return CGPoint(x: 67, y: 126)
        case .back:       return CGPoint(x: 39, y: 222)
        case .home:       return CGPoint(x: 39, y: 265)
        case .menu:       return CGPoint(x: 39, y: 308)
        case .volumeUp:   return CGPoint(x: 95, y: 224)
        case .volumeDown: return CGPoint(x: 95, y: 263)
        case .tv:         return CGPoint(x: 95, y: 308)
        }
    }

    /// 针对每颗按键的微倾斜 3D 视角（单位：度）
    static func focusTilt(for key: RemoteKey?) -> (pitch: Double, yaw: Double, roll: Double) {
        guard let key else { return (0, 0, 0) }
        switch key {
        case .power:      return (10, 18, -2.8)
        case .voice:      return (10, -18, 2.8)
        case .up:         return (14, 10, -1.8)
        case .down:       return (-13, -10, 1.8)
        case .left:       return (5, 19, -2.0)
        case .right:      return (5, -19, 2.0)
        case .ok:         return (9, 14, -1.8)
        case .back:       return (-6, 18, -2.2)
        case .home:       return (-8, 18, -2.2)
        case .menu:       return (-10, 18, -2.4)
        case .volumeUp:   return (-5, -19, 2.4)
        case .volumeDown: return (-8, -19, 2.4)
        case .tv:         return (-10, -18, 2.4)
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

        let halfW = (remoteWidth / 2) * focusZoomScale   // ~112.6
        let halfH = (remoteHeight / 2) * focusZoomScale  // ~295.7

        // 左侧视觉舞台宽 276pt（编辑卡从 x=282 开始）；左右各留安全边距
        let minCenterX = 20 + halfW                      // ~132.6
        let maxCenterX = 264 - halfW                     // ~151.4
        let idealX = 142 - dx * 0.24
        let centerX = min(max(idealX, minCenterX), maxCenterX)

        // 垂直方向平滑聚焦对应按键，顶部避开原生红绿灯，底部自然露平直收边
        let minCenterY = (panelHeight - 44) - halfH      // 下端键底边停在 y=420
        let maxCenterY = 54 + halfH                      // 上端键顶边停在 y=54
        let idealY = focusSpotlightY - dy * focusZoomScale
        let centerY = min(max(idealY, minCenterY), maxCenterY)

        return CGPoint(x: centerX, y: centerY)
    }

    /// 方向盘统一极坐标命中测试（在 108×108 局部坐标系中，圆心为 (54, 54)）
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
