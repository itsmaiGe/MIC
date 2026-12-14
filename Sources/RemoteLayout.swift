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
    // Panel & stage metrics (20 + 248 + 32 + 140 + 32 + 248 + 20 = 740)
    static let panelWidth: CGFloat = 740
    static let horizontalMargin: CGFloat = 20
    static let columnWidth: CGFloat = 248
    static let columnGap: CGFloat = 32
    static let remoteWidth: CGFloat = 140
    static let remoteHeight: CGFloat = 368
    static let remoteTopY: CGFloat = 10
    static let stageHeight: CGFloat = 388
    static let rowHeight: CGFloat = 42

    // Concentric corner radii (outer panel ~20 -> card 14 -> inner row/button 8)
    static let cardCornerRadius: CGFloat = 14
    static let innerCornerRadius: CGFloat = 8

    static let leftColumnX: CGFloat = horizontalMargin
    static let remoteX: CGFloat = horizontalMargin + columnWidth + columnGap
    static let rightColumnX: CGFloat = remoteX + remoteWidth + columnGap

    // Remote local coordinates (origin = top-left of 140x368 body)
    static let dpadCenter = CGPoint(x: 70, y: 134)
    static let dpadOuterDiameter: CGFloat = 106
    static let dpadInnerDiameter: CGFloat = 48
    static let okDiameter: CGFloat = 44
    static let roundButtonDiameter: CGFloat = 30
    static let volumeRockerRect = CGRect(x: 85, y: 217, width: 30, height: 72)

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

    static func remoteAnchorPoint(for key: RemoteKey) -> CGPoint {
        let local = remoteButtonCenter(for: key)
        var x = remoteX + local.x
        var y = remoteTopY + local.y

        switch key {
        case .power, .back, .home, .menu:
            x -= 16
        case .voice, .volumeUp, .volumeDown, .tv:
            x += 16
        case .left:
            x -= 15
        case .right:
            x += 15
        case .up:
            x -= 10
            y -= 4
        case .down:
            x += 10
            y += 4
        case .ok:
            x += 15
            y -= 15
        }
        return CGPoint(x: x, y: y)
    }

    static func rowAnchorPoint(for key: RemoteKey) -> CGPoint {
        let s = side(for: key)
        for group in Self.groups(for: s) {
            if let idx = group.keys.firstIndex(of: key) {
                let centerY = remoteTopY + group.topY + (CGFloat(idx) + 0.5) * rowHeight
                let edgeX: CGFloat = (s == .left)
                    ? (leftColumnX + columnWidth)
                    : rightColumnX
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
