#if os(macOS)
import AppKit
import CoreGraphics
import RushCore
import SwiftUI

/// The line being sung, either floating over every other window (glass pill) or placed on the desktop
/// wallpaper underneath desktop icons and app windows. Fully customizable from Settings › Lyrics.
@MainActor
final class DesktopLyricsWindow {
    static let shared = DesktopLyricsWindow()

    private var panel: NSPanel?
    private var lastPreset: DesktopLyricsPositionPreset?
    private var lastOffset: Double?
    private var screenObserver: NSObjectProtocol?

    func update(appState: AppState) {
        installScreenObserverIfNeeded()
        appState.desktopLyricsSettings.onChange = { [weak appState] in
            guard let appState else { return }
            Self.shared.update(appState: appState)
        }

        // Karaoke already fills the screen with the same line.
        guard appState.isDesktopLyricsVisible, !appState.isKaraokeActive else {
            panel?.contentView = nil
            panel?.close()
            panel = nil
            return
        }

        let settings = appState.desktopLyricsSettings
        let panel = panel ?? makePanel(appState: appState)
        self.panel = panel

        let availableScreenWidth = (screenContaining(panel.frame) ?? NSScreen.main)?.visibleFrame.width ?? 1440
        let width = min(CGFloat(settings.maxWidth) + 60, max(360, availableScreenWidth - 24))
        let height: CGFloat = settings.placement == .wallpaper ? max(180, CGFloat(settings.fontSize) * 4.4) : max(144, CGFloat(settings.fontSize) * 3.8)
        let targetSize = NSSize(width: width, height: height)

        switch settings.placement {
        case .floatingGlass:
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            panel.ignoresMouseEvents = appState.desktopLyricsIgnoreClicks
            if abs(panel.frame.width - targetSize.width) > 1 || abs(panel.frame.height - targetSize.height) > 1 {
                panel.setContentSize(targetSize)
            }
            clampFrameInsideScreens(panel)
            panel.orderFrontRegardless()

        case .wallpaper:
            if settings.isRepositioningWallpaper {
                panel.level = .floating
                panel.ignoresMouseEvents = false
                panel.collectionBehavior = [.canJoinAllSpaces, .stationary]
            } else {
                // Strictly above wallpaper and strictly below desktop icons & all app windows.
                panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
                panel.ignoresMouseEvents = true
                panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            }

            if abs(panel.frame.width - targetSize.width) > 1 || abs(panel.frame.height - targetSize.height) > 1 {
                panel.setContentSize(targetSize)
            }

            if (lastPreset != settings.positionPreset || lastOffset != settings.verticalOffset), !settings.isRepositioningWallpaper {
                lastPreset = settings.positionPreset
                lastOffset = settings.verticalOffset
                applyWallpaperPreset(settings.positionPreset, offset: CGFloat(settings.verticalOffset), size: targetSize, to: panel)
            } else {
                clampFrameInsideScreens(panel)
            }
            panel.orderFrontRegardless()
        }
    }

    private func installScreenObserverIfNeeded() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, let panel = self.panel else { return }
                self.clampFrameInsideScreens(panel)
            }
        }
    }

    private func screenContaining(_ rect: NSRect) -> NSScreen? {
        let center = NSPoint(x: rect.midX, y: rect.midY)
        return NSScreen.screens.first(where: { NSMouseInRect(center, $0.frame, false) })
            ?? NSScreen.screens.first(where: { $0.frame.intersects(rect) })
    }

    private func clampFrameInsideScreens(_ panel: NSPanel) {
        guard let screen = screenContaining(panel.frame) ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        var frame = panel.frame
        if frame.width > visible.width - 16 {
            frame.size.width = max(320, visible.width - 16)
        }
        frame.origin.x = min(max(frame.origin.x, visible.minX + 8), max(visible.minX + 8, visible.maxX - frame.width - 8))
        frame.origin.y = min(max(frame.origin.y, visible.minY + 8), max(visible.minY + 8, visible.maxY - frame.height - 8))
        if abs(frame.origin.x - panel.frame.origin.x) > 0.5
            || abs(frame.origin.y - panel.frame.origin.y) > 0.5
            || abs(frame.width - panel.frame.width) > 0.5 {
            panel.setFrame(frame, display: true)
        }
    }

    private func applyWallpaperPreset(_ preset: DesktopLyricsPositionPreset, offset: CGFloat, size: NSSize, to panel: NSPanel) {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        let x = screen.midX - size.width / 2
        let y: CGFloat
        switch preset {
        case .bottom:
            y = screen.minY + offset
        case .center:
            y = screen.midY - size.height / 2
        case .top:
            y = screen.maxY - size.height - offset
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func makePanel(appState: AppState) -> NSPanel {
        let initialSize = NSSize(width: 920, height: 180)
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(
            rootView: DesktopLyricsView()
                .environment(appState)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
                .preferredColorScheme(.dark)
        )
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - initialSize.width / 2, y: screen.minY + 24))
        }
        panel.setFrameAutosaveName("KresDesktopLyrics")
        panel.setContentSize(initialSize)
        return panel
    }
}

