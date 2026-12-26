import AVFoundation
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

    /// White while it keeps 3:1 on the accent, else black. Some covers give a pale yellow.
    public var onAccent: Color {
        1.05 / (Self.luminance(of: accent) + 0.05) >= 3 ? .white : .black.opacity(0.86)
    }

    /// The accent behind small text and icons. Under white it is darkened, in the same hue, until the
    /// text has a contrast of 4.5:1. Under black text the accent is bright enough as it is.
    public var accentFill: Color {
        let brightest: Float = 1.05 / 4.6 - 0.05
        let luminance = Self.luminance(of: accent)
        guard onAccent == .white, luminance > brightest else { return accent }
        let rgb = accent.resolve(in: EnvironmentValues())
        let share = brightest / luminance
        return Color(
            .sRGBLinear,
            red: Double(rgb.linearRed * share), green: Double(rgb.linearGreen * share), blue: Double(rgb.linearBlue * share)
        )
    }

    static func luminance(of color: Color) -> Float {
        let rgb = color.resolve(in: EnvironmentValues())
        return 0.2126 * rgb.linearRed + 0.7152 * rgb.linearGreen + 0.0722 * rgb.linearBlue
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
    private var cacheOrder: [URL] = []
    private let maxCacheEntries = 256
    private var loopCache: [URL: [[Color]]] = [:]
    private var loopCacheOrder: [URL] = []
    private let maxLoopCacheEntries = 32

    public func palette(for url: URL?) async -> ArtworkPalette {
        guard let url else { return .default }
        if let cached = cache[url] { return cached }

        guard let image = await ImageCache.shared.image(for: url, maxPixelSize: 128),
              let cgImage = image.pixels else {
            return .default
        }

        let extracted = Self.extractPalette(from: cgImage)
        if cache[url] == nil {
            if cacheOrder.count >= maxCacheEntries {
                let evicted = cacheOrder.removeFirst()
                cache.removeValue(forKey: evicted)
            }
            cacheOrder.append(url)
        }
        cache[url] = extracted
        return extracted
    }

    /// Background colors for moments spread evenly over a moving cover. They are found once, from
    /// small frames, so that nothing has to read the video again while it plays.
    public func meshColors(ofLoop file: URL, perSecond: Double = 4) async -> [[Color]] {
        if let cached = loopCache[file] { return cached }
        let asset = AVURLAsset(url: file)
        guard let length = try? await asset.load(.duration).seconds, length > 0 else { return [] }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 64, height: 64)
        // Left loose, the generator hands back the nearest key frame, which can be seconds away.
        let slack = CMTime(seconds: 0.5 / perSecond, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = slack
        generator.requestedTimeToleranceAfter = slack
        let moments = max(1, min(160, Int((length * perSecond).rounded())))
        let times = (0..<moments).map { CMTime(seconds: length * Double($0) / Double(moments), preferredTimescale: 600) }
        var found: [[Color]] = []
        for await result in generator.images(for: times) {
            guard let frame = try? result.image else { return [] }
            found.append(Self.extractPalette(from: frame).meshColors)
        }
        if !found.isEmpty {
            if loopCache[file] == nil {
                if loopCacheOrder.count >= maxLoopCacheEntries {
                    let evicted = loopCacheOrder.removeFirst()
                    loopCache.removeValue(forKey: evicted)
                }
                loopCacheOrder.append(file)
            }
            loopCache[file] = found
        }
        return found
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
                let (h, s, br) = Self.rgbToHSB(r: r, g: g, b: b)

                // Rich dark backdrop tones: vivid saturation, clamped brightness (0.10...0.38) so white text exceeds 4.5:1 contrast
                let boostedSat = min(0.95, max(0.32, s * 1.38 + 0.08))
                let rowDepthFactor = row == 2 ? 0.30 : (row == 0 ? 0.44 : 0.48)
                let darkBri = min(0.40, max(0.09, br * rowDepthFactor + 0.05))
                gridColors.append(Color(hue: h, saturation: boostedSat, brightness: darkBri))

                let accentScore = s * (0.4 + br * 0.6)
                let candidate = Color(
                    hue: h,
                    saturation: min(0.92, max(0.45, s * 1.25 + 0.15)),
                    brightness: min(0.92, max(0.68, br * 0.9 + 0.22))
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

    private static func rgbToHSB(r: Double, g: Double, b: Double) -> (h: Double, s: Double, b: Double) {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        let brightness = maxC
        let saturation = maxC > 0.0001 ? (delta / maxC) : 0.0
        var hue = 0.0
        if delta > 0.0001 {
            if maxC == r {
                hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
            } else if maxC == g {
                hue = ((b - r) / delta) + 2.0
            } else {
                hue = ((r - g) / delta) + 4.0
            }
            hue /= 6.0
            if hue < 0 { hue += 1.0 }
        }
        return (hue, saturation, brightness)
    }
}
