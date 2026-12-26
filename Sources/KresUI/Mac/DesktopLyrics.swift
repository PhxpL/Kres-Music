#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// The line being sung, floating over every other window.
@MainActor
final class DesktopLyricsWindow {
    static let shared = DesktopLyricsWindow()

    private static let size = NSSize(width: 860, height: 150)
    private var panel: NSPanel?

    func update(appState: AppState) {
        // Karaoke already fills the screen with the same line.
        guard appState.isDesktopLyricsVisible, !appState.isKaraokeActive else {
            // Closed rather than hidden, so nothing is drawn for a window nobody sees.
            panel?.contentView = nil
            panel?.close()
            panel = nil
            return
        }
        let panel = panel ?? makePanel(appState: appState)
        self.panel = panel
        panel.ignoresMouseEvents = appState.desktopLyricsIgnoreClicks
        panel.orderFrontRegardless()
    }

    private func makePanel(appState: AppState) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.size),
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
            panel.setFrameOrigin(NSPoint(x: screen.midX - Self.size.width / 2, y: screen.minY + 24))
        }
        // Puts it back where it was left, if that place still exists.
        panel.setFrameAutosaveName("KresDesktopLyrics")
        panel.setContentSize(Self.size)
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

    var body: some View {
        VStack(spacing: 8) {
            if let doc = appState.currentLyrics, doc.isSynced {
                lines(of: doc)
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
            Button("Let Clicks Through") { appState.desktopLyricsIgnoreClicks = true }
            Button("Hide Desktop Lyrics") { appState.isDesktopLyricsVisible = false }
        }
    }

    @ViewBuilder
    private func lines(of doc: LyricDocument) -> some View {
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
            Text(placeholderNote)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.62))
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
