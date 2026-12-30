import SwiftUI

#if os(macOS)
import AppKit
#endif

/// Loads the bundled monochrome KresMusic outline logo (`KresLogoWhite`, `KresLogoBlack`, `KresLogoTemplate`).
enum KresBrandLogoAssets {
    static let whiteName = "KresLogoWhite"
    static let blackName = "KresLogoBlack"
    static let templateName = "KresLogoTemplate"

    #if os(macOS)
    private static func loadNSImage(named name: String, isTemplate: Bool = false) -> NSImage? {
        let bundles = [Bundle.main, Bundle(for: BundleAnchor.self)]
        for bundle in bundles {
            if let url = bundle.url(forResource: name, withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                image.isTemplate = isTemplate
                return image
            }
        }
        return nil
    }

    static let whiteImage: NSImage? = loadNSImage(named: whiteName, isTemplate: false)
    static let blackImage: NSImage? = loadNSImage(named: blackName, isTemplate: false)
    static let menuBarIcon: NSImage? = menuBarImage(size: 18)

    /// Crisp 18pt template icon for macOS Menu Bar (adapts automatically to Light/Dark menu bar).
    static func menuBarImage(size: CGFloat = 18) -> NSImage? {
        guard let source = loadNSImage(named: templateName, isTemplate: true) else { return nil }
        let resized = NSImage(size: NSSize(width: size, height: size))
        resized.lockFocus()
        source.draw(
            in: NSRect(x: 0, y: 0, width: size, height: size),
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0
        )
        resized.unlockFocus()
        resized.isTemplate = true
        return resized
    }
    #endif
}

private final class BundleAnchor {}

struct KresBrandLogo: View {
    static let watermarkOpacity: Double = 0.30

    enum Size {
        static let menuBar: CGFloat = 18
        static let standard: CGFloat = 20
    }

    enum Variant {
        /// Adapts automatically to the current SwiftUI colorScheme (white on dark, black on light).
        case auto
        /// Always white outline (for dark surfaces, video overlays, share cards, notch).
        case white
        /// Always black outline (for light surfaces).
        case black
        /// Template rendering tinted by `.foregroundStyle(...)`.
        case template
    }

    var size: CGFloat = Size.standard
    var variant: Variant = .auto

    @Environment(\.colorScheme) private var colorScheme

    private var effectiveVariant: Variant {
        if variant == .auto {
            return colorScheme == .dark ? .white : .black
        }
        return variant
    }

    var body: some View {
        #if os(macOS)
        if let nsImage = resolvedImage {
            Image(nsImage: nsImage)
                .renderingMode(effectiveVariant == .template ? .template : .original)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            fallback
        }
        #else
        fallback
        #endif
    }

    #if os(macOS)
    private var resolvedImage: NSImage? {
        switch effectiveVariant {
        case .white: KresBrandLogoAssets.whiteImage ?? KresBrandLogoAssets.blackImage
        case .black, .template: KresBrandLogoAssets.blackImage ?? KresBrandLogoAssets.whiteImage
        case .auto: KresBrandLogoAssets.whiteImage
        }
    }
    #endif

    private var fallback: some View {
        Image(systemName: "play.fill")
            .font(.system(size: size * 0.62, weight: .bold))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
