import AppKit
import CoreGraphics

enum StatusBarIcon {
    /// 与 App 图标同源的正方形迷你遥控器矢量模板图标（左上电源 + 右上麦克风 + 四向方向环 + 中间 OK 键）
    static let image: NSImage = makeImage()

    private static func makeImage(pointSize: CGFloat = 18) -> NSImage {
        let img = NSImage(size: NSSize(width: pointSize, height: pointSize), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let s = min(rect.width, rect.height) / 18.0
            ctx.setShouldAntialias(true)
            ctx.setAllowsAntialiasing(true)
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setFillColor(NSColor.black.cgColor)

            // 1. 圆角正方形遥控器机身外框
            let bodyRect = CGRect(x: 1.25 * s, y: 1.25 * s, width: 15.5 * s, height: 15.5 * s)
            let cornerRadius: CGFloat = 3.7 * s
            let bodyPath = CGPath(roundedRect: bodyRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
            ctx.setLineWidth(1.35 * s)
            ctx.addPath(bodyPath)
            ctx.strokePath()

            // 2. 左上角电源键（空心小圆环，与右上角麦克风形成区分）
            ctx.setLineWidth(0.88 * s)
            ctx.addArc(
                center: CGPoint(x: 4.45 * s, y: 4.35 * s),
                radius: 1.1 * s,
                startAngle: 0,
                endAngle: .pi * 2,
                clockwise: false
            )
            ctx.strokePath()

            // 3. 右上角麦克风键（竖向圆角胶囊）
            let micRect = CGRect(x: 12.75 * s, y: 3.2 * s, width: 1.65 * s, height: 2.3 * s)
            let micPath = CGPath(roundedRect: micRect, cornerWidth: 0.825 * s, cornerHeight: 0.825 * s, transform: nil)
            ctx.addPath(micPath)
            ctx.fillPath()

            // 4. 下中四向方向盘圆弧（上 / 右 / 下 / 左四段弧）
            let dpadCenter = CGPoint(x: 9.0 * s, y: 10.4 * s)
            let ringRadius: CGFloat = 3.95 * s
            ctx.setLineWidth(1.45 * s)
            ctx.setLineCap(.round)
            let diagonalGap: CGFloat = 0.27
            let directions: [CGFloat] = [-.pi / 2, 0, .pi / 2, .pi]
            for angle in directions {
                ctx.addArc(
                    center: dpadCenter,
                    radius: ringRadius,
                    startAngle: angle - (.pi / 4 - diagonalGap),
                    endAngle: angle + (.pi / 4 - diagonalGap),
                    clockwise: false
                )
                ctx.strokePath()
            }

            // 5. 中间 OK 确认键
            let okRadius: CGFloat = 1.65 * s
            ctx.fillEllipse(
                in: CGRect(
                    x: dpadCenter.x - okRadius,
                    y: dpadCenter.y - okRadius,
                    width: okRadius * 2,
                    height: okRadius * 2
                )
            )

            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "MIC"
        return img
    }
}
