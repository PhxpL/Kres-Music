import SwiftUI

#if os(macOS)
import AppKit

typealias PlatformImage = NSImage
typealias PlatformFont = NSFont

extension PlatformImage {
    static func from(_ pixels: CGImage) -> PlatformImage {
        NSImage(cgImage: pixels, size: NSSize(width: pixels.width, height: pixels.height))
    }

    var pixels: CGImage? { cgImage(forProposedRect: nil, context: nil, hints: nil) }

    @MainActor static var appIcon: PlatformImage { NSApplication.shared.applicationIconImage }
}

extension Image {
    init(platformImage: PlatformImage) {
        self.init(nsImage: platformImage)
    }
}
#else
import UIKit

typealias PlatformImage = UIImage
typealias PlatformFont = UIFont

extension PlatformImage {
    static func from(_ pixels: CGImage) -> PlatformImage {
        UIImage(cgImage: pixels)
    }

    var pixels: CGImage? { cgImage }

    /// iOS does not hand out an app's own icon, so the app carries it as a plain picture too.
    @MainActor static var appIcon: PlatformImage { UIImage(named: "Logo") ?? UIImage() }
}

extension Image {
    init(platformImage: PlatformImage) {
        self.init(uiImage: platformImage)
    }
}
#endif
