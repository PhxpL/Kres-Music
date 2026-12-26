#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: generate-dmg-background.swift <version> <output.tiff>\n", stderr)
    exit(1)
}

let rawVersion = CommandLine.arguments[1].trimmingCharacters(in: .whitespacesAndNewlines)
let versionLabel = rawVersion.hasPrefix("v") ? rawVersion : "v\(rawVersion)"
let outputPath = CommandLine.arguments[2]

let logicalWidth = 660
let logicalHeight = 420

func renderPNG(scale: Int, to url: URL) throws {
    let width = logicalWidth * scale
    let height = logicalHeight * scale
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "DMGBackground", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate bitmap"])
    }
    rep.size = NSSize(width: logicalWidth, height: logicalHeight)

    guard let nsContext = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "DMGBackground", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to create graphics context"])
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsContext
    let ctx = nsContext.cgContext

    // Flip coordinates so y=0 is top edge (matching Finder coordinates).
    ctx.translateBy(x: 0, y: CGFloat(logicalHeight))
    ctx.scaleBy(x: 1, y: -1)

    // Dark radial gradient backdrop (#121316 center glow -> #090A0C corners).
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(srgbRed: 0.095, green: 0.100, blue: 0.118, alpha: 1.0),
        CGColor(srgbRed: 0.035, green: 0.039, blue: 0.047, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            gradient,
            startCenter: CGPoint(x: 330, y: 170),
            startRadius: 20,
            endCenter: CGPoint(x: 330, y: 210),
            endRadius: 430,
            options: [.drawsAfterEndLocation]
        )
    }

    // Subtle decorative corner arc rings.
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.03))
    ctx.setLineWidth(1.0)
    for r in stride(from: 60.0, through: 140.0, by: 20.0) {
        ctx.strokeEllipse(in: CGRect(x: -r, y: Double(logicalHeight) - r, width: r * 2, height: r * 2))
        ctx.strokeEllipse(in: CGRect(x: Double(logicalWidth) - r, y: Double(logicalHeight) - r, width: r * 2, height: r * 2))
    }

    // Helper for drawing text in flipped coordinates.
    func drawText(_ text: NSAttributedString, at origin: CGPoint) {
        ctx.saveGState()
        ctx.translateBy(x: origin.x, y: origin.y)
        ctx.scaleBy(x: 1, y: -1)
        text.draw(at: .zero)
        ctx.restoreGState()
    }

    // Title: "KresMusic" + version pill badge (e.g. "v1.3.0")
    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 30, weight: .bold),
        .foregroundColor: NSColor.white
    ]
    let titleStr = NSAttributedString(string: "KresMusic", attributes: titleAttrs)
    let titleSize = titleStr.size()

    let badgeAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .semibold),
        .foregroundColor: NSColor.white.withAlphaComponent(0.92)
    ]
    let badgeStr = NSAttributedString(string: versionLabel, attributes: badgeAttrs)
    let badgeTextSize = badgeStr.size()
    let badgePadX: CGFloat = 10
    let badgeHeight: CGFloat = 24
    let badgeWidth = badgeTextSize.width + badgePadX * 2
    let gap: CGFloat = 12
    let totalHeaderWidth = titleSize.width + gap + badgeWidth
    let headerX = (CGFloat(logicalWidth) - totalHeaderWidth) / 2.0
    let titleBaselineY: CGFloat = 78

    drawText(titleStr, at: CGPoint(x: headerX, y: titleBaselineY))

    let badgeRect = CGRect(
        x: headerX + titleSize.width + gap,
        y: titleBaselineY - titleSize.height * 0.62 - badgeHeight / 2.0 + 4,
        width: badgeWidth,
        height: badgeHeight
    )
    let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: badgeHeight / 2.0, cornerHeight: badgeHeight / 2.0, transform: nil)
    ctx.addPath(badgePath)
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.10))
    ctx.fillPath()
    ctx.addPath(badgePath)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.22))
    ctx.setLineWidth(1.0)
    ctx.strokePath()
    drawText(badgeStr, at: CGPoint(x: badgeRect.minX + badgePadX, y: badgeRect.maxY - 6))

    // Subtitle
    let subtitleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 14, weight: .regular),
        .foregroundColor: NSColor.white.withAlphaComponent(0.62)
    ]
    let subtitleStr = NSAttributedString(string: "YouTube Music, reimagined for macOS", attributes: subtitleAttrs)
    let subtitleSize = subtitleStr.size()
    drawText(subtitleStr, at: CGPoint(x: (CGFloat(logicalWidth) - subtitleSize.width) / 2.0, y: 108))

    // Drop zone rounded squares centered at exact Finder icon positions: {185, 206} and {475, 206}
    let boxSize: CGFloat = 148
    for centerX in [CGFloat(185), CGFloat(475)] {
        let boxRect = CGRect(x: centerX - boxSize / 2.0, y: 206 - boxSize / 2.0 + 8, width: boxSize, height: boxSize)
        let boxPath = CGPath(roundedRect: boxRect, cornerWidth: 26, cornerHeight: 26, transform: nil)
        ctx.addPath(boxPath)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.04))
        ctx.fillPath()
        ctx.addPath(boxPath)
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.12))
        ctx.setLineWidth(1.0)
        ctx.strokePath()
    }

    // Center arrow capsule pointing right (between x=276 and x=384, y=214)
    let pillRect = CGRect(x: 276, y: 194, width: 108, height: 40)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 20, cornerHeight: 20, transform: nil)
    ctx.addPath(pillPath)
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.04))
    ctx.fillPath()
    ctx.addPath(pillPath)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14))
    ctx.setLineWidth(1.0)
    ctx.strokePath()

    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.85))
    ctx.setLineWidth(2.0)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: 294, y: 214))
    ctx.addLine(to: CGPoint(x: 364, y: 214))
    ctx.move(to: CGPoint(x: 356, y: 206))
    ctx.addLine(to: CGPoint(x: 365, y: 214))
    ctx.addLine(to: CGPoint(x: 356, y: 222))
    ctx.strokePath()

    // Bottom instruction line
    let installAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
        .foregroundColor: NSColor.white
    ]
    let installStr = NSAttributedString(string: "Drag KresMusic into Applications to install", attributes: installAttrs)
    let installSize = installStr.size()
    drawText(installStr, at: CGPoint(x: (CGFloat(logicalWidth) - installSize.width) / 2.0, y: 358))

    // Footer line (no Beta!)
    let footerAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 12, weight: .regular),
        .foregroundColor: NSColor.white.withAlphaComponent(0.52)
    ]
    let footerStr = NSAttributedString(
        string: "macOS 26+ (Apple Silicon) · If macOS blocks first launch, right-click KresMusic → Open",
        attributes: footerAttrs
    )
    let footerSize = footerStr.size()
    drawText(footerStr, at: CGPoint(x: (CGFloat(logicalWidth) - footerSize.width) / 2.0, y: 384))

    NSGraphicsContext.restoreGraphicsState()

    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "DMGBackground", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try pngData.write(to: url)
}

let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("kres-dmg-bg-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempDir) }

let png1x = tempDir.appendingPathComponent("bg-1x.png")
let png2x = tempDir.appendingPathComponent("bg-2x.png")
try renderPNG(scale: 1, to: png1x)
try renderPNG(scale: 2, to: png2x)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
proc.arguments = ["-cathidpicheck", png1x.path, png2x.path, "-out", outputPath]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fputs("tiffutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
print("Generated \(outputPath) for \(versionLabel)")