private struct DesktopLyricsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @State private var activeIndex: Int?
    @State private var isHovering = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var settings: DesktopLyricsSettings { appState.desktopLyricsSettings }

    var body: some View {
        let shouldHide = settings.hideWhenPaused && !appState.engine.isPlaying && !settings.isRepositioningWallpaper
        Group {
            if !shouldHide {
                switch settings.placement {
                case .floatingGlass:
                    floatingBody
                case .wallpaper:
                    wallpaperBody
                }
            }
        }
        .opacity(settings.textOpacity)
    }

    // MARK: - Floating Glass Mode

    private var floatingBody: some View {
        VStack(alignment: settings.textAlignment.horizontalAlignment, spacing: 8) {
            if let doc = appState.currentLyrics, doc.isSynced {
                styledLines(of: doc, isWallpaper: false)
                    .trackingActiveLine(of: doc, appState: appState, index: $activeIndex)
            } else {
                placeholder
            }
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 16)
        .frame(maxWidth: CGFloat(settings.maxWidth))
        .rustGlassMaterial(
            .regular,
            in: RoundedRectangle(cornerRadius: 28, style: .continuous),
            tint: appState.palette.subtleGlassTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
        .overlay(alignment: .topTrailing) {
            if isHovering { closeButton }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .onHover { isHovering = $0 }
        .animation(lyricAnimation, value: activeIndex)
        .contextMenu {
            Button("Switch to Wallpaper Mode") { settings.placement = .wallpaper }
            Button("Let Clicks Through") { appState.desktopLyricsIgnoreClicks = true }
            Button("Hide Desktop Lyrics") { appState.isDesktopLyricsVisible = false }
        }
    }

    // MARK: - Wallpaper Mode (Behind Desktop Icons)

    private var wallpaperBody: some View {
        VStack(alignment: settings.textAlignment.horizontalAlignment, spacing: 10) {
            if settings.isRepositioningWallpaper {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                    Text("Drag to position on your wallpaper")
                    Button("Done") {
                        settings.isRepositioningWallpaper = false
                    }
                    .buttonStyle(.rushProminent)
                    .controlSize(.small)
                }
                .font(.kres(12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(.black.opacity(0.68), in: Capsule())
            }

            if let doc = appState.currentLyrics, doc.isSynced {
                styledLines(of: doc, isWallpaper: true)
                    .trackingActiveLine(of: doc, appState: appState, index: $activeIndex)
            } else {
                placeholder
            }
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 18)
        .frame(maxWidth: CGFloat(settings.maxWidth))
        .overlay {
            if settings.isRepositioningWallpaper {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .animation(lyricAnimation, value: activeIndex)
    }

    private var lyricAnimation: Animation? {
        if reduceMotion || settings.animationStyle == .instant { return nil }
        switch settings.animationStyle {
        case .fade: return .easeInOut(duration: 0.26)
        case .slideUp: return .spring(response: 0.40, dampingFraction: 0.82)
        case .scale: return .spring(response: 0.34, dampingFraction: 0.78)
        case .instant: return nil
        }
    }

    private var lyricTransition: AnyTransition {
        if reduceMotion || settings.animationStyle == .instant { return .identity }
        switch settings.animationStyle {
        case .fade:
            return .opacity
        case .slideUp:
            return .asymmetric(
                insertion: .opacity.combined(with: .offset(y: 14)),
                removal: .opacity.combined(with: .offset(y: -14))
            )
        case .scale:
            return .opacity.combined(with: .scale(scale: 0.94))
        case .instant:
            return .identity
        }
    }

    private var primaryColor: Color {
        switch settings.colorMode {
        case .white: return .white
        case .songColor: return appState.palette.accent
        case .warmGold: return Color(red: 1.0, green: 0.89, blue: 0.65)
        case .iceBlue: return Color(red: 0.76, green: 0.91, blue: 1.0)
        case .softMint: return Color(red: 0.72, green: 0.96, blue: 0.84)
        case .rose: return Color(red: 1.0, green: 0.76, blue: 0.84)
        }
    }

    @ViewBuilder
    private func styledLines(of doc: LyricDocument, isWallpaper: Bool) -> some View {
        let shadowRadius = settings.shadowStrength.radius
        let shadowOpacity = settings.shadowStrength.opacity
        let activeSize = CGFloat(isWallpaper ? settings.fontSize : min(settings.fontSize, 38))

        if let activeIndex, doc.lines.indices.contains(activeIndex) {
            if settings.wordByWordHighlight && settings.colorMode == .white && settings.fontDesign == .system {
                LiveLyricLine(
                    line: doc.lines[activeIndex],
                    engine: appState.engine,
                    offsetSeconds: appState.lyricsOffsetSeconds,
                    isPlaying: appState.engine.isPlaying,
                    fontSize: activeSize,
                    alignment: settings.textAlignment.horizontalAlignment,
                    reduceMotion: reduceMotion
                )
                .shadow(color: .black.opacity(shadowOpacity), radius: shadowRadius, y: 2)
                .id(activeIndex)
                .transition(lyricTransition)
            } else {
                Text(verbatim: doc.lines[activeIndex].text)
                    .font(.system(size: activeSize, weight: settings.fontWeight.swiftUIWeight, design: settings.fontDesign.swiftUIDesign))
                    .foregroundStyle(primaryColor)
                    .multilineTextAlignment(settings.textAlignment.swiftUITextAlignment)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(shadowOpacity), radius: shadowRadius, y: 2)
                    .id(activeIndex)
                    .transition(lyricTransition)
            }

            if let secondary = secondaryLineText(of: doc, activeIndex: activeIndex) {
                Text(verbatim: secondary)
                    .font(.system(size: max(13, activeSize * 0.54), weight: .semibold, design: settings.fontDesign.swiftUIDesign))
                    .foregroundStyle(primaryColor.opacity(0.62))
                    .multilineTextAlignment(settings.textAlignment.swiftUITextAlignment)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(shadowOpacity * 0.85), radius: shadowRadius * 0.7, y: 1)
            }
        }
    }

    private func secondaryLineText(of doc: LyricDocument, activeIndex: Int) -> String? {
        switch settings.secondLineMode {
        case .none:
            return nil
        case .nextLine:
            let next = activeIndex + 1
            guard doc.lines.indices.contains(next), doc.lines[next].alignment != .instrumental else { return nil }
            return doc.lines[next].text
        case .translation:
            let extras = appState.lyricExtras.lines(for: doc)
            guard extras.indices.contains(activeIndex) else { return nil }
            return extras[activeIndex].translation
        case .reading:
            let extras = appState.lyricExtras.lines(for: doc)
            guard extras.indices.contains(activeIndex) else { return nil }
            return extras[activeIndex].reading
        }
    }

    private var placeholder: some View {
        VStack(spacing: 4) {
            Text(verbatim: appState.engine.currentTrack?.title ?? "KresMusic")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .shadow(color: .black.opacity(0.5), radius: 4, y: 1)
            Text(placeholderNote)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.68))
                .shadow(color: .black.opacity(0.5), radius: 4, y: 1)
        }
    }

    private var placeholderNote: LocalizedStringKey {
        if appState.engine.currentTrack == nil { return "Play a song to see its lyrics here" }
        return appState.isLoadingLyrics ? "Fetching lyrics…" : "No timed lyrics for this song"
    }

    private var closeButton: some View {
        Button("Hide Desktop Lyrics", systemImage: "xmark") { appState.isDesktopLyricsVisible = false }
            .labelStyle(.iconOnly)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(.black.opacity(0.55), in: Circle())
            .buttonStyle(.plain)
            .padding(8)
    }
}
#endif
