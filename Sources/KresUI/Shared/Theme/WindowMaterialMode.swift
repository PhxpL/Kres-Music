import CoreGraphics
import Foundation
import SwiftUI

/// Window surface material modes using Apple-native macOS terminology.
///
/// - `solid`: Opaque window surface for maximum frame stability and lowest energy use.
/// - `chromeGlass`: Behind-window vibrancy on the sidebar and player bar chrome only,
///   keeping the scrolling content region completely opaque so WindowServer never
///   re-blends the feed over desktop wallpaper during high-refresh scrolling.
/// - `fullWindow`: Full translucent behind-window vibrancy across the entire window.
public enum WindowMaterialMode: String, CaseIterable, Identifiable, Sendable {
    case solid
    case chromeGlass
    case fullWindow

    public static let storageKey = "rush.windowMaterialMode"
    public static let smartAutoStorageKey = "rush.windowMaterialSmartAuto"
    public static let legacyTranslucentKey = "rush.translucentWindow"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .solid: "Solid"
        case .chromeGlass: "Chrome Glass"
        case .fullWindow: "Full Window"
        }
    }

    var name: LocalizedStringKey {
        switch self {
        case .solid: "Solid"
        case .chromeGlass: "Chrome Glass"
        case .fullWindow: "Full Window"
        }
    }

    var detailDescription: LocalizedStringKey {
        switch self {
        case .solid:
            "Opaque window surface for maximum smoothness and lowest battery usage."
        case .chromeGlass:
            "Vibrancy on the sidebar and player bar only; scrolling content stays opaque."
        case .fullWindow:
            "Translucent vibrancy behind the entire window."
        }
    }

    /// Loads the persisted mode, migrating cleanly from the legacy boolean toggle if absent.
    public static func loadInitial(from defaults: UserDefaults = .standard) -> WindowMaterialMode {
        if let raw = defaults.string(forKey: storageKey),
           let mode = WindowMaterialMode(rawValue: raw) {
            return mode
        }
        if let legacy = defaults.object(forKey: legacyTranslucentKey) as? Bool, !legacy {
            return .solid
        }
        return .chromeGlass
    }

    /// Resolves the active material mode after applying accessibility and Smart Auto policies.
    public func effectiveMode(
        reduceTransparency: Bool,
        batterySaver: Bool,
        isAppActive: Bool,
        smartAuto: Bool,
        isAvailable: Bool = true
    ) -> WindowMaterialMode {
        guard isAvailable, !reduceTransparency else { return .solid }
        guard smartAuto else { return self }
        if batterySaver { return .solid }
        if !isAppActive && self == .fullWindow {
            return .chromeGlass
        }
        return self
    }

    /// Whether the underlying `NSWindow` should be non-opaque so behind-window blur can show.
    public var requiresNonOpaqueWindow: Bool {
        self != .solid
    }

    /// Whether behind-window vibrancy spans the entire window including the scrolling feed.
    public var usesFullWindowBlur: Bool {
        self == .fullWindow
    }

    /// Whether behind-window vibrancy is scoped strictly to sidebar and player bar chrome.
    public var usesChromeOnlyBlur: Bool {
        self == .chromeGlass
    }

    /// Computes the readability veil opacity over behind-window blur from `backdropTransparency`.
    public static func darkVeilOpacity(for backdropTransparency: Double) -> Double {
        let seeThrough = min(max(backdropTransparency, 0.15), 0.85)
        return 0.72 - (seeThrough * 0.48)
    }

    /// Computes the ambient song-color wash strength from `backdropTransparency`.
    public static func ambientWashOpacity(for backdropTransparency: Double, hasTrack: Bool, reactiveEnabled: Bool) -> Double {
        guard hasTrack, reactiveEnabled else { return 0.0 }
        let seeThrough = min(max(backdropTransparency, 0.15), 0.85)
        return 0.56 - (seeThrough * 0.22)
    }
}

/// Bakes a song's `ArtworkPalette` into a tiny `32x32` RGBA `CGImage` texture once per
/// track/palette change so the GPU stretches it smoothly across the backdrop at virtually
/// zero CPU cost instead of re-rasterizing stacked SwiftUI gradients every frame.
public enum TinyAmbientMeshTexture {
    public static let dimension = 32
    private static let maxCacheEntries = 16
    private static let baseRed: Float = 11.0 / 255.0
    private static let baseGreen: Float = 11.0 / 255.0
    private static let baseBlue: Float = 13.0 / 255.0

    @MainActor private static var cache: [(palette: ArtworkPalette, image: CGImage)] = []

    /// Returns a cached `32x32` ambient mesh `CGImage` for `palette`.
    @MainActor
    public static func cachedImage(for palette: ArtworkPalette) -> CGImage? {
        if let index = cache.firstIndex(where: { $0.palette == palette }) {
            return cache[index].image
        }
        guard let built = makeCGImage(palette: palette) else { return nil }
        if cache.count >= maxCacheEntries {
            cache.removeFirst()
        }
        cache.append((palette, built))
        return built
    }

