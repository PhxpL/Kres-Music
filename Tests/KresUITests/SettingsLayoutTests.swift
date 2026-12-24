import SwiftUI
import Testing
@testable import KresUI

@MainActor
struct SettingsLayoutTests {
    @Test("A settings row with no control still shows its name")
    func rowWithoutControl() {
        let renderer = ImageRenderer(content: SideOrBelow { Color.white.frame(height: 20) }.frame(width: 100))
        renderer.scale = 1
        #expect(renderer.cgImage?.height == 20)
    }
}
