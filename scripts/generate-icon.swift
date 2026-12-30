#!/usr/bin/env swift
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: generate-icon.swift <AppIcon.iconset>\n", stderr)
    exit(1)
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

let cs = CGColorSpaceCreateDeviceRGB()

func renderIcon(size: Int) -> CGImage {
    let s = CGFloat(size)
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // Rounded macOS squircle background
    let pad = s * 0.08
    let rect = CGRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
    let radius = rect.width * 0.225
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    // Deep obsidian-to-indigo gradient
    let bgColors = [
        CGColor(colorSpace: cs, components: [0.05, 0.06, 0.11, 1.0])!,
        CGColor(colorSpace: cs, components: [0.10, 0.12, 0.22, 1.0])!,
        CGColor(colorSpace: cs, components: [0.03, 0.04, 0.07, 1.0])!,
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.52, 1.0])!
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

    // Subtle luminous cyan/violet aura behind prism
    let glowColors = [
        CGColor(colorSpace: cs, components: [0.18, 0.72, 0.98, 0.45])!,
        CGColor(colorSpace: cs, components: [0.58, 0.28, 0.98, 0.22])!,
        CGColor(colorSpace: cs, components: [0.0, 0.0, 0.0, 0.0])!,
    ] as CFArray
    let glowGrad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 0.45, 1.0])!
    ctx.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: s * 0.5, y: s * 0.52),
        startRadius: s * 0.02,
        endCenter: CGPoint(x: s * 0.5, y: s * 0.52),
        endRadius: s * 0.44,
        options: []
    )

    // Sweeping light-ribbon wave (cyan -> violet -> warm gold)
    let ribbonPath = CGMutablePath()
    ribbonPath.move(to: CGPoint(x: s * 0.06, y: s * 0.34))
    ribbonPath.addCurve(
        to: CGPoint(x: s * 0.94, y: s * 0.68),
        control1: CGPoint(x: s * 0.36, y: s * 0.62),
        control2: CGPoint(x: s * 0.64, y: s * 0.26)
    )
    ribbonPath.addLine(to: CGPoint(x: s * 0.94, y: s * 0.54))
    ribbonPath.addCurve(
        to: CGPoint(x: s * 0.06, y: s * 0.22),
        control1: CGPoint(x: s * 0.64, y: s * 0.14),
        control2: CGPoint(x: s * 0.36, y: s * 0.48)
    )
    ribbonPath.closeSubpath()

    ctx.saveGState()
    ctx.addPath(ribbonPath)
    ctx.clip()
    let ribColors = [
        CGColor(colorSpace: cs, components: [0.16, 0.88, 0.98, 0.95])!,
        CGColor(colorSpace: cs, components: [0.56, 0.38, 0.98, 0.95])!,
        CGColor(colorSpace: cs, components: [0.99, 0.68, 0.25, 0.95])!,
    ] as CFArray
    let ribGrad = CGGradient(colorsSpace: cs, colors: ribColors, locations: [0.0, 0.52, 1.0])!
    ctx.drawLinearGradient(ribGrad, start: CGPoint(x: s * 0.1, y: s * 0.2), end: CGPoint(x: s * 0.9, y: s * 0.8), options: [])
    ctx.restoreGState()

    // Central luminous aperture ring
    let ringCenter = CGPoint(x: s * 0.5, y: s * 0.5)
    let ringRadius = s * 0.22
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.92])!)
    ctx.setLineWidth(max(1.5, s * 0.036))
    ctx.strokeEllipse(in: CGRect(
        x: ringCenter.x - ringRadius,
        y: ringCenter.y - ringRadius,
        width: ringRadius * 2,
        height: ringRadius * 2
    ))

    // Four-point star sparkle centered inside aperture
    let starR = s * 0.13
    let starInner = s * 0.032
    let star = CGMutablePath()
    star.move(to: CGPoint(x: ringCenter.x, y: ringCenter.y + starR))
    star.addQuadCurve(to: CGPoint(x: ringCenter.x + starR, y: ringCenter.y), control: CGPoint(x: ringCenter.x + starInner, y: ringCenter.y + starInner))
    star.addQuadCurve(to: CGPoint(x: ringCenter.x, y: ringCenter.y - starR), control: CGPoint(x: ringCenter.x + starInner, y: ringCenter.y - starInner))
    star.addQuadCurve(to: CGPoint(x: ringCenter.x - starR, y: ringCenter.y), control: CGPoint(x: ringCenter.x - starInner, y: ringCenter.y - starInner))
    star.addQuadCurve(to: CGPoint(x: ringCenter.x, y: ringCenter.y + starR), control: CGPoint(x: ringCenter.x - starInner, y: ringCenter.y + starInner))
    star.closeSubpath()
    ctx.setFillColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.98])!)
    ctx.addPath(star)
    ctx.fillPath()

    // Subtle glass rim border
    ctx.restoreGState()
    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.18])!)
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()

    return ctx.makeImage()!
}

for (name, px) in specs {
    let img = renderIcon(size: px)
    let dst = outDir.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(dst as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    guard CGImageDestinationFinalize(dest) else {
        fputs("Failed writing \(name)\n", stderr)
        exit(1)
    }
}
print("Generated AppIcon.iconset cleanly.")
