import CoreGraphics

#if os(macOS)
import AppKit

@MainActor
enum Clipboard {
    static var text: String? { NSPasteboard.general.string(forType: .string) }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func copy(_ pixels: CGImage) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([PlatformImage.from(pixels)])
    }
}
#else
import UIKit

@MainActor
enum Clipboard {
    static var text: String? { UIPasteboard.general.string }

    static func copy(_ text: String) {
        UIPasteboard.general.string = text
    }

    static func copy(_ pixels: CGImage) {
        UIPasteboard.general.image = PlatformImage.from(pixels)
    }
}
#endif
