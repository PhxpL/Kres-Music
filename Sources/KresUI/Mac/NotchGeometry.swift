#if os(macOS)
import AppKit
import CoreGraphics
import Foundation

/// Hardware-independent screen metrics extracted from `NSScreen` (safe area + auxiliary notch areas)
/// so the notch pill fits every MacBook notch and gracefully tucks under the menu bar on external displays.
struct NotchScreenMetrics: Equatable, Sendable {
    let frame: CGRect
    let visibleFrame: CGRect
    let safeAreaTop: CGFloat
    let auxLeftWidth: CGFloat
    let auxRightWidth: CGFloat

    var hasNotch: Bool {
        safeAreaTop > 0 && auxLeftWidth > 0 && auxRightWidth > 0
    }

    /// Physical notch width inferred from the system safe area; 0 on non-notch displays.
    var hardwareNotchWidth: CGFloat {
        guard hasNotch else { return 0 }
        return max(160, frame.width - auxLeftWidth - auxRightWidth)
    }

    /// Top inset below the physical camera housing (or 0 when tucked under a regular menu bar).
    var contentTopInset: CGFloat {
        hasNotch ? safeAreaTop : 0
    }

    /// Computes the window frame in AppKit screen coordinates (origin at bottom-left).
    func panelFrame(pillWidth: CGFloat, pillHeight: CGFloat) -> CGRect {
        let clampedWidth = min(max(pillWidth, hasNotch ? hardwareNotchWidth + 24 : 240), frame.width - 48)
        let x = frame.midX - clampedWidth / 2
        if hasNotch {
            // Flush with the top edge of the display so the black pill merges seamlessly with the camera housing.
            let totalHeight = pillHeight + safeAreaTop
            return CGRect(x: x, y: frame.maxY - totalHeight, width: clampedWidth, height: totalHeight)
        } else {
            // Centered directly under the menu bar on displays without a notch.
            let menuBarBottom = visibleFrame.maxY
            return CGRect(x: x, y: menuBarBottom - pillHeight - 2, width: clampedWidth, height: pillHeight)
        }
    }

    @MainActor
    static func from(_ screen: NSScreen) -> NotchScreenMetrics {
        NotchScreenMetrics(
            frame: screen.frame,
            visibleFrame: screen.visibleFrame,
            safeAreaTop: screen.safeAreaInsets.top,
            auxLeftWidth: screen.auxiliaryTopLeftArea?.width ?? 0,
            auxRightWidth: screen.auxiliaryTopRightArea?.width ?? 0
        )
    }
}

/// Computes a single stable pill width per song from its lyric lines so the notch never jitters
/// or resizes horizontally between lines while reading.
enum NotchWidthCalculator {
    static let compactWidth: CGFloat = 290
    static let minLyricsWidth: CGFloat = 330
    static let maxLyricsWidth: CGFloat = 540
    /// Horizontal chrome for artwork + 3-bar equalizer + padding.
    static let horizontalChrome: CGFloat = 92

    /// Returns a fixed pill width for a song based on the 85th-percentile measured line width.
    static func fixedWidth(
        forLines lines: [String],
        screenWidth: CGFloat,
        fontSize: CGFloat = 13.5,
        measure: ((String) -> CGFloat)? = nil
    ) -> CGFloat {
        let nonEmpty = lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else { return compactWidth }

        let widths: [CGFloat]
        if let measure {
            widths = nonEmpty.map(measure).sorted()
        } else {
            let font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
            let attrs: [NSAttributedString.Key: Any] = [.font: font]
            widths = nonEmpty.map { ($0 as NSString).size(withAttributes: attrs).width }.sorted()
        }

        // Use 85th percentile so a single ultra-long chorus line doesn't blow up the whole pill.
        let idx = min(widths.count - 1, Int(Double(widths.count - 1) * 0.85))
        let target = ceil(widths[idx]) + horizontalChrome
        let screenCap = max(minLyricsWidth, min(maxLyricsWidth, screenWidth - 140))
        return min(max(target, minLyricsWidth), screenCap)
    }
}
#endif
