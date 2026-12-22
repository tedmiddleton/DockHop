#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Renders a crisp, HIG-proportioned 1024x1024 macOS app icon for DockHop
// (824x824 continuous-style rounded rect centered inside 1024x1024 with transparent margins).

let args = CommandLine.arguments
let outputPath = args.count > 1 ? args[1] : "Assets/AppIcon.png"
let icnsOutputPath: String? = args.count > 2 ? args[2] : nil

let canvasSize: CGFloat = 1024
let iconSize: CGFloat = 824
let margin: CGFloat = (canvasSize - iconSize) / 2.0 // 100
let cornerRadius: CGFloat = iconSize * 0.2237       // Apple macOS icon corner proportion (~184pt)

guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(
        data: nil,
        width: Int(canvasSize),
        height: Int(canvasSize),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      )
else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}

ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

func roundedRectPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func makeColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [r, g, b, a])!
}

let iconRect = CGRect(x: margin, y: margin, width: iconSize, height: iconSize)
let squircle = roundedRectPath(iconRect, radius: cornerRadius)

// 1. Soft macOS icon drop shadow outside the squircle
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 34, color: makeColor(0.0, 0.04, 0.14, 0.34))
ctx.addPath(squircle)
ctx.setFillColor(makeColor(0.08, 0.22, 0.52, 1.0))
ctx.fillPath()
ctx.restoreGState()

// 2. Clip to squircle for all interior artwork
ctx.saveGState()
ctx.addPath(squircle)
ctx.clip()

// Background rich gradient (deep midnight cobalt at bottom -> bright cerulean sky at top)
let bgColors = [
    makeColor(0.05, 0.12, 0.30, 1.0),
    makeColor(0.09, 0.28, 0.62, 1.0),
    makeColor(0.16, 0.56, 0.94, 1.0)
] as CFArray
if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
    ctx.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: canvasSize / 2, y: margin),
        end: CGPoint(x: canvasSize / 2, y: margin + iconSize),
        options: []
    )
}

// Subtle ambient top-right radial glow
let glowColors = [
    makeColor(0.45, 0.85, 1.0, 0.32),
    makeColor(0.45, 0.85, 1.0, 0.0)
] as CFArray
if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
    ctx.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: margin + iconSize * 0.72, y: margin + iconSize * 0.78),
        startRadius: 0,
        endCenter: CGPoint(x: margin + iconSize * 0.72, y: margin + iconSize * 0.78),
        endRadius: 460,
        options: [.drawsAfterEndLocation]
    )
}

// 3. Ghost "source" window in upper-left (where the window hopped from)
let ghostRect = CGRect(x: margin + 96, y: margin + 455, width: 250, height: 185)
let ghostPath = roundedRectPath(ghostRect, radius: 28)

ctx.saveGState()
ctx.addPath(ghostPath)
ctx.setFillColor(makeColor(1, 1, 1, 0.11))
ctx.fillPath()

ctx.addPath(ghostPath)
ctx.setStrokeColor(makeColor(1, 1, 1, 0.38))
ctx.setLineWidth(6)
ctx.setLineDash(phase: 0, lengths: [16, 14])
ctx.strokePath()
ctx.restoreGState()

// Faint titlebar dots in ghost window
for i in 0..<3 {
    let dotRect = CGRect(
        x: ghostRect.minX + 26 + CGFloat(i) * 24,
        y: ghostRect.maxY - 34,
        width: 12,
        height: 12
    )
    ctx.setFillColor(makeColor(1, 1, 1, 0.32))
    ctx.fillEllipse(in: dotRect)
}

// 4. Frosted macOS Dock bar at bottom of squircle
let dockRect = CGRect(x: margin + 88, y: margin + 78, width: iconSize - 176, height: 124)
let dockPath = roundedRectPath(dockRect, radius: 40)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: makeColor(0.01, 0.05, 0.16, 0.38))
ctx.addPath(dockPath)
ctx.setFillColor(makeColor(1, 1, 1, 0.22))
ctx.fillPath()
ctx.restoreGState()

// Dock border sheen
ctx.saveGState()
ctx.addPath(dockPath)
ctx.setStrokeColor(makeColor(1, 1, 1, 0.48))
ctx.setLineWidth(4)
ctx.strokePath()
ctx.restoreGState()

// Dock icon tiles inside the Dock bar (4 sleek mini tiles, 3rd highlighted as clicked)
let tileCount = 4
let tileSize: CGFloat = 70
let tileGap: CGFloat = 34
let totalTilesW = CGFloat(tileCount) * tileSize + CGFloat(tileCount - 1) * tileGap
let tilesStartX = dockRect.midX - totalTilesW / 2
let tileY = dockRect.midY - tileSize / 2 + 4

