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
        let custom = appState.customization
        if custom.quickSearchShowQueueWhenEmpty {
            model.tracks = Array(appState.engine.queue.prefix(min(6, custom.quickSearchMaxResults)))
        }

        let panel = self.panel ?? makePanel(appState: appState)
        self.panel = panel
        positionOnActiveScreen(panel, placement: custom.quickSearchPlacement)

        panel.makeKeyAndOrderFront(nil)
        appState.isQuickSearchVisible = true
        installKeyMonitor()
    }

    func hide() {
        removeKeyMonitor()
        panel?.orderOut(nil)
        appState?.isQuickSearchVisible = false
        model.reset()
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    private func makePanel(appState: AppState) -> QuickSearchPanel {
        let contentView = QuickSearchRootView(
            model: model,
            onPrimaryAction: { [weak self] track in self?.performPrimaryAction(track) },
            onPlayNext: { [weak self] track in self?.queueNext(track) },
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

    private func positionOnActiveScreen(_ panel: NSPanel, placement: QuickSearchPlacement) {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let width: CGFloat = min(580, max(320, frame.width - 32))
        let height: CGFloat = min(420, max(260, frame.height - 32))
        let x = frame.midX - width / 2
        let y: CGFloat
        switch placement {
        case .topSpotlight:
            y = max(frame.minY + 16, frame.maxY - height - min(140, frame.height * 0.14))
        case .centerScreen:
            y = frame.midY - height / 2
        }
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }

    private func performPrimaryAction(_ track: Track) {
        guard let appState else { return }
        switch appState.customization.quickSearchDefaultAction {
        case .playNow:
            appState.engine.play(track: track)
        case .playNext:
            appState.playNext(track)
        case .addToQueue:
            appState.addToQueue(track)
        }
        if appState.customization.quickSearchAutoClose {
            hide()
        }
    }

    private func queueNext(_ track: Track) {
        guard let appState else { return }
        appState.playNext(track)
        if appState.customization.quickSearchAutoClose {
            hide()
        }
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
                        self.queueNext(track)
                    } else {
                        self.performPrimaryAction(track)
                    }
                    return nil
                }
                return event
            default:
                if event.modifierFlags.contains(.command),
                   let chars = event.charactersIgnoringModifiers,
                   let digit = Int(chars), (1...5).contains(digit),
                   self.model.tracks.indices.contains(digit - 1) {
                    self.performPrimaryAction(self.model.tracks[digit - 1])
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
    let onPrimaryAction: (Track) -> Void
    let onPlayNext: (Track) -> Void
    let onDismiss: () -> Void

    var body: some View {
        QuickSearchContentView(
            model: model,
            onPrimaryAction: onPrimaryAction,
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

    let onPrimaryAction: (Track) -> Void
    let onPlayNext: (Track) -> Void
    let onDismiss: () -> Void

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var custom: FeatureCustomizationStore { appState.customization }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        VStack(spacing: 0) {
            searchHeader

            if !model.tracks.isEmpty || model.isSearching || !model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                RushHairline()
                resultsBody
            }

            RushHairline()
            footerBar
        }
        .frame(maxWidth: 564)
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
                .foregroundStyle(.white.opacity(0.78))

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
                        .foregroundStyle(.white.opacity(0.65))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
            }

            Button {
                onDismiss()
                AppState.surfaces?.toggleSongRecognition(appState: appState)
            } label: {
                Image(systemName: "shazam.logo.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Recognize Song")
            .accessibilityLabel("Recognize Song")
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
                            .foregroundStyle(.white.opacity(0.62))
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
            onPrimaryAction(track)
        } label: {
            HStack(spacing: 12) {
                if custom.quickSearchShowArtwork {
                    ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 40)
                        .frame(width: 40, height: 40)
                }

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
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if custom.quickSearchShowSourceTags {
                    if track.isLocalFile {
                        sourceTag("Local")
                    } else if track.isSubsonicTrack {
                        sourceTag("Server")
                    }
                }

                if custom.quickSearchShowDuration, let duration = track.durationSeconds {
                    Text(formatTimeDuration(duration))
                        .font(.kres(11.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.62))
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
            .foregroundStyle(.white.opacity(0.78))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.white.opacity(0.12), in: Capsule())
    }

    private var footerBar: some View {
        HStack(spacing: 14) {
            Label(custom.quickSearchDefaultAction.label, systemImage: "return")
            Label("Play Next", systemImage: "shift")
            Spacer()
            Button("Close") { onDismiss() }
                .buttonStyle(.plain)
        }
        .font(.kres(11.5, weight: .medium))
        .foregroundStyle(.white.opacity(0.62))
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }
}
#endif
