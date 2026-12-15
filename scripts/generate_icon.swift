#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output.icns>\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("NotchBuddyIcon-\(UUID().uuidString)")
let iconsetDir = tempDir.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempDir) }

func renderIcon(pixelSize: Int) -> Data {
    let s = CGFloat(pixelSize)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let inset = s * 0.08
    let cardRect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = cardRect.width * 0.225
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: radius, yRadius: radius)

    // Deep obsidian vertical gradient background
    let bgGrad = NSGradient(colors: [
        NSColor(srgbRed: 0.14, green: 0.15, blue: 0.21, alpha: 1.0),
        NSColor(srgbRed: 0.05, green: 0.05, blue: 0.08, alpha: 1.0)
    ])!
    bgGrad.draw(in: cardPath, angle: -90)

    // Subtle rim border
    NSColor.white.withAlphaComponent(0.14).setStroke()
    cardPath.lineWidth = max(1, s * 0.012)
    cardPath.stroke()

    // Glowing ambient halo under the notch
    NSGraphicsContext.saveGraphicsState()
    cardPath.addClip()

    let glowRect = NSRect(x: s * 0.15, y: s * 0.42, width: s * 0.70, height: s * 0.42)
    let glowGrad = NSGradient(colors: [
        NSColor(srgbRed: 0.56, green: 0.34, blue: 1.0, alpha: 0.42),
        NSColor(srgbRed: 0.16, green: 0.78, blue: 0.98, alpha: 0.18),
        NSColor.clear
    ])!
    glowGrad.draw(in: NSBezierPath(ovalIn: glowRect), relativeCenterPosition: .zero)

    // Sculpted top Notch silhouette attached to top of icon card
    let notchW = cardRect.width * 0.74
    let notchH = cardRect.height * 0.44
    let notchRect = NSRect(
        x: cardRect.midX - notchW / 2,
        y: cardRect.maxY - notchH,
        width: notchW,
        height: notchH + s * 0.05
    )
    let notchPath = NSBezierPath(roundedRect: notchRect, xRadius: s * 0.11, yRadius: s * 0.11)
    NSColor.black.setFill()
    notchPath.fill()

    NSColor.white.withAlphaComponent(0.16).setStroke()
    notchPath.lineWidth = max(1, s * 0.008)
    notchPath.stroke()

    // Subtle camera lens dot at top-center
    let camSize = s * 0.055
    let camRect = NSRect(x: cardRect.midX - camSize / 2, y: cardRect.maxY - s * 0.11, width: camSize, height: camSize)
    NSColor(srgbRed: 0.12, green: 0.16, blue: 0.24, alpha: 1.0).setFill()
    NSBezierPath(ovalIn: camRect).fill()

    // 4 mini workspace tiles inside the notch island
    let tileW = notchW * 0.17
    let tileH = tileW
    let gap = notchW * 0.045
    let totalW = tileW * 4 + gap * 3
    let startX = cardRect.midX - totalW / 2
    let tileY = notchRect.minY + notchH * 0.22
    let tileColors: [NSColor] = [
        NSColor(srgbRed: 0.68, green: 0.42, blue: 1.00, alpha: 1.0),
        NSColor(srgbRed: 0.20, green: 0.78, blue: 0.96, alpha: 1.0),
        NSColor(srgbRed: 0.24, green: 0.82, blue: 0.46, alpha: 1.0),
        NSColor(srgbRed: 1.00, green: 0.58, blue: 0.16, alpha: 1.0)
    ]
    for i in 0..<4 {
        let r = NSRect(x: startX + CGFloat(i) * (tileW + gap), y: tileY, width: tileW, height: tileH)
        let p = NSBezierPath(roundedRect: r, xRadius: tileW * 0.28, yRadius: tileW * 0.28)
        tileColors[i].setFill()
        p.fill()
    }

    // Bottom floating pill dock hint
    let pillW = cardRect.width * 0.42
    let pillH = s * 0.045
    let pillRect = NSRect(x: cardRect.midX - pillW / 2, y: cardRect.minY + cardRect.height * 0.18, width: pillW, height: pillH)
    let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillH / 2, yRadius: pillH / 2)
    let pillGrad = NSGradient(colors: [
        NSColor(srgbRed: 0.68, green: 0.42, blue: 1.00, alpha: 0.95),
        NSColor(srgbRed: 0.20, green: 0.82, blue: 0.96, alpha: 0.95)
    ])!
    pillGrad.draw(in: pillPath, angle: 0)

    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.restoreGraphicsState()

    return rep.representation(using: .png, properties: [:])!
}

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
    try renderIcon(pixelSize: px).write(to: iconsetDir.appendingPathComponent(name))
}

try FileManager.default.createDirectory(at: outputICNS.deletingLastPathComponent(), withIntermediateDirectories: true)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", outputICNS.path]
try proc.run()
proc.waitUntilExit()
exit(proc.terminationStatus)
