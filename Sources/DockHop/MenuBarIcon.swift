import AppKit
import CoreGraphics

/// Draws a crisp, resolution-independent monochrome macOS menu bar template icon
/// echoing DockHop's app icon using native template alpha hierarchy:
/// a mini Dock bar along the bottom (with highlighted active icon), a faded source window,
/// a crisp foreground window, and a curved hop arrow arcing between them.
enum MenuBarIcon {
    static let size = NSSize(width: 18, height: 18)

    static func makeTemplateImage() -> NSImage {
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else {
                return false
            }
            draw(in: ctx, bounds: rect)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "DockHop"
        return image
    }

    static func draw(in ctx: CGContext, bounds: CGRect) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        let scaleX = bounds.width / 18.0
        let scaleY = bounds.height / 18.0
        ctx.translateBy(x: bounds.minX, y: bounds.minY)
        ctx.scaleBy(x: scaleX, y: scaleY)

        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let primary = NSColor.black.cgColor
        let secondary = NSColor.black.withAlphaComponent(0.42).cgColor
        let subtleFill = NSColor.black.withAlphaComponent(0.14).cgColor

        // 1. Sleek Dock bar along the bottom
        let dockRect = CGRect(x: 1.5, y: 1.3, width: 15.0, height: 3.3)
        let dockPath = CGPath(roundedRect: dockRect, cornerWidth: 1.65, cornerHeight: 1.65, transform: nil)
        ctx.addPath(dockPath)
        ctx.setStrokeColor(primary)
        ctx.setLineWidth(1.1)
        ctx.strokePath()

        // Passive Dock icon dots (secondary alpha)
        ctx.setFillColor(secondary)
        for x in [4.1, 6.7, 13.0] {
            let dot = CGRect(x: x, y: 2.35, width: 1.2, height: 1.2)
            ctx.fillEllipse(in: dot)
        }

        // Highlighted active Dock tile (full alpha, aligned under the hero window)
        let activeTile = CGRect(x: 9.4, y: 2.1, width: 2.3, height: 1.7)
        let activeTilePath = CGPath(roundedRect: activeTile, cornerWidth: 0.55, cornerHeight: 0.55, transform: nil)
        ctx.addPath(activeTilePath)
        ctx.setFillColor(primary)
        ctx.fillPath()

        // 2. Faded "source" window on the upper-left (clean solid outline at secondary alpha)
        let ghostRect = CGRect(x: 1.6, y: 7.4, width: 5.2, height: 4.3)
        let ghostPath = CGPath(roundedRect: ghostRect, cornerWidth: 1.0, cornerHeight: 1.0, transform: nil)
        ctx.addPath(ghostPath)
        ctx.setFillColor(subtleFill)
        ctx.fillPath()
        ctx.addPath(ghostPath)
        ctx.setStrokeColor(secondary)
        ctx.setLineWidth(1.05)
        ctx.strokePath()

        // 3. Crisp hero macOS window on the right, sitting cleanly above the Dock
        let winRect = CGRect(x: 7.8, y: 6.3, width: 8.7, height: 6.5)
        let winPath = CGPath(roundedRect: winRect, cornerWidth: 1.4, cornerHeight: 1.4, transform: nil)

        // Clear any overlap from the faded ghost window behind the hero window
        ctx.saveGState()
        ctx.addPath(winPath)
        ctx.setBlendMode(.clear)
        ctx.fillPath()
        ctx.restoreGState()

        // Filled titlebar band inside the hero window
        ctx.saveGState()
        ctx.addPath(winPath)
        ctx.clip()
        ctx.setFillColor(primary)
        ctx.fill(CGRect(x: winRect.minX, y: winRect.maxY - 2.0, width: winRect.width, height: 2.0))
        ctx.restoreGState()

        // Hero window border
        ctx.addPath(winPath)
        ctx.setStrokeColor(primary)
        ctx.setLineWidth(1.25)
        ctx.strokePath()

        // 4. Curved "Hop" arc arrow sweeping cleanly from the faded window into the hero window
        let arcStart = CGPoint(x: 3.9, y: 12.8)
        let arcControl = CGPoint(x: 7.4, y: 17.7)
        let arcEnd = CGPoint(x: 12.0, y: 14.9)

        let arcPath = CGMutablePath()
        arcPath.move(to: arcStart)
        arcPath.addQuadCurve(to: arcEnd, control: arcControl)

        ctx.addPath(arcPath)
        ctx.setStrokeColor(primary)
        ctx.setLineWidth(1.35)
        ctx.setLineCap(.round)
        ctx.strokePath()

        // Crisp arrowhead aligned to the end tangent, with breathing room above the hero window
        let dx = arcEnd.x - arcControl.x
        let dy = arcEnd.y - arcControl.y
        let angle = atan2(dy, dx)
        let headLen: CGFloat = 2.3
        let spread: CGFloat = 0.62

        let p1 = CGPoint(
            x: arcEnd.x - headLen * cos(angle - spread),
            y: arcEnd.y - headLen * sin(angle - spread)
        )
        let p2 = CGPoint(
            x: arcEnd.x - headLen * cos(angle + spread),
            y: arcEnd.y - headLen * sin(angle + spread)
        )

        let headPath = CGMutablePath()
        headPath.move(to: p1)
        headPath.addLine(to: arcEnd)
        headPath.addLine(to: p2)

        ctx.addPath(headPath)
        ctx.setStrokeColor(primary)
        ctx.setLineWidth(1.35)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }
}
