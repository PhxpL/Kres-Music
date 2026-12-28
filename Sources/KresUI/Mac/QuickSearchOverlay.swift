#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// Borderless panel that can accept keyboard input even over full-screen apps without activating the main app.
private final class QuickSearchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class QuickSearchWindowController: NSObject, NSWindowDelegate {
    static let shared = QuickSearchWindowController()

    private var panel: QuickSearchPanel?
    private let model = QuickSearchModel()
    private weak var appState: AppState?
    private var keyMonitor: Any?

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    /// Registers an optional extra search provider (used by Subsonic/Navidrome).
    func setExtraSearchProvider(_ provider: (@Sendable (String) async -> [Track])?) {
        model.extraSearchProvider = provider
    }

    func toggle(appState: AppState) {
        if isVisible {
            hide()
        } else {
            show(appState: appState)
        }
    }

    func show(appState: AppState) {
        self.appState = appState
        model.reset()
        model.tracks = Array(appState.engine.queue.prefix(6))

        let panel = self.panel ?? makePanel(appState: appState)
        self.panel = panel
        positionOnActiveScreen(panel)

        // Make key without activating the main app so full-screen Spaces stay untouched.
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    func hide() {
        removeKeyMonitor()
        panel?.orderOut(nil)
        model.reset()
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    private func makePanel(appState: AppState) -> QuickSearchPanel {
        let contentView = QuickSearchRootView(
            model: model,
            onPlay: { [weak self] track in self?.playAndClose(track) },
            onPlayNext: { [weak self] track in self?.queueNextAndClose(track) },
            onDismiss: { [weak self] in self?.hide() }
        )
        .environment(appState)
        .preferredColorScheme(.dark)

        let panel = QuickSearchPanel(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 420),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.delegate = self
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isMovableByWindowBackground = true
        panel.contentView = NSHostingView(rootView: contentView)
        return panel
    }

    private func positionOnActiveScreen(_ panel: NSPanel) {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let width: CGFloat = 580
        let height: CGFloat = 420
        let x = frame.midX - width / 2
        let y = frame.maxY - height - min(140, frame.height * 0.14)
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }

    private func playAndClose(_ track: Track) {
        guard let appState else { return }
        appState.engine.play(track: track)
        hide()
    }

    private func queueNextAndClose(_ track: Track) {
        guard let appState else { return }
        appState.playNext(track)
        hide()
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            switch event.keyCode {
            case 53: // Escape
                self.hide()
                return nil
            case 126: // Up arrow
                self.model.moveSelection(delta: -1)
                return nil
            case 125: // Down arrow
                self.model.moveSelection(delta: 1)
                return nil
            case 36, 76: // Return / Enter
                if let track = self.model.selectedTrack {
                    if event.modifierFlags.contains(.shift) {
                        self.queueNextAndClose(track)
                    } else {
                        self.playAndClose(track)
                    }
                    return nil
                }
                return event
            default:
                // ⌘1..⌘5 quick play
                if event.modifierFlags.contains(.command),
                   let chars = event.charactersIgnoringModifiers,
                   let digit = Int(chars), (1...5).contains(digit),
                   self.model.tracks.indices.contains(digit - 1) {
                    self.playAndClose(self.model.tracks[digit - 1])
                    return nil
                }
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

private struct QuickSearchRootView: View {
    @Environment(AppState.self) private var appState
    @Bindable var model: QuickSearchModel
    let onPlay: (Track) -> Void
    let onPlayNext: (Track) -> Void
    let onDismiss: () -> Void

    var body: some View {
        QuickSearchContentView(
            model: model,
            onPlay: onPlay,
            onPlayNext: onPlayNext,
            onDismiss: onDismiss
        )
        .environment(\.rustGlassTintLevel, appState.glassTintLevel)
        .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
    }
}

private struct QuickSearchContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Bindable var model: QuickSearchModel
    @FocusState private var isSearchFocused: Bool

    let onPlay: (Track) -> Void
    let onPlayNext: (Track) -> Void
    let onDismiss: () -> Void

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        VStack(spacing: 0) {
            searchHeader

            if !model.tracks.isEmpty || model.isSearching || !model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Divider().overlay(Color.white.opacity(0.10))
                resultsBody
            }

            Divider().overlay(Color.white.opacity(0.08))
            footerBar
        }
        .frame(width: 564)
        .rustGlassMaterial(
            .regular,
            in: shape,
            tint: appState.palette.subtleGlassTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
    }

    private var searchHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.76))

            TextField(
                "Search any song to play…",
                text: Binding(
                    get: { model.query },
                    set: { model.updateQuery($0, appState: appState) }
                )
            )
            .textFieldStyle(.plain)
            .font(.kres(18, weight: .medium))
            .foregroundStyle(.white)
            .focused($isSearchFocused)

            if model.isSearching {
                ProgressView()
                    .controlSize(.small)
            } else if !model.query.isEmpty {
                Button {
                    model.updateQuery("", appState: appState)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.62))
                }
                .buttonStyle(.plain)
            }

            Button {
                onDismiss()
                AppState.surfaces?.toggleSongRecognition(appState: appState)
            } label: {
                Image(systemName: "shazam.logo.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.76))
            }
            .buttonStyle(.plain)
            .help("Recognize Song (⌃⌥⇧F)")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
    }

    private var resultsBody: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if model.tracks.isEmpty && !model.isSearching {
                        Text("No matching songs")
                            .font(.kres(13))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(maxWidth: .infinity, minHeight: 72)
                    } else {
                        ForEach(Array(model.tracks.enumerated()), id: \.element.id) { index, track in
                            resultRow(track: track, index: index, isSelected: index == model.selectedIndex)
                                .id(index)
                        }
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: 290)
            .onChange(of: model.selectedIndex) { _, newIndex in
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(newIndex, anchor: .center)
                }
            }
        }
    }

    private func resultRow(track: Track, index: Int, isSelected: Bool) -> some View {
        Button {
            onPlay(track)
        } label: {
            HStack(spacing: 12) {
                ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 40)
                    .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(track.title)
                            .font(.kres(13.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if track.isExplicit {
                            ExplicitBadge(style: .compact)
                        }
                    }
                    Text(track.artistDisplay)
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if track.isLocalFile {
                    sourceTag("Local")
                } else if track.isSubsonicTrack {
                    sourceTag("Server")
                }

                if let duration = track.durationSeconds {
                    Text(formatTimeDuration(duration))
                        .font(.kres(11.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.56))
                }

                if index < 5 {
                    Text("⌘\(index + 1)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(isSelected ? 0.82 : 0.36))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                isSelected ? Color.white.opacity(0.14) : Color.clear,
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                model.selectedIndex = index
            }
        }
    }

    private func sourceTag(_ title: String) -> some View {
        Text(title)
            .font(.kres(10, weight: .semibold))
            .foregroundStyle(.white.opacity(0.75))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.white.opacity(0.12), in: Capsule())
    }

    private var footerBar: some View {
        HStack(spacing: 14) {
            Label("Play", systemImage: "return")
            Label("Play Next", systemImage: "shift")
            Spacer()
            Text("Esc to close")
        }
        .font(.kres(11, weight: .medium))
        .foregroundStyle(.white.opacity(0.52))
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }
}
#endif
