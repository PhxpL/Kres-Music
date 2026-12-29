#if os(macOS)
import AppKit
import RushCore
import SwiftUI

struct QuickSearchActions {
    let onPrimaryAction: (Track) -> Void
    let onPlayNext: (Track) -> Void
    let onToggleListen: () -> Void
    let onRetryListen: () -> Void
    let onClearRecognition: (Bool) -> Void
    let onDismiss: (Bool) -> Void
}

// MARK: - Now Playing Capsule Bar

struct QuickSearchNowPlayingBar: View {
    @Environment(AppState.self) private var appState
    let track: Track
    let morphed: Bool
    let reduceTransparency: Bool
    let onDismiss: (Bool) -> Void

    private var custom: FeatureCustomizationStore { appState.customization }

    var body: some View {
        let engine = appState.engine
        let capsuleShape = Capsule(style: .continuous)

        HStack(spacing: morphed ? 14 : 0) {
            Button {
                MainWindow.show()
                onDismiss(false)
            } label: {
                HStack(spacing: morphed ? 14 : 0) {
                    ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 21, targetSize: 42)
                        .frame(width: 42, height: 42)
                        .clipShape(Circle())
                        .overlay { Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: RushTheme.hairlineWidth) }

                    if morphed {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(track.title).font(.kres(15, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                                if track.isExplicit && custom.showExplicitBadges { ExplicitBadge(style: .compact) }
                            }
                            Text(track.artistDisplay).font(.kres(12.5, weight: .medium)).foregroundStyle(.white.opacity(0.64)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open KresMusic")
            .accessibilityValue("\(track.title), \(track.artistDisplay)")

            if morphed {
                HStack(spacing: 6) {
                    quickTransportButton("backward.fill", help: "Previous") { engine.previous() }
                    quickTransportButton(
                        engine.isPlaying ? "pause.fill" : "play.fill",
                        prominent: true,
                        help: engine.isPlaying ? "Pause" : "Play"
                    ) { engine.togglePlayPause() }
                    quickTransportButton("forward.fill", help: "Next") { engine.next() }
                }
                .environment(\.layoutDirection, .leftToRight)
                .transition(.opacity)
            }
        }
        .padding(.leading, morphed ? 10 : 9)
        .padding(.trailing, morphed ? 12 : 9)
        .frame(height: 60)
        .clipShape(capsuleShape)
        .rustGlassMaterial(
            .regular, in: capsuleShape, tint: appState.palette.subtleGlassTint,
            interactive: false, reduceTransparency: reduceTransparency, castsShadow: true
        )
        .overlay {
            capsuleShape.strokeBorder(Color.white.opacity(0.16), lineWidth: RushTheme.hairlineWidth).allowsHitTesting(false)
        }
    }

    private func quickTransportButton(
        _ symbol: String,
        prominent: Bool = false,
        help: LocalizedStringKey,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: prominent ? 14 : 12.5, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: prominent ? 34 : 28, height: prominent ? 34 : 28)
                .background(prominent ? Color.white.opacity(0.18) : Color.white.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain)
        .iconHelp(help)
    }
}

// MARK: - Unified Spotlight Capsule Bar

struct QuickSearchSpotlightBar: View {
    @Environment(AppState.self) private var appState
    @Bindable var model: QuickSearchModel
    @Bindable var recognizer: SongRecognizer
    var isSearchFocused: FocusState<Bool>.Binding
    let isListening: Bool
    let hasRecognitionCard: Bool
    let searchMorphed: Bool
    let reduceMotion: Bool
    let onToggleListen: () -> Void
    let onClearRecognition: (Bool) -> Void

    @State private var isLogoHovered = false

    var body: some View {
        HStack(spacing: searchMorphed ? 14 : 0) {
            recognizeLogoButton

            if searchMorphed {
                searchFieldArea
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    .transition(.opacity)
                trailingAccessory.transition(.opacity)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, searchMorphed ? 14 : 10)
        .frame(height: 64)
    }

    @ViewBuilder
    private var searchFieldArea: some View {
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
                            if hasRecognitionCard { onClearRecognition(false) }
                            model.updateQuery(newValue, appState: appState)
                        }
                    )
                )
                .textFieldStyle(.plain)
                .font(.kres(20, weight: .medium))
                .foregroundStyle(.white)
                .focused(isSearchFocused)
                .accessibilityLabel("Quick Search")
            }
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: -6)), removal: .opacity.combined(with: .offset(y: 6))))
        }
    }

    private var recognizeLogoButton: some View {
        let level = isListening ? CGFloat(min(max(recognizer.inputLevel, 0), 1)) : 0
        return Button(action: onToggleListen) {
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
                        let strokeColor = isListening
                            ? appState.accent.opacity(0.85)
                            : Color.white.opacity(isLogoHovered ? 0.34 : 0.18)
                        Circle().strokeBorder(strokeColor, lineWidth: RushTheme.hairlineWidth)
                    }
                    .shadow(color: .black.opacity(0.32), radius: 6, y: 2)
                    .scaleEffect(isListening ? (1.0 + level * 0.06) : (isLogoHovered ? 1.05 : 1.0))
            }
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { isLogoHovered = hovering } }
        .iconHelp(isListening ? "Stop Listening" : "Recognize Song")
    }

    @ViewBuilder
    private var trailingAccessory: some View {
        if isListening {
            Button(action: onToggleListen) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(.white.opacity(0.68))
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .iconHelp("Stop Listening")
        } else if model.isSearching {
            ProgressView().controlSize(.small).frame(width: 28, height: 28).accessibilityLabel("Searching")
        } else if !model.query.isEmpty {
            Button {
                model.updateQuery("", appState: appState)
                isSearchFocused.wrappedValue = true
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.60))
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .iconHelp("Clear Search")
        } else {
            Image(systemName: "waveform")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.32))
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Search Results Drawer

