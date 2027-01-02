import AVFoundation
import CoreGraphics
import SwiftUI

/// Rich song color palette extracted from album artwork for Now Playing gradients and Liquid Glass tinting.
public struct ArtworkPalette: Sendable, Equatable {
    public let accent: Color
    public let secondaryAccent: Color
    public let meshColors: [Color] // 9 colors for 3x3 MeshGradient
    /// White while it keeps 3:1 on the accent, else black. Some covers give a pale yellow.
    public let onAccent: Color
    /// The accent behind small text and icons. Under white it is darkened, in the same hue, until the
    /// text has a contrast of 4.5:1. Under black text the accent is bright enough as it is.
    public let accentFill: Color

    public init(accent: Color, secondaryAccent: Color, meshColors: [Color]) {
        self.accent = accent
        self.secondaryAccent = secondaryAccent
        self.meshColors = meshColors

        let rgb = accent.resolve(in: EnvironmentValues())
        let luminance = 0.2126 * rgb.linearRed + 0.7152 * rgb.linearGreen + 0.0722 * rgb.linearBlue
        let computedOnAccent: Color = 1.05 / (luminance + 0.05) >= 3 ? .white : .black.opacity(0.86)
        self.onAccent = computedOnAccent

        let brightest: Float = 1.05 / 4.6 - 0.05
        if computedOnAccent == .white, luminance > brightest {
            let share = brightest / luminance
            self.accentFill = Color(
                .sRGBLinear,
                red: Double(rgb.linearRed * share),
                green: Double(rgb.linearGreen * share),
                blue: Double(rgb.linearBlue * share)
            )
        } else {
            self.accentFill = accent
        }
    }

    public var glassTint: Color {
        accent.opacity(0.20)
    }

    static func luminance(of color: Color, environment: EnvironmentValues = EnvironmentValues()) -> Float {
        let rgb = color.resolve(in: environment)
        return 0.2126 * rgb.linearRed + 0.7152 * rgb.linearGreen + 0.0722 * rgb.linearBlue
    }