let tileColors: [CGColor] = [
    makeColor(0.95, 0.98, 1.0, 0.40),
    makeColor(0.95, 0.98, 1.0, 0.40),
    makeColor(0.32, 0.90, 1.0, 0.95), // active/clicked Dock icon!
    makeColor(0.95, 0.98, 1.0, 0.40)
]

for idx in 0..<tileCount {
    let tx = tilesStartX + CGFloat(idx) * (tileSize + tileGap)
    let tRect = CGRect(x: tx, y: tileY, width: tileSize, height: tileSize)
    let tPath = roundedRectPath(tRect, radius: 18)

    ctx.saveGState()
    if idx == 2 {
        ctx.setShadow(offset: .zero, blur: 18, color: makeColor(0.35, 0.92, 1.0, 0.85))
    }
    ctx.addPath(tPath)
    ctx.setFillColor(tileColors[idx])
    ctx.fillPath()
    ctx.restoreGState()

    // Active running dot under clicked tile
    if idx == 2 {
        let indicator = CGRect(x: tRect.midX - 6, y: dockRect.minY + 10, width: 12, height: 12)
        ctx.setFillColor(makeColor(1, 1, 1, 0.95))
        ctx.fillEllipse(in: indicator)
    }
}

// 5. Crisp Foreground Hero Window (landed above the Dock on the target display)
let heroRect = CGRect(x: margin + 300, y: margin + 270, width: 426, height: 318)
let heroPath = roundedRectPath(heroRect, radius: 38)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 36, color: makeColor(0.01, 0.06, 0.20, 0.42))
ctx.addPath(heroPath)
ctx.setFillColor(makeColor(0.98, 0.99, 1.0, 0.97))
ctx.fillPath()
ctx.restoreGState()

// Hero window subtle vertical tint
ctx.saveGState()
ctx.addPath(heroPath)
ctx.clip()

let winColors = [
    makeColor(0.90, 0.95, 1.0, 1.0),
    makeColor(1.0, 1.0, 1.0, 1.0)
] as CFArray
if let winGrad = CGGradient(colorsSpace: colorSpace, colors: winColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(
        winGrad,
        start: CGPoint(x: heroRect.midX, y: heroRect.minY),
        end: CGPoint(x: heroRect.midX, y: heroRect.maxY),
        options: []
    )
}

// Title bar strip
let titleBarH: CGFloat = 68
let titleBarRect = CGRect(x: heroRect.minX, y: heroRect.maxY - titleBarH, width: heroRect.width, height: titleBarH)
ctx.setFillColor(makeColor(0.84, 0.91, 0.99, 0.55))
ctx.fill(titleBarRect)

// Divider line under title bar
ctx.setFillColor(makeColor(0.65, 0.78, 0.92, 0.45))
ctx.fill(CGRect(x: heroRect.minX, y: heroRect.maxY - titleBarH, width: heroRect.width, height: 2))

// macOS traffic-light dots
let dotColors = [
    makeColor(1.00, 0.37, 0.34, 1.0),
    makeColor(1.00, 0.74, 0.18, 1.0),
    makeColor(0.16, 0.79, 0.26, 1.0)
]
for (i, dotColor) in dotColors.enumerated() {
    let dotRect = CGRect(
        x: heroRect.minX + 34 + CGFloat(i) * 38,
        y: heroRect.maxY - 45,
        width: 22,
        height: 22
    )
    ctx.setFillColor(dotColor)
    ctx.fillEllipse(in: dotRect)
}

// Clean minimal content bars inside hero window
let contentBar1 = roundedRectPath(
    CGRect(x: heroRect.minX + 42, y: heroRect.minY + 148, width: 220, height: 28),
    radius: 14
)
ctx.addPath(contentBar1)
ctx.setFillColor(makeColor(0.16, 0.52, 0.92, 0.22))
ctx.fillPath()

let contentBar2 = roundedRectPath(
    CGRect(x: heroRect.minX + 42, y: heroRect.minY + 96, width: 320, height: 24),
    radius: 12
)
ctx.addPath(contentBar2)
ctx.setFillColor(makeColor(0.16, 0.52, 0.92, 0.13))
ctx.fillPath()

let contentBar3 = roundedRectPath(
    CGRect(x: heroRect.minX + 42, y: heroRect.minY + 50, width: 260, height: 24),
    radius: 12
)
ctx.addPath(contentBar3)
ctx.setFillColor(makeColor(0.16, 0.52, 0.92, 0.13))
ctx.fillPath()

ctx.restoreGState()

// Hero window outer highlight rim
ctx.saveGState()
ctx.addPath(heroPath)
ctx.setStrokeColor(makeColor(1, 1, 1, 0.9))
ctx.setLineWidth(3)
ctx.strokePath()
ctx.restoreGState()