    /// Builds a `32x32` sRGB `CGImage` via smooth bilinear interpolation of the palette's 3x3 mesh grid
    /// with gentle corner glows from `accent` (top-left) and `secondaryAccent` (bottom-right).
    public static func makeCGImage(palette: ArtworkPalette) -> CGImage? {
        let size = dimension
        let env = EnvironmentValues()

        let fallbackMesh = ArtworkPalette.default.meshColors
        let sourceMesh = palette.meshColors.count >= 9 ? palette.meshColors : fallbackMesh
        let grid: [(r: Float, g: Float, b: Float)] = (0..<9).map { idx in
            let resolved = sourceMesh[idx].resolve(in: env)
            return (clamp01(resolved.red), clamp01(resolved.green), clamp01(resolved.blue))
        }

        let accentRGB = palette.accent.resolve(in: env)
        let secondaryRGB = palette.secondaryAccent.resolve(in: env)
        let aR = clamp01(accentRGB.red), aG = clamp01(accentRGB.green), aB = clamp01(accentRGB.blue)
        let sR = clamp01(secondaryRGB.red), sG = clamp01(secondaryRGB.green), sB = clamp01(secondaryRGB.blue)

        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        let denom = Float(size - 1)

        for y in 0..<size {
            let v = Float(y) / denom
            // Map v in [0, 1] onto 3x3 grid rows [0, 2]
            let gy = v * 2.0
            let row0 = min(Int(gy), 1)
            let row1 = row0 + 1
            let ty = gy - Float(row0)
            let sty = ty * ty * (3.0 - 2.0 * ty) // smoothstep

            for x in 0..<size {
                let u = Float(x) / denom
                let gx = u * 2.0
                let col0 = min(Int(gx), 1)
                let col1 = col0 + 1
                let tx = gx - Float(col0)
                let stx = tx * tx * (3.0 - 2.0 * tx)

                let c00 = grid[row0 * 3 + col0]
                let c10 = grid[row0 * 3 + col1]
                let c01 = grid[row1 * 3 + col0]
                let c11 = grid[row1 * 3 + col1]

                let topR = c00.r + (c10.r - c00.r) * stx
                let topG = c00.g + (c10.g - c00.g) * stx
                let topB = c00.b + (c10.b - c00.b) * stx

                let botR = c01.r + (c11.r - c01.r) * stx
                let botG = c01.g + (c11.g - c01.g) * stx
                let botB = c01.b + (c11.b - c01.b) * stx

                var r = topR + (botR - topR) * sty
                var g = topG + (botG - topG) * sty
                var b = topB + (botB - topB) * sty

                // Subtle top-left accent glow and bottom-right secondary accent glow
                let dTopLeft = sqrt(u * u + v * v)
                let glowA = max(0.0, 1.0 - dTopLeft * 0.95)
                let glowAWeight = glowA * glowA * 0.34

                let du = 1.0 - u
                let dv = 1.0 - v
                let dBottomRight = sqrt(du * du + dv * dv)
                let glowS = max(0.0, 1.0 - dBottomRight * 0.95)
                let glowSWeight = glowS * glowS * 0.28

                r = r * (1.0 - glowAWeight) + aR * glowAWeight
                g = g * (1.0 - glowAWeight) + aG * glowAWeight
                b = b * (1.0 - glowAWeight) + aB * glowAWeight

                r = r * (1.0 - glowSWeight) + sR * glowSWeight
                g = g * (1.0 - glowSWeight) + sG * glowSWeight
                b = b * (1.0 - glowSWeight) + sB * glowSWeight

                // Gently ground against RushTheme.baseBackground so contrast stays crisp
                r = baseRed * 0.22 + r * 0.78
                g = baseGreen * 0.22 + g * 0.78
                b = baseBlue * 0.22 + b * 0.78

                let offset = (y * size + x) * 4
                pixels[offset] = UInt8(clamp01(r) * 255.0 + 0.5)
                pixels[offset + 1] = UInt8(clamp01(g) * 255.0 + 0.5)
                pixels[offset + 2] = UInt8(clamp01(b) * 255.0 + 0.5)
                pixels[offset + 3] = 255
            }
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: size,
            height: size,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    @inline(__always)
    private static func clamp01(_ value: Float) -> Float {
        min(max(value.isFinite ? value : 0, 0), 1)
    }
}

/// GPU-stretched `32x32` ambient mesh view computed once per palette change.
struct TinyAmbientMeshView: View {
    let palette: ArtworkPalette

    var body: some View {
        if let cgImage = TinyAmbientMeshTexture.cachedImage(for: palette) {
            Image(decorative: cgImage, scale: 1)
                .resizable()
                .interpolation(.low)
                .ignoresSafeArea()
        } else {
            LinearGradient(
                colors: [palette.accent, palette.secondaryAccent],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        }
    }
}