struct QuickSearchResultsDrawer: View {
    @Environment(AppState.self) private var appState
    @Bindable var model: QuickSearchModel
    let reduceMotion: Bool
    let onPrimaryAction: (Track) -> Void
    let onDismiss: (Bool) -> Void

    private var custom: FeatureCustomizationStore { appState.customization }

    var body: some View {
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
                                resultRow(track: track, index: index, isSelected: index == model.selectedIndex).id(index)
                            }
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: 310)
                .onChange(of: model.selectedIndex) { _, newIndex in
                    if reduceMotion {
                        proxy.scrollTo(newIndex, anchor: .center)
                    } else {
                        withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(newIndex, anchor: .center) }
                    }
                }
            }

            RushHairline()

            HStack(spacing: 14) {
                Label(custom.quickSearchDefaultAction.label, systemImage: "return")
                if custom.quickSearchDefaultAction != .playNext {
                    Label("Play Next", systemImage: "shift")
                }
                Spacer()
                Button("Close") { onDismiss(true) }.buttonStyle(.plain)
            }
            .font(.kres(11.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.58))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func resultRow(track: Track, index: Int, isSelected: Bool) -> some View {
        Button { onPrimaryAction(track) } label: {
            HStack(spacing: 12) {
                if custom.quickSearchShowArtwork {
                    ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 40).frame(width: 40, height: 40)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(track.title).font(.kres(13.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        if track.isExplicit { ExplicitBadge(style: .compact) }
                    }
                    Text(track.artistDisplay).font(.kres(12)).foregroundStyle(.white.opacity(0.68)).lineLimit(1)
                }
                Spacer(minLength: 8)
                if custom.quickSearchShowSourceTags {
                    if track.isLocalFile { sourceTag("Local") } else if track.isSubsonicTrack { sourceTag("Server") }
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
            .background(isSelected ? Color.white.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { if $0 { model.selectedIndex = index } }
    }

    private func sourceTag(_ title: String) -> some View {
        Text(title)
            .font(.kres(11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.78))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.white.opacity(0.12), in: Capsule())
    }
}

// MARK: - Inline Song Recognition Result Drawer

struct QuickSearchRecognitionDrawer: View {
    @Environment(AppState.self) private var appState
    let status: SongRecognizer.Status
    let resolvedTrack: Track?
    let isResolvingTrack: Bool
    let onRetryListen: () -> Void
    let onClearRecognition: (Bool) -> Void
    let onDismiss: (Bool) -> Void

    var body: some View {
        switch status {
        case .matched(let song):
            matchedCard(song: song)
        case .noMatch:
            statusRow(
                icon: "waveform.slash",
                title: "Couldn't recognize song",
                subtitle: "Try holding your Mac closer to the audio source."
            )
        case .failed(let message):
            statusRow(icon: "exclamationmark.triangle.fill", title: "Recognition Unavailable", subtitle: message)
        case .idle, .listening:
            EmptyView()
        }
    }

    private func matchedCard(song: RecognizedSong) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ArtworkImage(url: song.artworkURL ?? resolvedTrack?.mediumArtworkURL, cornerRadius: 10, targetSize: 52)
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title).font(.kres(15, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                    Text(song.artist).font(.kres(13, weight: .medium)).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
                }
                Spacer()
                Button { onClearRecognition(false) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.74))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.10), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss Result")
            }
            matchedActions(song: song)
        }
        .padding(16)
    }

    private func matchedActions(song: RecognizedSong) -> some View {
        HStack(spacing: 8) {
            Button {
                if let track = resolvedTrack {
                    appState.engine.play(track: track)
                } else {
                    appState.updateSearchQuery(song.searchQuery)
                    appState.navigate(to: .search)
                    MainWindow.show()
                }
                onDismiss(false)
            } label: {
                if isResolvingTrack {
                    ProgressView().controlSize(.small).accessibilityLabel("Searching")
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
            .iconHelp("Copy Title & Artist")
        }
    }

    private func statusRow(icon: String, title: LocalizedStringKey, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.76))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.kres(13.5, weight: .semibold)).foregroundStyle(.white)
                Text(subtitle)
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.66))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Button {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                    NSWorkspace.shared.open(url)
                }
            } label: { Text("Privacy") }
            .buttonStyle(.rush)
            .controlSize(.small)
            .help("Open Microphone Privacy Settings")

            Button("Try Again", action: onRetryListen).buttonStyle(.rushProminent).controlSize(.small)

            Button { onClearRecognition(true) } label: {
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
}

