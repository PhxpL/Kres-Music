#if os(macOS)
import AppKit
import CoreGraphics
import RushCore
import SwiftUI

/// The line being sung, either floating over every other window (glass pill) or placed on the desktop
/// wallpaper underneath desktop icons and app windows.
@MainActor
final class DesktopLyricsWindow {
    static let shared = DesktopLyricsWindow()

    private static let floatingSize = NSSize(width: 860, height: 150)
    private static let wallpaperSize = NSSize(width: 980, height: 220)
    private var panel: NSPanel?
    private var lastPreset: DesktopLyricsPositionPreset?

    func update(appState: AppState) {
        appState.desktopLyricsSettings.onChange = { [weak appState] in
            guard let appState else { return }
            Self.shared.update(appState: appState)
        }

        // Karaoke already fills the screen with the same line.
        guard appState.isDesktopLyricsVisible, !appState.isKaraokeActive else {
            // Closed rather than hidden, so nothing is drawn for a window nobody sees.
            panel?.contentView = nil
            panel?.close()
            panel = nil
            return
        }

        let settings = appState.desktopLyricsSettings
        let panel = panel ?? makePanel(appState: appState)
        self.panel = panel

        switch settings.placement {
        case .floatingGlass:
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            panel.ignoresMouseEvents = appState.desktopLyricsIgnoreClicks
            if abs(panel.frame.width - Self.floatingSize.width) > 1 || abs(panel.frame.height - Self.floatingSize.height) > 1 {
                panel.setContentSize(Self.floatingSize)
            }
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

            if abs(panel.frame.width - Self.wallpaperSize.width) > 1 || abs(panel.frame.height - Self.wallpaperSize.height) > 1 {
                panel.setContentSize(Self.wallpaperSize)
            }

            if lastPreset != settings.positionPreset, !settings.isRepositioningWallpaper {
                lastPreset = settings.positionPreset
                applyWallpaperPreset(settings.positionPreset, to: panel)
            }
            panel.orderFrontRegardless()
        }
    }

    private func applyWallpaperPreset(_ preset: DesktopLyricsPositionPreset, to panel: NSPanel) {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        let x = screen.midX - Self.wallpaperSize.width / 2
        let y: CGFloat
        switch preset {
        case .bottom:
            y = screen.minY + 48
        case .center:
            y = screen.midY - Self.wallpaperSize.height / 2
        case .top:
            y = screen.maxY - Self.wallpaperSize.height - 56
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func makePanel(appState: AppState) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.floatingSize),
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
            panel.setFrameOrigin(NSPoint(x: screen.midX - Self.floatingSize.width / 2, y: screen.minY + 24))
        }
        panel.setFrameAutosaveName("KresDesktopLyrics")
        panel.setContentSize(Self.floatingSize)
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
        switch settings.placement {
        case .floatingGlass:
            floatingBody
        case .wallpaper:
            wallpaperBody
        }
    }

    // MARK: - Floating Glass Mode (Original)

    private var floatingBody: some View {
        VStack(spacing: 8) {
            if let doc = appState.currentLyrics, doc.isSynced {
                floatingLines(of: doc)
                    .trackingActiveLine(of: doc, appState: appState, index: $activeIndex)
            } else {
                placeholder
            }
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 16)
        .frame(maxWidth: 800)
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
        .animation(RushMotion.ui(reduceMotion: reduceMotion), value: activeIndex)
        .contextMenu {
            Button("Switch to Wallpaper Mode") { settings.placement = .wallpaper }
            Button("Let Clicks Through") { appState.desktopLyricsIgnoreClicks = true }
            Button("Hide Desktop Lyrics") { appState.isDesktopLyricsVisible = false }
        }
    }

    // MARK: - Wallpaper Mode (Behind Desktop Icons)

    private var wallpaperBody: some View {
        VStack(spacing: 10) {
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
                wallpaperLines(of: doc)
                    .trackingActiveLine(of: doc, appState: appState, index: $activeIndex)
            } else {
                placeholder
            }
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 18)
        .frame(maxWidth: 920)
        .overlay {
            if settings.isRepositioningWallpaper {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .animation(wallpaperAnimation, value: activeIndex)
    }

    private var wallpaperAnimation: Animation {
        if reduceMotion { return .easeOut(duration: 0.16) }
        switch settings.animationStyle {
        case .fade: return .easeInOut(duration: 0.28)
        case .slideUp: return .spring(response: 0.42, dampingFraction: 0.82)
        case .scale: return .spring(response: 0.36, dampingFraction: 0.78)
        }
    }

    private var wallpaperTransition: AnyTransition {
        if reduceMotion { return .opacity }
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
        }
    }

    private var wallpaperPrimaryColor: Color {
        switch settings.colorMode {
        case .white: return .white
        case .songColor: return appState.palette.accent
        case .warmGold: return Color(red: 1.0, green: 0.89, blue: 0.65)
        case .iceBlue: return Color(red: 0.76, green: 0.91, blue: 1.0)
        }
    }

    @ViewBuilder
    private func wallpaperLines(of doc: LyricDocument) -> some View {
        let next = (activeIndex.map { $0 + 1 } ?? 0)
        if let activeIndex, doc.lines.indices.contains(activeIndex) {
            Text(verbatim: doc.lines[activeIndex].text)
                .font(.system(size: settings.fontSize, weight: .bold, design: settings.fontDesign.swiftUIDesign))
                .foregroundStyle(wallpaperPrimaryColor)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .shadow(color: .black.opacity(0.62), radius: 10, y: 3)
                .id(activeIndex)
                .transition(wallpaperTransition)
        }
        if doc.lines.indices.contains(next), doc.lines[next].alignment != .instrumental {
            Text(verbatim: doc.lines[next].text)
                .font(.system(size: max(14, settings.fontSize * 0.56), weight: .semibold, design: settings.fontDesign.swiftUIDesign))
                .foregroundStyle(wallpaperPrimaryColor.opacity(0.58))
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .shadow(color: .black.opacity(0.55), radius: 6, y: 2)
        }
    }

    @ViewBuilder
    private func floatingLines(of doc: LyricDocument) -> some View {
        let next = (activeIndex.map { $0 + 1 } ?? 0)
        if let activeIndex, doc.lines.indices.contains(activeIndex) {
            LiveLyricLine(
                line: doc.lines[activeIndex],
                engine: appState.engine,
                offsetSeconds: appState.lyricsOffsetSeconds,
                isPlaying: appState.engine.isPlaying,
                fontSize: 28,
                alignment: .center,
                reduceMotion: reduceMotion
            )
            .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
            .id(activeIndex)
            .transition(.opacity)
        }
        if doc.lines.indices.contains(next), doc.lines[next].alignment != .instrumental {
            Text(verbatim: doc.lines[next].text)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(1)
                .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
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