    /// Computes the WCAG relative contrast ratio between two colors (1.0 to 21.0).
    public static func contrastRatio(
        _ foreground: Color,
        _ background: Color,
        environment: EnvironmentValues = EnvironmentValues()
    ) -> Float {
        let l1 = luminance(of: foreground, environment: environment)
        let l2 = luminance(of: background, environment: environment)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// Nudges `foreground` toward white or black (whichever yields greater contrast on `background`)
    /// until the pair meets `minimumRatio`.
    public static func ensuringContrast(
        _ foreground: Color,
        on background: Color,
        minimumRatio: Float = 4.5,
        environment: EnvironmentValues = EnvironmentValues()
    ) -> Color {
        if contrastRatio(foreground, background, environment: environment) >= minimumRatio {
            return foreground
        }
        let bgLum = luminance(of: background, environment: environment)
        let target: Float = bgLum < 0.5 ? 1.0 : 0.0
        let fg = foreground.resolve(in: environment)

        var low: Float = 0.0
        var high: Float = 1.0
        for _ in 0..<12 {
            let mid = (low + high) * 0.5
            let candidate = Color(
                .sRGBLinear,
                red: Double(fg.linearRed + (target - fg.linearRed) * mid),
                green: Double(fg.linearGreen + (target - fg.linearGreen) * mid),
                blue: Double(fg.linearBlue + (target - fg.linearBlue) * mid),
                opacity: 1.0
            )
            if contrastRatio(candidate, background, environment: environment) >= minimumRatio {
                high = mid
            } else {
                low = mid
            }
        }
        return Color(
            .sRGBLinear,
            red: Double(fg.linearRed + (target - fg.linearRed) * high),
            green: Double(fg.linearGreen + (target - fg.linearGreen) * high),
            blue: Double(fg.linearBlue + (target - fg.linearBlue) * high),
            opacity: 1.0
        )
    }

    /// Returns a readable primary accent/text tone with at least 6:1 contrast on `background`.
    public func readablePrimary(on background: Color) -> Color {
        Self.ensuringContrast(accent, on: background, minimumRatio: 6.0)
    }

    /// Returns a readable secondary accent/text tone with at least 4.5:1 contrast on `background`.
    public func readableSecondary(on background: Color) -> Color {
        Self.ensuringContrast(secondaryAccent, on: background, minimumRatio: 4.5)
    }

    public var subtleGlassTint: Color {
        accent.opacity(0.13)
    }

    /// Perceptually interpolates `accent`, `secondaryAccent`, and `meshColors` toward `other`.
    func interpolated(
        to other: ArtworkPalette,
        t: Double,
        in space: MotionColorSpace = .oklch,
        environment: EnvironmentValues = EnvironmentValues()
    ) -> ArtworkPalette {
        guard !t.isNaN, t > 0 else { return self }
        if t >= 1 { return other }

        let count = min(meshColors.count, other.meshColors.count)
        let blendedMesh: [Color]
        if count == 0 {
            blendedMesh = other.meshColors
        } else {
            blendedMesh = (0..<count).map { index in
                Color.lerp(meshColors[index], other.meshColors[index], t: t, in: space, environment: environment)
            }
        }

        return ArtworkPalette(
            accent: Color.lerp(accent, other.accent, t: t, in: space, environment: environment),
            secondaryAccent: Color.lerp(secondaryAccent, other.secondaryAccent, t: t, in: space, environment: environment),
            meshColors: blendedMesh
        )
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

    private struct HSB {
        let hue: Double
        let saturation: Double
        let brightness: Double
    }

    private struct AccentCandidate {
        let score: Double
        let color: Color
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

        var bestAccent = AccentCandidate(score: 0, color: ArtworkPalette.default.accent)
        var secondAccent = AccentCandidate(score: 0, color: ArtworkPalette.default.secondaryAccent)

        for row in 0..<3 {
            for col in 0..<3 {
                let hsb = averageHSB(pixels: pixels, size: size, row: row, col: col)
                // Rich dark backdrop tones: vivid saturation, clamped brightness (0.10...0.38) so white text exceeds 4.5:1 contrast
                let boostedSat = min(0.95, max(0.32, hsb.saturation * 1.38 + 0.08))
                let rowDepthFactor = row == 2 ? 0.30 : (row == 0 ? 0.44 : 0.48)
                let darkBri = min(0.40, max(0.09, hsb.brightness * rowDepthFactor + 0.05))
                gridColors.append(Color(hue: hsb.hue, saturation: boostedSat, brightness: darkBri))

                let accentScore = hsb.saturation * (0.4 + hsb.brightness * 0.6)
                let candidate = Color(
                    hue: hsb.hue,
                    saturation: min(0.92, max(0.45, hsb.saturation * 1.25 + 0.15)),
                    brightness: min(0.92, max(0.68, hsb.brightness * 0.9 + 0.22))
                )
                if accentScore > bestAccent.score {
                    secondAccent = bestAccent
                    bestAccent = AccentCandidate(score: accentScore, color: candidate)
                } else if accentScore > secondAccent.score {
                    secondAccent = AccentCandidate(score: accentScore, color: candidate)
                }
            }
        }

        return ArtworkPalette(
            accent: bestAccent.color,
            secondaryAccent: secondAccent.color,
            meshColors: gridColors.count == 9 ? gridColors : ArtworkPalette.default.meshColors
        )
    }

    private static func averageHSB(pixels: [UInt8], size: Int, row: Int, col: Int) -> HSB {
        var rSum = 0.0, gSum = 0.0, bSum = 0.0
        for dy in 0..<4 {
            for dx in 0..<4 {
                let idx = ((row * 4 + dy) * size + (col * 4 + dx)) * 4
                rSum += Double(pixels[idx]) / 255.0
                gSum += Double(pixels[idx + 1]) / 255.0
                bSum += Double(pixels[idx + 2]) / 255.0
            }
        }
        return rgbToHSB(r: rSum / 16.0, g: gSum / 16.0, b: bSum / 16.0)
    }

    private static func rgbToHSB(r: Double, g: Double, b: Double) -> HSB {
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
        return HSB(hue: hue, saturation: saturation, brightness: brightness)
    }
}
