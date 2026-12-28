#if os(macOS)
import CoreGraphics
import Testing
@testable import KresUI

@Suite("Notch Geometry & Width Calculator")
struct NotchGeometryTests {
    @Test("NotchScreenMetrics anchors flush to top on MacBook with notch")
    func notchDisplayFrame() {
        let metrics = NotchScreenMetrics(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 945),
            safeAreaTop: 37,
            auxLeftWidth: 650,
            auxRightWidth: 650
        )
        #expect(metrics.hasNotch == true)
        #expect(metrics.hardwareNotchWidth == 212)

        let rect = metrics.panelFrame(pillWidth: 380, pillHeight: 38)
        #expect(rect.maxY == 982) // flush with screen top
        #expect(rect.height == 75) // 38 + 37 safeAreaTop
        #expect(rect.midX == 756)
    }

    @Test("NotchScreenMetrics tucks cleanly under menu bar on external display without notch")
    func externalDisplayFrame() {
        let metrics = NotchScreenMetrics(
            frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1055),
            safeAreaTop: 0,
            auxLeftWidth: 0,
            auxRightWidth: 0
        )
        #expect(metrics.hasNotch == false)

        let rect = metrics.panelFrame(pillWidth: 360, pillHeight: 38)
        #expect(rect.maxY == 1053) // visibleFrame.maxY - 2
        #expect(rect.height == 38)
        #expect(rect.midX == 960)
    }

    @Test("NotchWidthCalculator computes stable fixed width per song")
    func fixedWidthCalculation() {
        // Empty lyrics -> compact width
        #expect(NotchWidthCalculator.fixedWidth(forLines: [], screenWidth: 1512) == NotchWidthCalculator.compactWidth)

        // Normal song lines -> bounded width ignoring single outlier
        let lines = Array(repeating: "Short lyric line", count: 10) + [String(repeating: "Very long outlier ", count: 12)]
        let width = NotchWidthCalculator.fixedWidth(
            forLines: lines,
            screenWidth: 1512,
            measure: { CGFloat($0.count) * 7.5 }
        )
        #expect(width >= NotchWidthCalculator.minLyricsWidth)
        #expect(width <= NotchWidthCalculator.maxLyricsWidth)
    }
}
#endif
