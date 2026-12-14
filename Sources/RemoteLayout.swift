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
    // Stage & window metrics (24 + 208 + 40 + 136 + 40 + 208 + 24 = 680)
    static let windowWidth: CGFloat = 680
    static let stageHeight: CGFloat = 438
    static let horizontalMargin: CGFloat = 24
    static let columnWidth: CGFloat = 208
    static let columnGap: CGFloat = 40
    static let remoteWidth: CGFloat = 136
    static let remoteVisibleHeight: CGFloat = 420
    static let remoteBodyHeight: CGFloat = 560
    static let remoteFadeHeight: CGFloat = 56
    static let remoteTopY: CGFloat = 8
    static let rowHeight: CGFloat = 44

    static let leftColumnX: CGFloat = horizontalMargin
    static let remoteX: CGFloat = horizontalMargin + columnWidth + columnGap
    static let rightColumnX: CGFloat = remoteX + remoteWidth + columnGap

    // Remote local coordinates (origin = top-left of remote body)
    static let dpadCenter = CGPoint(x: 68, y: 140)
    static let dpadOuterDiameter: CGFloat = 108
    static let dpadInnerDiameter: CGFloat = 50
    static let okDiameter: CGFloat = 46
    static let roundButtonDiameter: CGFloat = 30
    static let volumeRockerRect = CGRect(x: 83, y: 225, width: 30, height: 74)

    static let leftGroups: [MappingGroup] = [
        MappingGroup(id: "left-top", side: .left, topY: 18, keys: [.power]),
        MappingGroup(id: "left-dpad", side: .left, topY: 96, keys: [.up, .left]),
        MappingGroup(id: "left-lower", side: .left, topY: 218, keys: [.back, .home, .menu]),
    ]

    static let rightGroups: [MappingGroup] = [
        MappingGroup(id: "right-top", side: .right, topY: 18, keys: [.voice]),
        MappingGroup(id: "right-dpad", side: .right, topY: 74, keys: [.ok, .right, .down]),
        MappingGroup(id: "right-lower", side: .right, topY: 218, keys: [.volumeUp, .volumeDown, .tv]),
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

    /// Button center in remote-local coordinates
    static func remoteButtonCenter(for key: RemoteKey) -> CGPoint {
        switch key {
        case .power: return CGPoint(x: 38, y: 40)
        case .voice: return CGPoint(x: 98, y: 40)
        case .up: return CGPoint(x: 68, y: 100)
        case .down: return CGPoint(x: 68, y: 180)
        case .left: return CGPoint(x: 28, y: 140)
        case .right: return CGPoint(x: 108, y: 140)
        case .ok: return CGPoint(x: 68, y: 140)
        case .back: return CGPoint(x: 38, y: 240)
        case .home: return CGPoint(x: 38, y: 284)
        case .menu: return CGPoint(x: 38, y: 328)
        case .volumeUp: return CGPoint(x: 98, y: 243)
        case .volumeDown: return CGPoint(x: 98, y: 281)
        case .tv: return CGPoint(x: 98, y: 328)
        }
    }

    /// Connector start point in stage coordinates (at the outer edge of the button facing its column)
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
            // Exits cleanly through the upper-right quadrant toward OK row above Right
            x += 16
            y -= 16
        }
        return CGPoint(x: x, y: y)
    }

    /// Connector end point in stage coordinates (inner edge of the key's row)
    static func rowAnchorPoint(for key: RemoteKey) -> CGPoint {
        let s = side(for: key)
        let groups = Self.groups(for: s)
        for group in groups {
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

    /// SF Symbol representing this physical key in rows & editor header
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
