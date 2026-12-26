#if os(macOS)
import AppKit
import Testing
@testable import KresUI

@MainActor
@Suite("Drawing over the lock screen")
struct LockScreenTests {
    @Test("This macOS still has what the wallpaper needs")
    func callsExist() {
        #expect(LockScreenSpace.isAvailable)
    }

    @Test("A style that is not known any more becomes the usual one")
    func savedStyle() {
        #expect(LockScreenStyle(saved: "centered") == .centered)
        #expect(LockScreenStyle(saved: "gone") == .fullScreen)
        #expect(LockScreenStyle(saved: nil) == .fullScreen)
    }

    @Test("A window that is not on screen is not lifted")
    func windowOffScreen() {
        let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        #expect(!LockScreenSpace.raise(window))
    }
}
#endif
