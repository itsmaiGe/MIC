import AppKit
import CoreGraphics

enum StatusBarIcon {
    /// 与 App 图标同源的极简实心方机身菜单栏矢量模板图标（实心圆角方框 + 中心 OK 细环缝 + 四向方向点）
    static let image: NSImage = makeImage()

    private static func makeImage(pointSize: CGFloat = 18) -> NSImage {
        let img = NSImage(size: NSSize(width: pointSize, height: pointSize), flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let s = min(rect.width, rect.height) / 18.0
            ctx.setShouldAntialias(true)
            ctx.setAllowsAntialiasing(true)
            ctx.setFillColor(NSColor.black.cgColor)

            let path = CGMutablePath()

            // 1. 实心圆角正方形机身
            let bodyRect = CGRect(x: 1.5 * s, y: 1.5 * s, width: 15.0 * s, height: 15.0 * s)
            let cornerRadius: CGFloat = 3.8 * s
            path.addRoundedRect(in: bodyRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius)

            // 2. 中心 OK 细环镂空（外圆镂空 + 内圆回填实心 OK 键，使用 even-odd 规则避免依赖 clear 混合模式）
            let center = CGPoint(x: 9.0 * s, y: 9.0 * s)
            let ringMidR: CGFloat = 2.55 * s
            let halfGap: CGFloat = 0.675 * s
            let outerGapR = ringMidR + halfGap
            let innerOkR = ringMidR - halfGap
            path.addEllipse(in: CGRect(x: center.x - outerGapR, y: center.y - outerGapR, width: outerGapR * 2, height: outerGapR * 2))
            path.addEllipse(in: CGRect(x: center.x - innerOkR, y: center.y - innerOkR, width: innerOkR * 2, height: innerOkR * 2))

            // 3. 上 / 下 / 左 / 右四向微点镂空
            let dotR: CGFloat = 0.95 * s
            let dotOffset: CGFloat = 4.95 * s
            let dotCenters = [
                CGPoint(x: center.x, y: center.y - dotOffset),
                CGPoint(x: center.x, y: center.y + dotOffset),
                CGPoint(x: center.x - dotOffset, y: center.y),
                CGPoint(x: center.x + dotOffset, y: center.y),
            ]
            for pt in dotCenters {
                path.addEllipse(in: CGRect(x: pt.x - dotR, y: pt.y - dotR, width: dotR * 2, height: dotR * 2))
            }

            ctx.addPath(path)
            ctx.fillPath(using: .evenOdd)
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "MIC"
        return img
    }
}
