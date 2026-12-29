#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// Borderless Spotlight-style panel that accepts keyboard input over full-screen apps
/// and unifies Quick Search + ShazamKit Song Recognition in one Liquid Glass capsule.
private final class QuickSearchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class QuickSearchWindowController: NSObject, NSWindowDelegate {
    static let shared = QuickSearchWindowController()

    private var panel: QuickSearchPanel?
    private let model = QuickSearchModel()
    private let recognizer = SongRecognizer()
    private weak var appState: AppState?
    private var keyMonitor: Any?
    private var wasPlayingBeforeListen = false

    var isVisible: Bool { panel?.isVisible ?? false }

    var isListening: Bool {
        if case .listening = recognizer.status { return true }
        return false
    }

    func setExtraSearchProvider(_ provider: (@Sendable (String) async -> [Track])?) {
        model.extraSearchProvider = provider
    }

    func toggle(appState: AppState) {
        if isVisible { hide() } else { show(appState: appState) }
    }

    func toggleListening(appState: AppState) {
        if isVisible && isListening {
            stopListening(resumePreviousPlayback: true)
        } else if isVisible {
            startListening()
        } else {
            show(appState: appState, startRecognition: true)
        }
    }

    func show(appState: AppState, startRecognition: Bool = false) {
        self.appState = appState
        model.reset()
        recognizer.reset()
        let custom = appState.customization
        if !startRecognition && custom.quickSearchShowQueueWhenEmpty {
            model.tracks = Array(appState.engine.queue.prefix(min(6, custom.quickSearchMaxResults)))
        }

        let panel = self.panel ?? makePanel(appState: appState)
        self.panel = panel
        positionOnActiveScreen(panel, placement: custom.quickSearchPlacement)

        panel.makeKeyAndOrderFront(nil)
        appState.isQuickSearchVisible = true
        installKeyMonitor()

        if startRecognition { startListening() }
    }

    func startListening() {
        guard let appState else { return }
        let custom = appState.customization
        model.updateQuery("", appState: appState)
        model.tracks = []

        if custom.recognitionPauseMusic && appState.engine.isPlaying {
            wasPlayingBeforeListen = true
            appState.engine.togglePlayPause()
        } else {
            wasPlayingBeforeListen = false
        }

        appState.isSongRecognitionVisible = true
        recognizer.startListening(timeoutSeconds: custom.recognitionTimeoutSeconds)
    }

    func stopListening(resumePreviousPlayback: Bool = false) {
        recognizer.stopListening()
        appState?.isSongRecognitionVisible = false

        let shouldResume = resumePreviousPlayback
            && wasPlayingBeforeListen
            && (appState?.customization.recognitionResumeOnNoMatch ?? true)
        if shouldResume, let appState, !appState.engine.isPlaying {
            appState.engine.togglePlayPause()
        }
        wasPlayingBeforeListen = false
    }

    func clearRecognition(resumePreviousPlayback: Bool = false) {
        stopListening(resumePreviousPlayback: resumePreviousPlayback)
        recognizer.reset()
    }

    func hide(resumePreviousPlayback: Bool = true) {
        removeKeyMonitor()
        stopListening(resumePreviousPlayback: resumePreviousPlayback)
        recognizer.reset()
        panel?.orderOut(nil)
        appState?.isQuickSearchVisible = false
        appState?.isSongRecognitionVisible = false
        model.reset()
    }

    func windowDidResignKey(_ notification: Notification) {
        if isListening { return }
        if case .matched = recognizer.status { return }
        hide()
    }

    private func makePanel(appState: AppState) -> QuickSearchPanel {
        let actions = QuickSearchActions(
            onPrimaryAction: { [weak self] in self?.performPrimaryAction($0) },
            onPlayNext: { [weak self] in self?.queueNext($0) },
            onToggleListen: { [weak self] in
                guard let self else { return }
                if self.isListening { self.stopListening(resumePreviousPlayback: true) } else { self.startListening() }
            },
            onRetryListen: { [weak self] in self?.startListening() },
            onClearRecognition: { [weak self] in self?.clearRecognition(resumePreviousPlayback: $0) },
            onDismiss: { [weak self] in self?.hide(resumePreviousPlayback: $0) }
        )
        let contentView = QuickSearchRootView(model: model, recognizer: recognizer, actions: actions)
            .environment(appState)
            .preferredColorScheme(.dark)

        let panel = QuickSearchPanel(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 460),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.delegate = self
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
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
        let width: CGFloat = min(600, max(340, frame.width - 32))
        let height: CGFloat = min(460, max(220, frame.height - 32))
        let x = frame.midX - width / 2
        let y: CGFloat = switch placement {
        case .topSpotlight: max(frame.minY + 16, frame.maxY - height - min(130, frame.height * 0.14))
        case .centerScreen: frame.midY - height / 2
        }
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }

