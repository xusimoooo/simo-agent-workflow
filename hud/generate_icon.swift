import AppKit
import CoreGraphics
import Foundation

func renderIcon(size: Int, to url: URL) {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: s, height: s)

    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)
    cg.interpolationQuality = .high

    // Scale from 1024pt design grid
    let scale = s / 1024.0
    cg.scaleBy(x: scale, y: scale)

    // macOS standard squircle geometry: 824x824 centered inside 1024x1024
    let pad: CGFloat = 100.0
    let boxSize: CGFloat = 824.0
    let boxRect = CGRect(x: pad, y: pad, width: boxSize, height: boxSize)
    let cornerR: CGFloat = 185.0

    let squirclePath = CGPath(roundedRect: boxRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)

    // Soft macOS ambient drop shadow
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: NSColor(white: 0, alpha: 0.42).cgColor)
    cg.setFillColor(NSColor(srgbRed: 0.05, green: 0.06, blue: 0.08, alpha: 1.0).cgColor)
    cg.addPath(squirclePath)
    cg.fillPath()
    cg.restoreGState()

    // Clip inside squircle for background gradient & internal motifs
    cg.saveGState()
    cg.addPath(squirclePath)
    cg.clip()

    // Deep obsidian-navy vertical gradient
    let cs = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(srgbRed: 0.125, green: 0.145, blue: 0.195, alpha: 1.0).cgColor,
        NSColor(srgbRed: 0.055, green: 0.065, blue: 0.092, alpha: 1.0).cgColor,
        NSColor(srgbRed: 0.024, green: 0.028, blue: 0.042, alpha: 1.0).cgColor
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.55, 1.0])!
    cg.drawLinearGradient(bgGrad, start: CGPoint(x: 512, y: pad + boxSize), end: CGPoint(x: 512, y: pad), options: [])

    // Subtle radial top atmospheric glow
    let glowColors = [
        NSColor(srgbRed: 0.38, green: 0.46, blue: 0.85, alpha: 0.16).cgColor,
        NSColor(srgbRed: 0.38, green: 0.46, blue: 0.85, alpha: 0.0).cgColor
    ] as CFArray
    let glowGrad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 1.0])!
    cg.drawRadialGradient(glowGrad, startCenter: CGPoint(x: 512, y: 760), startRadius: 0, endCenter: CGPoint(x: 512, y: 720), endRadius: 460, options: [.drawsBeforeStartLocation])

    // 4 AI Channel colors: Purple (Background), Blue (2api), Orange (Delegate), Green (T3)
    let channels: [(x: CGFloat, color: NSColor)] = [
        (320, NSColor(srgbRed: 0.75, green: 0.35, blue: 0.95, alpha: 1.0)),
        (448, NSColor(srgbRed: 0.04, green: 0.52, blue: 1.00, alpha: 1.0)),
        (576, NSColor(srgbRed: 1.00, green: 0.62, blue: 0.04, alpha: 1.0)),
        (704, NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1.0))
    ]

    // Converging signal lanes rising from bottom hub up into the floating capsule
    for (idx, ch) in channels.enumerated() {
        let lane = CGMutablePath()
        let startX = 512 + (CGFloat(idx) - 1.5) * 32.0
        let startY: CGFloat = 246.0
        let endX = ch.x
        let endY: CGFloat = 530.0
        lane.move(to: CGPoint(x: startX, y: startY))
        lane.addCurve(
            to: CGPoint(x: endX, y: endY),
            control1: CGPoint(x: startX, y: 390),
            control2: CGPoint(x: endX, y: 380)
        )

        // Subtle colored glow under each lane
        cg.saveGState()
        cg.addPath(lane)
        cg.setLineCap(.round)
        cg.setLineWidth(38)
        cg.setStrokeColor(ch.color.withAlphaComponent(0.16).cgColor)
        cg.strokePath()
        cg.restoreGState()

        // Crisp translucent lane core
        cg.saveGState()
        cg.addPath(lane)
        cg.setLineCap(.round)
        cg.setLineWidth(18)
        cg.setStrokeColor(ch.color.withAlphaComponent(0.72).cgColor)
        cg.strokePath()
        cg.restoreGState()
    }

    // Bottom nexus arc / core hub
    let hubRect = CGRect(x: 422, y: 212, width: 180, height: 64)
    let hubPath = CGPath(roundedRect: hubRect, cornerWidth: 32, cornerHeight: 32, transform: nil)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -4), blur: 18, color: NSColor(white: 0, alpha: 0.55).cgColor)
    cg.setFillColor(NSColor(srgbRed: 0.13, green: 0.15, blue: 0.21, alpha: 0.96).cgColor)
    cg.addPath(hubPath)
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(hubPath)
    cg.setLineWidth(3)
    cg.setStrokeColor(NSColor(white: 1.0, alpha: 0.20).cgColor)
    cg.strokePath()
    cg.restoreGState()

    // Crisp horizontal pulse bar inside bottom hub
    let pulseRect = CGRect(x: 454, y: 238, width: 116, height: 12)
    let pulsePath = CGPath(roundedRect: pulseRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
    cg.saveGState()
    cg.addPath(pulsePath)
    cg.clip()
    let barColors = [
        channels[0].color.cgColor,
        channels[1].color.cgColor,
        channels[2].color.cgColor,
        channels[3].color.cgColor
    ] as CFArray
    let barGrad = CGGradient(colorsSpace: cs, colors: barColors, locations: [0.0, 0.34, 0.67, 1.0])!
    cg.drawLinearGradient(barGrad, start: CGPoint(x: pulseRect.minX, y: 244), end: CGPoint(x: pulseRect.maxX, y: 244), options: [])
    cg.restoreGState()

    // Floating Notch-inspired Capsule Dock (centered upper-mid)
    let capRect = CGRect(x: 222, y: 500, width: 580, height: 196)
    let capPath = CGPath(roundedRect: capRect, cornerWidth: 98, cornerHeight: 98, transform: nil)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -14), blur: 32, color: NSColor(white: 0, alpha: 0.68).cgColor)
    cg.setFillColor(NSColor(srgbRed: 0.03, green: 0.035, blue: 0.05, alpha: 1.0).cgColor)
    cg.addPath(capPath)
    cg.fillPath()
    cg.restoreGState()

    // Capsule subtle specular rim
    cg.saveGState()
    cg.addPath(capPath)
    cg.setLineWidth(4)
    cg.setStrokeColor(NSColor(white: 1.0, alpha: 0.16).cgColor)
    cg.strokePath()
    cg.restoreGState()

    // 4 luminous channel dots inside the capsule
    let dotY: CGFloat = 598.0
    for ch in channels {
        // Outer halo
        let haloR: CGFloat = 50.0
        cg.setFillColor(ch.color.withAlphaComponent(0.24).cgColor)
        cg.fillEllipse(in: CGRect(x: ch.x - haloR, y: dotY - haloR, width: haloR * 2, height: haloR * 2))

        // Vivid core
        let coreR: CGFloat = 31.0
        cg.saveGState()
        cg.setShadow(offset: .zero, blur: 16, color: ch.color.withAlphaComponent(0.65).cgColor)
        cg.setFillColor(ch.color.cgColor)
        cg.fillEllipse(in: CGRect(x: ch.x - coreR, y: dotY - coreR, width: coreR * 2, height: coreR * 2))
        cg.restoreGState()

        // Specular center dot
        let specR: CGFloat = 10.0
        cg.setFillColor(NSColor(white: 1.0, alpha: 0.35).cgColor)
        cg.fillEllipse(in: CGRect(x: ch.x - specR - 5, y: dotY + 6, width: specR * 1.4, height: specR * 1.1))
    }

    // Top inner squircle highlight edge (subtle Apple depth)
    cg.saveGState()
    cg.addPath(squirclePath)
    cg.setLineWidth(3.5)
    cg.setStrokeColor(NSColor(white: 1.0, alpha: 0.14).cgColor)
    cg.strokePath()
    cg.restoreGState()

    cg.restoreGState() // End squircle clip

    NSGraphicsContext.restoreGraphicsState()

    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: url)
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try! FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]
for (name, px) in sizes {
    renderIcon(size: px, to: outDir.appendingPathComponent(name))
}
print("ICONSET_OK")
