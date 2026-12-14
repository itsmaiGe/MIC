import Foundation
import CoreGraphics

enum MappingSide {
    case left
    case right
}

struct MappingGroup: Identifiable {
    let id: String
    let side: MappingSide
    let topY: CGFloat
    let keys: [RemoteKey]
}

enum RemoteLayout {
    // Fixed window & stage metrics — never resizes, zero jitter
    // Horizontal: 20 + 198 + 32 + 140 + 32 + 198 + 20 = 640
    static let panelWidth: CGFloat = 640
    static let panelHeight: CGFloat = 468
    static let horizontalMargin: CGFloat = 20
    static let headerHeight: CGFloat = 30
    static let columnWidth: CGFloat = 198
    static let columnGap: CGFloat = 32
    static let remoteWidth: CGFloat = 140
    static let remoteHeight: CGFloat = 368
    static let remoteTopY: CGFloat = 6
    static let stageHeight: CGFloat = 412
    static let rowHeight: CGFloat = 42

    // Action Button close-up focus mode geometry
    static let focusZoomScale: CGFloat = 2.02
    static let focusSpotlightCenter = CGPoint(x: 150, y: 196)
    static let focusEditorWidth: CGFloat = 276
    static let focusRemoteMaxRightX: CGFloat = 314

    /// 针对每颗按键的 iOS Action Button 风格微倾斜 3D 视角（单位：度）
    static func focusTilt(for key: RemoteKey?) -> (pitch: Double, yaw: Double, roll: Double) {
        guard let key else { return (0, 0, 0) }
        switch key {
        case .power:      return (10, 20, -3.5)
        case .voice:      return (10, -20, 3.5)
        case .up:         return (16, 11, -2.0)
        case .down:       return (-14, -11, 2.0)
        case .left:       return (5, 21, -2.0)
        case .right:      return (5, -21, 2.0)
        case .ok:         return (10, 15, -2.0)
        case .back:       return (-6, 20, -2.5)
        case .home:       return (-8, 20, -2.5)
        case .menu:       return (-11, 20, -3.0)
        case .volumeUp:   return (-5, -23, 3.0)
        case .volumeDown: return (-8, -23, 3.0)
        case .tv:         return (-11, -20, 3.0)
        }
    }

    // Concentric Liquid Glass radii
    static let windowCornerRadius: CGFloat = 22
    static let cardCornerRadius: CGFloat = 16
    static let editorCornerRadius: CGFloat = 20
    static let rowHighlightRadius: CGFloat = 11

    static let leftColumnX: CGFloat = horizontalMargin
    static let remoteX: CGFloat = horizontalMargin + columnWidth + columnGap
    static let rightColumnX: CGFloat = remoteX + remoteWidth + columnGap

    static let remoteOverviewCenter = CGPoint(
        x: remoteX + remoteWidth / 2,
        y: remoteTopY + remoteHeight / 2
    )

    // Remote local coordinates (origin = top-left of 140x368 body)
    static let dpadCenter = CGPoint(x: 70, y: 134)
    static let dpadFrameSize: CGFloat = 110
    static let dpadOuterDiameter: CGFloat = 106
    static let dpadInnerDiameter: CGFloat = 48
    static let okDiameter: CGFloat = 44
    static let roundButtonDiameter: CGFloat = 30
    static let volumeRockerRect = CGRect(x: 85, y: 217, width: 30, height: 72)

    static let wheelKeys: Set<RemoteKey> = [.up, .down, .left, .right, .ok]

    static let leftGroups: [MappingGroup] = [
        MappingGroup(id: "left-top", side: .left, topY: 17, keys: [.power]),
        MappingGroup(id: "left-dpad", side: .left, topY: 92, keys: [.up, .left]),
        MappingGroup(id: "left-lower", side: .left, topY: 211, keys: [.back, .home, .menu]),
    ]

    static let rightGroups: [MappingGroup] = [
        MappingGroup(id: "right-top", side: .right, topY: 17, keys: [.voice]),
        MappingGroup(id: "right-dpad", side: .right, topY: 71, keys: [.ok, .right, .down]),
        MappingGroup(id: "right-lower", side: .right, topY: 211, keys: [.volumeUp, .volumeDown, .tv]),
    ]

    static func groups(for side: MappingSide) -> [MappingGroup] {
        side == .left ? leftGroups : rightGroups
    }

    static func side(for key: RemoteKey) -> MappingSide {
        switch key {
        case .power, .up, .left, .back, .home, .menu:
            return .left
        case .voice, .ok, .right, .down, .volumeUp, .volumeDown, .tv:
            return .right
        }
    }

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

    /// 计算遥控器中心在 Action Button 特写态的舞台目标坐标，使被选中按键精准落入左侧特写焦点，且永不与右侧编辑卡重叠
    static func remoteCenter(for editingKey: RemoteKey?) -> CGPoint {
        guard let key = editingKey else {
            return remoteOverviewCenter
        }
        let btn = remoteButtonCenter(for: key)
        let dx = btn.x - remoteWidth / 2
        let dy = btn.y - remoteHeight / 2
        let halfZoomedW = (remoteWidth / 2) * focusZoomScale
        let rawX = focusSpotlightCenter.x - dx * focusZoomScale
        let clampedX = min(rawX, focusRemoteMaxRightX - halfZoomedW)
        return CGPoint(
            x: clampedX,
            y: focusSpotlightCenter.y - dy * focusZoomScale
        )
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

    /// 连接线起点位于遥控器机身外缘外侧 3 pt，绝不被机身遮挡
    static func remoteConnectorStart(for key: RemoteKey) -> CGPoint {
        let s = side(for: key)
        let local = remoteButtonCenter(for: key)
        let edgeX: CGFloat = (s == .left)
            ? (remoteX - 3)
            : (remoteX + remoteWidth + 3)

        let y: CGFloat
        switch key {
        case .up:
            y = remoteTopY + local.y + 8
        case .down:
            y = remoteTopY + local.y - 6
        case .ok:
            y = remoteTopY + dpadCenter.y - 24
        default:
            y = remoteTopY + local.y
        }
        return CGPoint(x: edgeX, y: y)
    }

    /// 连接线终点位于对应卡片外缘外侧 3 pt
    static func rowConnectorEnd(for key: RemoteKey) -> CGPoint {
        let s = side(for: key)
        for group in Self.groups(for: s) {
            if let idx = group.keys.firstIndex(of: key) {
                let centerY = remoteTopY + group.topY + (CGFloat(idx) + 0.5) * rowHeight
                let edgeX: CGFloat = (s == .left)
                    ? (leftColumnX + columnWidth + 3)
                    : (rightColumnX - 3)
                return CGPoint(x: edgeX, y: centerY)
            }
        }
        return CGPoint(x: remoteX, y: remoteTopY)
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
