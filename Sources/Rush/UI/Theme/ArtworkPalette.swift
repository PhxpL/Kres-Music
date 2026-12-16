import AppKit
import CoreGraphics
import SwiftUI

/// Rich song color palette extracted from album artwork for Now Playing gradients and Liquid Glass tinting.
public struct ArtworkPalette: Sendable, Equatable {
    public let accent: Color
    public let secondaryAccent: Color
    public let meshColors: [Color] // 9 colors for 3x3 MeshGradient

    public var glassTint: Color {
        accent.opacity(0.20)
    }

    public var subtleGlassTint: Color {
        accent.opacity(0.13)
    }

    public static let `default` = ArtworkPalette(
        accent: Color(red: 251.0 / 255.0, green: 74.0 / 255.0, blue: 98.0 / 255.0),
        secondaryAccent: Color(red: 132.0 / 255.0, green: 62.0 / 255.0, blue: 170.0 / 255.0),
        meshColors: [
            Color(red: 0.18, green: 0.06, blue: 0.11),
            Color(red: 0.26, green: 0.08, blue: 0.15),
            Color(red: 0.11, green: 0.08, blue: 0.19),
            Color(red: 0.22, green: 0.07, blue: 0.14),
            Color(red: 0.32, green: 0.10, blue: 0.18),
            Color(red: 0.14, green: 0.08, blue: 0.22),
            Color(red: 0.07, green: 0.05, blue: 0.09),
            Color(red: 0.12, green: 0.06, blue: 0.12),
            Color(red: 0.06, green: 0.05, blue: 0.10)
        ]
    )
}

public actor ArtworkColorExtractor {
    public static let shared = ArtworkColorExtractor()
    private var cache: [URL: ArtworkPalette] = [:]

    public func palette(for url: URL?) async -> ArtworkPalette {
        guard let url else { return .default }
        if let cached = cache[url] { return cached }

        guard let image = await ImageCache.shared.image(for: url, maxPixelSize: 128),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return .default
        }

        let extracted = Self.extractPalette(from: cgImage)
        cache[url] = extracted
        return extracted
    }

    private static func extractPalette(from cgImage: CGImage) -> ArtworkPalette {
        let size = 12
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return .default
        }
        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

        var gridColors: [Color] = []
        gridColors.reserveCapacity(9)

        var bestAccent: (score: Double, color: Color) = (0, ArtworkPalette.default.accent)
        var secondAccent: (score: Double, color: Color) = (0, ArtworkPalette.default.secondaryAccent)

        for row in 0..<3 {
            for col in 0..<3 {
                var rSum = 0.0, gSum = 0.0, bSum = 0.0
                let count = 16.0
                for dy in 0..<4 {
                    for dx in 0..<4 {
                        let px = col * 4 + dx
                        let py = row * 4 + dy
                        let idx = (py * size + px) * 4
                        rSum += Double(pixels[idx]) / 255.0
                        gSum += Double(pixels[idx + 1]) / 255.0
                        bSum += Double(pixels[idx + 2]) / 255.0
                    }
                }
                let r = rSum / count
                let g = gSum / count
                let b = bSum / count
                let nsColor = NSColor(calibratedRed: r, green: g, blue: b, alpha: 1.0)
                var h: CGFloat = 0, s: CGFloat = 0, br: CGFloat = 0, a: CGFloat = 0
                nsColor.getHue(&h, saturation: &s, brightness: &br, alpha: &a)

                // Rich dark backdrop tones: vivid saturation, clamped brightness (0.10...0.38) so white text exceeds 4.5:1 contrast
                let boostedSat = min(0.95, max(0.32, Double(s) * 1.38 + 0.08))
                let rowDepthFactor = row == 2 ? 0.30 : (row == 0 ? 0.44 : 0.48)
                let darkBri = min(0.40, max(0.09, Double(br) * rowDepthFactor + 0.05))
                gridColors.append(Color(hue: Double(h), saturation: boostedSat, brightness: darkBri))

                let accentScore = Double(s) * (0.4 + Double(br) * 0.6)
                let candidate = Color(
                    hue: Double(h),
                    saturation: min(0.92, max(0.45, Double(s) * 1.25 + 0.15)),
                    brightness: min(0.92, max(0.68, Double(br) * 0.9 + 0.22))
                )
                if accentScore > bestAccent.score {
                    secondAccent = bestAccent
                    bestAccent = (accentScore, candidate)
                } else if accentScore > secondAccent.score {
                    secondAccent = (accentScore, candidate)
                }
            }
        }

        return ArtworkPalette(
            accent: bestAccent.color,
            secondaryAccent: secondAccent.color,
            meshColors: gridColors.count == 9 ? gridColors : ArtworkPalette.default.meshColors
        )
    }
}