    private func performPrimaryAction(_ track: Track) {
        guard let appState else { return }
        switch appState.customization.quickSearchDefaultAction {
        case .playNow: appState.engine.play(track: track)
        case .playNext: appState.playNext(track)
        case .addToQueue: appState.addToQueue(track)
        }
        if appState.customization.quickSearchAutoClose { hide(resumePreviousPlayback: false) }
    }

    private func queueNext(_ track: Track) {
        guard let appState else { return }
        appState.playNext(track)
        if appState.customization.quickSearchAutoClose { hide(resumePreviousPlayback: false) }
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            return self.handleKeyEvent(event)
        }
    }

    private func handleKeyEvent(_ event: NSEvent) -> NSEvent? {
        switch event.keyCode {
        case 53:
            if isListening { stopListening(resumePreviousPlayback: true) } else { hide(resumePreviousPlayback: true) }
            return nil
        case 126:
            model.moveSelection(delta: -1)
            return nil
        case 125:
            model.moveSelection(delta: 1)
            return nil
        case 36, 76:
            guard let track = model.selectedTrack else { return event }
            if event.modifierFlags.contains(.shift) { queueNext(track) } else { performPrimaryAction(track) }
            return nil
        default:
            if event.modifierFlags.contains(.command),
               let chars = event.charactersIgnoringModifiers,
               let digit = Int(chars), (1...5).contains(digit),
               model.tracks.indices.contains(digit - 1) {
                performPrimaryAction(model.tracks[digit - 1])
                return nil
            }
            return event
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
    @Bindable var recognizer: SongRecognizer
    let actions: QuickSearchActions

    var body: some View {
        QuickSearchContentView(model: model, recognizer: recognizer, actions: actions)
            .environment(\.rustGlassTintLevel, appState.glassTintLevel)
            .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
    }
}

private struct QuickSearchContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Bindable var model: QuickSearchModel
    @Bindable var recognizer: SongRecognizer
    @FocusState private var isSearchFocused: Bool

    let actions: QuickSearchActions

    @State private var resolvedTrack: Track?
    @State private var isResolvingTrack = false
    @State private var resolveTask: Task<Void, Never>?
    @State private var searchMorphed = false
    @State private var nowPlayingMorphed = false

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var custom: FeatureCustomizationStore { appState.customization }

    private var isListening: Bool {
        if case .listening = recognizer.status { return true }
        return false
    }

    private var hasRecognitionCard: Bool {
        switch recognizer.status {
        case .matched, .noMatch, .failed: true
        case .idle, .listening: false
        }
    }

    private var hasSearchDrawer: Bool {
        !isListening && !hasRecognitionCard && (
            !model.tracks.isEmpty
                || model.isSearching
                || !model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
    }

    private var isExpanded: Bool { hasSearchDrawer || hasRecognitionCard }
    private var drawerAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.34, dampingFraction: 0.84)
    }
    private var stateAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.32, dampingFraction: 0.82)
    }

    var body: some View {
        let cornerRadius: CGFloat = isExpanded ? 26 : 32
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        VStack(spacing: 10) {
            spotlightCard(shape: shape)

            if !isExpanded, let track = appState.engine.currentTrack {
                QuickSearchNowPlayingBar(
                    track: track,
                    morphed: nowPlayingMorphed,
                    reduceTransparency: reduceTransparency,
                    onDismiss: dismissPanel
                )
                .frame(maxWidth: nowPlayingMorphed ? 568 : 60)
                .scaleEffect(nowPlayingMorphed ? 1.0 : 0.78)
                .opacity(nowPlayingMorphed ? 1.0 : 0.0)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(drawerAnimation, value: isExpanded)
        .animation(stateAnimation, value: isListening)
        .animation(stateAnimation, value: appState.engine.currentTrack?.id)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear(perform: handleAppear)
        .onDisappear(perform: cancelResolveTask)
        .onChange(of: appState.isQuickSearchVisible) { _, visible in handleVisibilityChange(visible) }
        .onChange(of: recognizer.status) { _, newStatus in handleRecognitionStatusChange(newStatus) }
    }

    private func spotlightCard(shape: RoundedRectangle) -> some View {
        let tint = isListening ? appState.accent.opacity(0.14) : appState.palette.subtleGlassTint
        let strokeColor = isListening ? appState.accent.opacity(0.32) : Color.white.opacity(0.16)
        return VStack(spacing: 0) {
            QuickSearchSpotlightBar(
                model: model,
                recognizer: recognizer,
                isSearchFocused: $isSearchFocused,
                isListening: isListening,
                hasRecognitionCard: hasRecognitionCard,
                searchMorphed: searchMorphed,
                reduceMotion: reduceMotion,
                onToggleListen: { cancelResolveTask(); actions.onToggleListen() },
                onClearRecognition: clearRecognition
            )
            drawerSection
        }
        .frame(maxWidth: searchMorphed ? 568 : 64)
        .clipShape(shape)
        .rustGlassMaterial(.regular, in: shape, tint: tint, interactive: false, reduceTransparency: reduceTransparency, castsShadow: true)
        .overlay { shape.strokeBorder(strokeColor, lineWidth: RushTheme.hairlineWidth).allowsHitTesting(false) }
        .scaleEffect(searchMorphed ? 1.0 : 0.78)
        .opacity(searchMorphed ? 1.0 : 0.0)
    }

    @ViewBuilder
    private var drawerSection: some View {
        if hasRecognitionCard {
            RushHairline()
            QuickSearchRecognitionDrawer(
                status: recognizer.status,
                resolvedTrack: resolvedTrack,
                isResolvingTrack: isResolvingTrack,
                onRetryListen: { cancelResolveTask(); actions.onRetryListen() },
                onClearRecognition: clearRecognition,
                onDismiss: dismissPanel
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        } else if hasSearchDrawer {
            RushHairline()
            QuickSearchResultsDrawer(
                model: model,
                reduceMotion: reduceMotion,
                onPrimaryAction: actions.onPrimaryAction,
                onDismiss: dismissPanel
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private func handleAppear() {
        triggerOpenMorph()
        Task { @MainActor in
            if !isListening { isSearchFocused = true }
        }
    }

    private func handleVisibilityChange(_ visible: Bool) {
        if visible {
            triggerOpenMorph()
            Task { @MainActor in
                if !isListening { isSearchFocused = true }
            }
        } else {
            cancelResolveTask()
            searchMorphed = false
            nowPlayingMorphed = false
        }
    }

    private func handleRecognitionStatusChange(_ newStatus: SongRecognizer.Status) {
        switch newStatus {
        case .matched(let song):
            appState.isSongRecognitionVisible = false
            if custom.recognitionAutoCopy {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("\(song.title) — \(song.artist)", forType: .string)
            }
            resolveTrack(for: song)
        case .noMatch, .failed:
            cancelResolveTask()
            appState.isSongRecognitionVisible = false
            resolvedTrack = nil
        case .idle:
            cancelResolveTask()
            appState.isSongRecognitionVisible = false
            resolvedTrack = nil
            Task { @MainActor in isSearchFocused = true }
        case .listening:
            cancelResolveTask()
            appState.isSongRecognitionVisible = true
            isSearchFocused = false
            resolvedTrack = nil
        }
    }

    private func triggerOpenMorph() {
        if reduceMotion {
            searchMorphed = true
            nowPlayingMorphed = true
            return
        }
        searchMorphed = false
        nowPlayingMorphed = false
        Task { @MainActor in
            await Task.yield()
            guard appState.isQuickSearchVisible else { return }
            withAnimation(.spring(response: 0.44, dampingFraction: 0.74)) { searchMorphed = true }
            if !isListening {
                try? await Task.sleep(for: .milliseconds(80))
                guard appState.isQuickSearchVisible, !isListening else { return }
                isSearchFocused = true
            }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            guard appState.isQuickSearchVisible else { return }
            withAnimation(.spring(response: 0.46, dampingFraction: 0.76)) { nowPlayingMorphed = true }
        }
    }

    private func cancelResolveTask() {
        resolveTask?.cancel()
        resolveTask = nil
        isResolvingTrack = false
    }

    private func dismissPanel(_ resumePreviousPlayback: Bool) {
        cancelResolveTask()
        actions.onDismiss(resumePreviousPlayback)
    }

    private func clearRecognition(_ resumePreviousPlayback: Bool) {
        cancelResolveTask()
        actions.onClearRecognition(resumePreviousPlayback)
    }

    private func resolveTrack(for song: RecognizedSong) {
        cancelResolveTask()
        isResolvingTrack = true
        resolvedTrack = nil
        let query = song.searchQuery
        let scores = appState.songIndex.scores
        let matchBehavior = custom.recognitionOnMatch
        resolveTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    isResolvingTrack = false
                    resolveTask = nil
                }
            }
            do {
                let results = try await InnerTubeClient.shared.search(query: query, filter: .songs)
                guard !Task.isCancelled, appState.isQuickSearchVisible else { return }
                let ranked = SearchRanking.reordered(results.tracks, for: query, scores: scores)
                resolvedTrack = ranked.first
                guard let best = ranked.first else { return }
                switch matchBehavior {
                case .showCard: break
                case .autoPlay:
                    appState.engine.play(track: best)
                    dismissPanel(false)
                case .addToUpNext:
                    appState.playNext(best)
                    dismissPanel(false)
                }
            } catch {
                if !Task.isCancelled { resolvedTrack = nil }
            }
        }
    }
}
#endif
