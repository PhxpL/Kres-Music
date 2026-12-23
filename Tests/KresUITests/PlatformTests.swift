import SwiftUI
import Testing
@testable import KresUI

@Suite("Pictures and colours")
struct PlatformTests {
    @Test("Buttons in the cover's colour keep readable text")
    func buttonTextStaysReadable() {
        func text(on color: Color) -> Color {
            ArtworkPalette(accent: color, secondaryAccent: color, meshColors: []).onAccent
        }
        #expect(text(on: Color(red: 1, green: 0.95, blue: 0.6)) == .black.opacity(0.86))
        #expect(text(on: RushTheme.playingAccent) == .white)
        #expect(text(on: .black) == .white)
    }
}
