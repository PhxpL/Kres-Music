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

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    var isListening: Bool {
        if case .listening = recognizer.status { return true }
        return false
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

        if startRecognition {
            startListening()
        }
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
        recognizer.startListening(
            timeoutSeconds: custom.recognitionTimeoutSeconds,
            auddToken: appState.auddApiToken
        )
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
        // Keep listening alive if the user switches tabs/apps to play the song being identified.
        if isListening { return }
        if case .matched = recognizer.status { return }
        hide()
    }

    private func makePanel(appState: AppState) -> QuickSearchPanel {
        let contentView = QuickSearchRootView(
            model: model,
            recognizer: recognizer,
            onPrimaryAction: { [weak self] track in self?.performPrimaryAction(track) },
            onPlayNext: { [weak self] track in self?.queueNext(track) },
            onToggleListen: { [weak self] in
                guard let self else { return }
                if self.isListening {
                    self.stopListening(resumePreviousPlayback: true)
                } else {
                    self.startListening()
                }
            },
            onRetryListen: { [weak self] in self?.startListening() },
            onClearRecognition: { [weak self] resume in self?.clearRecognition(resumePreviousPlayback: resume) },
            onDismiss: { [weak self] resume in self?.hide(resumePreviousPlayback: resume) }
        )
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
        let y: CGFloat
        switch placement {
        case .topSpotlight:
            y = max(frame.minY + 16, frame.maxY - height - min(130, frame.height * 0.14))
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
            hide(resumePreviousPlayback: false)
        }
    }

    private func queueNext(_ track: Track) {
        guard let appState else { return }
        appState.playNext(track)
        if appState.customization.quickSearchAutoClose {
            hide(resumePreviousPlayback: false)
        }
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            switch event.keyCode {
            case 53: // Escape
                if self.isListening {
                    self.stopListening(resumePreviousPlayback: true)
                } else {
                    self.hide(resumePreviousPlayback: true)
                }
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
    @Bindable var recognizer: SongRecognizer
    let onPrimaryAction: (Track) -> Void
    let onPlayNext: (Track) -> Void
    let onToggleListen: () -> Void
    let onRetryListen: () -> Void
    let onClearRecognition: (Bool) -> Void
    let onDismiss: (Bool) -> Void

    var body: some View {
        QuickSearchContentView(
            model: model,
            recognizer: recognizer,
            onPrimaryAction: onPrimaryAction,
            onPlayNext: onPlayNext,
            onToggleListen: onToggleListen,
            onRetryListen: onRetryListen,
            onClearRecognition: onClearRecognition,
            onDismiss: onDismiss
        )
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

    let onPrimaryAction: (Track) -> Void
    let onPlayNext: (Track) -> Void
    let onToggleListen: () -> Void
    let onRetryListen: () -> Void
    let onClearRecognition: (Bool) -> Void
    let onDismiss: (Bool) -> Void

    @State private var resolvedTrack: Track?
    @State private var isResolvingTrack = false
    @State private var isLogoHovered = false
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

    private var isExpanded: Bool {
        hasSearchDrawer || hasRecognitionCard
    }

    var body: some View {
        let cornerRadius: CGFloat = isExpanded ? 26 : 32
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        VStack(spacing: 10) {
            VStack(spacing: 0) {
                spotlightBar

                if hasRecognitionCard {
                    RushHairline()
                    recognitionDrawer
                        .transition(.opacity.combined(with: .move(edge: .top)))
                } else if hasSearchDrawer {
                    RushHairline()
                    resultsBody
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .frame(maxWidth: searchMorphed ? 568 : 64)
            .clipShape(shape)
            .rustGlassMaterial(
                .regular,
                in: shape,
                tint: isListening ? appState.accent.opacity(0.14) : appState.palette.subtleGlassTint,
                interactive: false,
                reduceTransparency: reduceTransparency,
                castsShadow: true
            )
            .overlay {
                shape
                    .strokeBorder(
                        isListening ? appState.accent.opacity(0.32) : Color.white.opacity(0.16),
                        lineWidth: RushTheme.hairlineWidth
                    )
                    .allowsHitTesting(false)
            }
            .scaleEffect(searchMorphed ? 1.0 : 0.78)
            .opacity(searchMorphed ? 1.0 : 0.0)

            if !isExpanded, let track = appState.engine.currentTrack {
                nowPlayingBar(track: track)
                    .frame(maxWidth: nowPlayingMorphed ? 568 : 60)
                    .scaleEffect(nowPlayingMorphed ? 1.0 : 0.78)
                    .opacity(nowPlayingMorphed ? 1.0 : 0.0)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.34, dampingFraction: 0.84), value: isExpanded)
        .animation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.32, dampingFraction: 0.82), value: isListening)
        .animation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.32, dampingFraction: 0.82), value: appState.engine.currentTrack?.id)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            triggerOpenMorph()
            Task { @MainActor in
                if !isListening {
                    isSearchFocused = true
                }
            }
        }
        .onChange(of: appState.isQuickSearchVisible) { _, visible in
            if visible {
                triggerOpenMorph()
                Task { @MainActor in
                    if !isListening {
                        isSearchFocused = true
                    }
                }
            } else {
                searchMorphed = false
                nowPlayingMorphed = false
            }
        }
        .onChange(of: recognizer.status) { _, newStatus in
            switch newStatus {
            case .matched(let song):
                appState.isSongRecognitionVisible = false
                if custom.recognitionAutoCopy {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("\(song.title) — \(song.artist)", forType: .string)
                }
                resolveTrack(for: song)
            case .noMatch, .failed:
                appState.isSongRecognitionVisible = false
                resolvedTrack = nil
                isResolvingTrack = false
            case .idle:
                appState.isSongRecognitionVisible = false
                resolvedTrack = nil
                isResolvingTrack = false
                Task { @MainActor in
                    isSearchFocused = true
                }
            case .listening:
                appState.isSongRecognitionVisible = true
                isSearchFocused = false
                resolvedTrack = nil
                isResolvingTrack = false
            }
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
        // Wait one tick so the 64×64 circular droplet renders before springing open symmetrically.
        Task { @MainActor in
            await Task.yield()
            guard appState.isQuickSearchVisible else { return }
            withAnimation(.spring(response: 0.44, dampingFraction: 0.74)) {
                searchMorphed = true
            }
            if !isListening {
                try? await Task.sleep(for: .milliseconds(80))
                guard appState.isQuickSearchVisible, !isListening else { return }
                isSearchFocused = true
            }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            guard appState.isQuickSearchVisible else { return }
            withAnimation(.spring(response: 0.46, dampingFraction: 0.76)) {
                nowPlayingMorphed = true
            }
        }
    }

    // MARK: - Now Playing Capsule Bar (below Quick Search)

    private func nowPlayingBar(track: Track) -> some View {
        let engine = appState.engine
        let capsuleShape = Capsule(style: .continuous)

        return HStack(spacing: nowPlayingMorphed ? 14 : 0) {
            // Circular player picture (stays centered as a droplet before stretching into capsule)
            ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 21, targetSize: 42)
                .frame(width: 42, height: 42)
                .clipShape(Circle())
                .overlay {
                    Circle()
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: RushTheme.hairlineWidth)
                }
                .onTapGesture {
                    MainWindow.show()
                    onDismiss(false)
                }

            if nowPlayingMorphed {
                // Music info (title + artist)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(track.title)
                            .font(.kres(15, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if track.isExplicit && custom.showExplicitBadges {
                            ExplicitBadge(style: .compact)
                        }
                    }
                    Text(track.artistDisplay)
                        .font(.kres(12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.64))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    MainWindow.show()
                    onDismiss(false)
                }
                .transition(.opacity)

                // Compact transport controls
                HStack(spacing: 6) {
                    quickTransportButton("backward.fill", help: "Previous") {
                        engine.previous()
                    }
                    quickTransportButton(engine.isPlaying ? "pause.fill" : "play.fill", prominent: true, help: engine.isPlaying ? "Pause" : "Play") {
                        engine.togglePlayPause()
                    }
                    quickTransportButton("forward.fill", help: "Next") {
                        engine.next()
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
                .transition(.opacity)
            }
        }
        .padding(.leading, nowPlayingMorphed ? 10 : 9)
        .padding(.trailing, nowPlayingMorphed ? 12 : 9)
        .frame(height: 60)
        .clipShape(capsuleShape)
        .rustGlassMaterial(
            .regular,
            in: capsuleShape,
            tint: appState.palette.subtleGlassTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
        .overlay {
            capsuleShape
                .strokeBorder(Color.white.opacity(0.16), lineWidth: RushTheme.hairlineWidth)
                .allowsHitTesting(false)
        }
    }

    private func quickTransportButton(_ symbol: String, prominent: Bool = false, help: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: prominent ? 14 : 12.5, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: prominent ? 34 : 28, height: prominent ? 34 : 28)
                .background(
                    prominent ? Color.white.opacity(0.18) : Color.white.opacity(0.08),
                    in: Circle()
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Unified Spotlight Capsule Bar

    private var spotlightBar: some View {
        HStack(spacing: searchMorphed ? 14 : 0) {
            recognizeLogoButton

            if searchMorphed {
                ZStack(alignment: .leading) {
                    if isListening {
                        AnimatedListeningText(accent: appState.accent, reduceMotion: reduceMotion)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(
                                .asymmetric(
                                    insertion: .opacity.combined(with: .offset(y: 7)).combined(with: .scale(scale: 0.97, anchor: .leading)),
                                    removal: .opacity.combined(with: .offset(y: -7)).combined(with: .scale(scale: 0.97, anchor: .leading))
                                )
                            )
                    } else {
                        ZStack(alignment: .leading) {
                            if model.query.isEmpty {
                                Text("Quick Search")
                                    .font(.kres(20, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.46))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .allowsHitTesting(false)
                            }

                            TextField(
                                "",
                                text: Binding(
                                    get: { model.query },
                                    set: { newValue in
                                        if hasRecognitionCard {
                                            onClearRecognition(false)
                                        }
                                        model.updateQuery(newValue, appState: appState)
                                    }
                                )
                            )
                            .textFieldStyle(.plain)
                            .font(.kres(20, weight: .medium))
                            .foregroundStyle(.white)
                            .focused($isSearchFocused)
                            .accessibilityLabel("Quick Search")
                        }
                        .transition(
                            .asymmetric(
                                insertion: .opacity.combined(with: .offset(y: -6)),
                                removal: .opacity.combined(with: .offset(y: 6))
                            )
                        )
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .transition(.opacity)

                trailingAccessory
                    .transition(.opacity)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, searchMorphed ? 14 : 10)
        .frame(height: 64)
    }

    private var recognizeLogoButton: some View {
        let level = isListening ? CGFloat(min(max(recognizer.inputLevel, 0), 1)) : 0
        return Button {
            onToggleListen()
        } label: {
            ZStack {
                if isListening {
                    Circle()
                        .fill(appState.accent.opacity(0.28 + level * 0.24))
                        .frame(width: 44 + level * 10, height: 44 + level * 10)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: level)

                    Circle()
                        .strokeBorder(appState.accent.opacity(0.80), lineWidth: 1.5)
                        .frame(width: 46 + level * 4, height: 46 + level * 4)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: level)
                }

                Image(nsImage: PlatformImage.appIcon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .scaleEffect(1.52)
                    .frame(width: 44, height: 44)
                    .background(Color.black)
                    .clipShape(Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(
                                isListening ? appState.accent.opacity(0.85) : Color.white.opacity(isLogoHovered ? 0.34 : 0.18),
                                lineWidth: RushTheme.hairlineWidth
                            )
                    }
                    .shadow(color: .black.opacity(0.32), radius: 6, y: 2)
                    .scaleEffect(isListening ? (1.0 + level * 0.06) : (isLogoHovered ? 1.05 : 1.0))
            }
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) {
                isLogoHovered = hovering
            }
        }
        .help(isListening ? "Stop Listening" : "Recognize Song")
        .accessibilityLabel(isListening ? "Stop Listening" : "Recognize Song")
    }

    @ViewBuilder
    private var trailingAccessory: some View {
        if isListening {
            Button {
                onToggleListen()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(.white.opacity(0.68))
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Stop Listening")
            .accessibilityLabel("Stop Listening")
        } else if model.isSearching {
            ProgressView()
                .controlSize(.small)
                .frame(width: 28, height: 28)
        } else if !model.query.isEmpty {
            Button {
                model.updateQuery("", appState: appState)
                isSearchFocused = true
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.60))
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Clear Search")
            .accessibilityLabel("Clear Search")
        } else {
            Image(systemName: "waveform")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.32))
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Search Results Drawer

    private var resultsBody: some View {
        VStack(spacing: 0) {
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
                .frame(maxHeight: 310)
                .onChange(of: model.selectedIndex) { _, newIndex in
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(newIndex, anchor: .center)
                    }
                }
            }

            RushHairline()

            HStack(spacing: 14) {
                Label(custom.quickSearchDefaultAction.label, systemImage: "return")
                Label("Play Next", systemImage: "shift")
                Spacer()
                Button("Close") { onDismiss(true) }
                    .buttonStyle(.plain)
            }
            .font(.kres(11.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.58))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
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

    // MARK: - Inline Song Recognition Result Drawer

    @ViewBuilder
    private var recognitionDrawer: some View {
        switch recognizer.status {
        case .matched(let song):
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ArtworkImage(url: song.artworkURL ?? resolvedTrack?.mediumArtworkURL, cornerRadius: 10, targetSize: 52)
                        .frame(width: 52, height: 52)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.title)
                            .font(.kres(15, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(song.artist)
                            .font(.kres(13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }

                    Spacer()

                    Button {
                        onClearRecognition(false)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white.opacity(0.74))
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss Result")
                }

                HStack(spacing: 8) {
                    Button {
                        if let track = resolvedTrack {
                            appState.engine.play(track: track)
                            onDismiss(false)
                        } else {
                            appState.updateSearchQuery(song.searchQuery)
                            appState.navigate(to: .search)
                            MainWindow.show()
                            onDismiss(false)
                        }
                    } label: {
                        if isResolvingTrack {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Play in KresMusic", systemImage: "play.fill")
                        }
                    }
                    .buttonStyle(.rushProminent)
                    .controlSize(.small)
                    .disabled(isResolvingTrack)

                    if let track = resolvedTrack {
                        Button {
                            appState.playNext(track)
                            onDismiss(false)
                        } label: {
                            Label("Up Next", systemImage: "text.insert")
                        }
                        .buttonStyle(.rush)
                        .controlSize(.small)
                    }

                    Spacer()

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("\(song.title) — \(song.artist)", forType: .string)
                        appState.actionNotice = ActionNotice(kind: .copied, songTitle: song.title)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                    .help("Copy Title & Artist")
                    .accessibilityLabel("Copy Title & Artist")
                }
            }
            .padding(16)

        case .noMatch:
            statusRow(
                icon: "waveform.slash",
                title: "Couldn't recognize song",
                subtitle: "Try holding your Mac closer to the audio source."
            )

        case .failed(let message):
            statusRow(
                icon: "exclamationmark.triangle.fill",
                title: "Recognition Unavailable",
                subtitle: message
            )

        case .idle, .listening:
            EmptyView()
        }
    }

    private func statusRow(icon: String, title: LocalizedStringKey, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.76))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.kres(13.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.66))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Button("Try Again") {
                onRetryListen()
            }
            .buttonStyle(.rushProminent)
            .controlSize(.small)

            Button {
                onClearRecognition(true)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func resolveTrack(for song: RecognizedSong) {
        isResolvingTrack = true
        resolvedTrack = nil
        let query = song.searchQuery
        let scores = appState.songIndex.scores
        let matchBehavior = custom.recognitionOnMatch
        Task {
            defer { isResolvingTrack = false }
            do {
                let results = try await InnerTubeClient.shared.search(query: query, filter: .songs)
                let ranked = SearchRanking.reordered(results.tracks, for: query, scores: scores)
                resolvedTrack = ranked.first
                if let best = ranked.first {
                    switch matchBehavior {
                    case .showCard:
                        break
                    case .autoPlay:
                        appState.engine.play(track: best)
                        onDismiss(false)
                    case .addToUpNext:
                        appState.playNext(best)
                        onDismiss(false)
                    }
                }
            } catch {
                resolvedTrack = nil
            }
        }
    }
}

/// Animated `"Listening....."` label with fluid per-letter wave motion, luminous shimmer sweep, and rippling dots.
private struct AnimatedListeningText: View {
    let accent: Color
    let reduceMotion: Bool

    private let letters = Array("Listening")
    private let dotCount = 5

    var body: some View {
        if reduceMotion {
            Text(verbatim: "Listening.....")
                .font(.kres(20, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let shimmerPhase = CGFloat((t * 0.62).truncatingRemainder(dividingBy: 1.0))

                HStack(spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(Array(letters.enumerated()), id: \.offset) { idx, ch in
                            let wave = sin(t * 4.2 - Double(idx) * 0.42)
                            Text(String(ch))
                                .font(.kres(20, weight: .medium))
                                .offset(y: CGFloat(wave) * 1.6)
                                .opacity(0.76 + (wave * 0.5 + 0.5) * 0.24)
                        }
                    }
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.65), location: 0.0),
                                .init(color: .white, location: max(0.0, shimmerPhase - 0.12)),
                                .init(color: accent, location: shimmerPhase),
                                .init(color: .white, location: min(1.0, shimmerPhase + 0.12)),
                                .init(color: .white.opacity(0.65), location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .mask {
                            HStack(spacing: 0) {
                                ForEach(Array(letters.enumerated()), id: \.offset) { idx, ch in
                                    let wave = sin(t * 4.2 - Double(idx) * 0.42)
                                    Text(String(ch))
                                        .font(.kres(20, weight: .medium))
                                        .offset(y: CGFloat(wave) * 1.6)
                                }
                            }
                        }
                    }
                    .foregroundStyle(.clear)

                    HStack(spacing: 1) {
                        ForEach(0..<dotCount, id: \.self) { idx in
                            let raw = sin(t * 5.2 - Double(idx) * 0.62)
                            let lift = max(0, raw)
                            Text(".")
                                .font(.kres(22, weight: .semibold))
                                .foregroundStyle(lift > 0.5 ? accent.opacity(0.95) : .white.opacity(0.42 + lift * 0.58))
                                .offset(y: CGFloat(-lift) * 3.8)
                                .scaleEffect(0.88 + CGFloat(lift) * 0.22)
                        }
                    }
                    .padding(.leading, 2)
                }
            }
            .accessibilityLabel("Listening for song")
        }
    }
}
#endif