// 6. Luminous curved "Hop" arc arrow sweeping from ghost window over into hero window
let arcStart = CGPoint(x: ghostRect.midX + 18, y: ghostRect.maxY + 14)
let arcControl = CGPoint(x: margin + 380, y: margin + 780)
let arcEnd = CGPoint(x: heroRect.midX + 12, y: heroRect.maxY + 26)

let arcPath = CGMutablePath()
arcPath.move(to: arcStart)
arcPath.addQuadCurve(to: arcEnd, control: arcControl)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: makeColor(0.10, 0.85, 1.0, 0.70))
ctx.addPath(arcPath)
ctx.setStrokeColor(makeColor(0.42, 0.95, 1.0, 0.98))
ctx.setLineWidth(26)
ctx.setLineCap(.round)
ctx.strokePath()

// Arrowhead aligned with tangent at arcEnd (direction = arcEnd - arcControl)
let tangent = CGVector(dx: arcEnd.x - arcControl.x, dy: arcEnd.y - arcControl.y)
let angle = atan2(tangent.dy, tangent.dx)
let headLength: CGFloat = 58
let headSpread: CGFloat = 0.62

let p1 = CGPoint(
    x: arcEnd.x - headLength * cos(angle - headSpread),
    y: arcEnd.y - headLength * sin(angle - headSpread)
)
let p2 = CGPoint(
    x: arcEnd.x - headLength * cos(angle + headSpread),
    y: arcEnd.y - headLength * sin(angle + headSpread)
)

let headPath = CGMutablePath()
headPath.move(to: p1)
headPath.addLine(to: arcEnd)
headPath.addLine(to: p2)

ctx.addPath(headPath)
ctx.setStrokeColor(makeColor(0.42, 0.95, 1.0, 0.98))
ctx.setLineWidth(26)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.strokePath()
ctx.restoreGState()

// 7. Subtle top-edge inner glass rim on the squircle
ctx.saveGState()
ctx.addPath(squircle)
ctx.setStrokeColor(makeColor(1, 1, 1, 0.28))
ctx.setLineWidth(6)
ctx.strokePath()
ctx.restoreGState()

ctx.restoreGState() // end squircle clip

guard let cgImage = ctx.makeImage() else {
    fputs("Failed to make CGImage\n", stderr)
    exit(1)
}

let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}

let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outURL)
print("Wrote vector icon to \(outURL.path)")

if let icnsOutputPath {
    func resizedPNGData(from source: CGImage, pixelSize: Int) -> Data? {
        guard let scaledCtx = CGContext(
            data: nil,
            width: pixelSize,
            height: pixelSize,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        scaledCtx.interpolationQuality = .high
        scaledCtx.setAllowsAntialiasing(true)
        scaledCtx.setShouldAntialias(true)
        scaledCtx.draw(source, in: CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
        guard let scaledImage = scaledCtx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: scaledImage).representation(using: .png, properties: [:])
    }

    // Standard macOS PNG-backed .icns chunk types (16px through 1024px, 1x and 2x)
    let entries: [(String, Int)] = [
        ("icp4", 16),   // 16x16 @1x
        ("ic11", 32),   // 16x16 @2x
        ("icp5", 32),   // 32x32 @1x
        ("ic12", 64),   // 32x32 @2x
        ("ic07", 128),  // 128x128 @1x
        ("ic13", 256),  // 128x128 @2x
        ("ic08", 256),  // 256x256 @1x
        ("ic14", 512),  // 256x256 @2x
        ("ic09", 512),  // 512x512 @1x
        ("ic10", 1024)  // 512x512 @2x
    ]

    var pngCache: [Int: Data] = [1024: pngData]
    var body = Data()

    for (fourCC, size) in entries {
        let data: Data
        if let cached = pngCache[size] {
            data = cached
        } else if let rendered = resizedPNGData(from: cgImage, pixelSize: size) {
            pngCache[size] = rendered
            data = rendered
        } else {
            fputs("Failed to render \(size)x\(size) icon size\n", stderr)
            exit(1)
        }

        let typeBytes = fourCC.data(using: .ascii)!
        var chunkLen = UInt32(8 + data.count).bigEndian
        body.append(typeBytes)
        body.append(Data(bytes: &chunkLen, count: 4))
        body.append(data)
    }

    var icns = Data("icns".utf8)
    var totalLen = UInt32(8 + body.count).bigEndian
    icns.append(Data(bytes: &totalLen, count: 4))
    icns.append(body)

    let icnsURL = URL(fileURLWithPath: icnsOutputPath)
    try FileManager.default.createDirectory(at: icnsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try icns.write(to: icnsURL)
    print("Wrote ICNS bundle icon to \(icnsURL.path)")
}