/// Animated `"Listening....."` label using a lightweight GPU opacity pulse instead of per-frame masked text trees.
struct AnimatedListeningText: View {
    let accent: Color
    let reduceMotion: Bool

    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride
    @State private var isPulsing = false

    private var effectiveReduceMotion: Bool {
        reduceMotion || sysReduceMotion || reduceMotionOverride
    }

    var body: some View {
        HStack(spacing: 4) {
            Text("Listening…")
                .font(.kres(20, weight: .medium))
                .foregroundStyle(.white.opacity(effectiveReduceMotion || isPulsing ? 1.0 : 0.72))
            Circle()
                .fill(accent)
                .frame(width: 7, height: 7)
                .opacity(effectiveReduceMotion || isPulsing ? 1.0 : 0.35)
                .scaleEffect(effectiveReduceMotion ? 1.0 : (isPulsing ? 1.15 : 0.9))
        }
        .onAppear(perform: updatePulseAnimation)
        .onChange(of: effectiveReduceMotion) { _, _ in updatePulseAnimation() }
        .accessibilityLabel("Listening for song")
    }

    private func updatePulseAnimation() {
        if effectiveReduceMotion {
            isPulsing = true
            return
        }
        isPulsing = false
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            isPulsing = true
        }
    }
}
#endif
