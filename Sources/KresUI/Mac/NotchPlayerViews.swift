#if os(macOS)
import RushCore
import SwiftUI

// MARK: - Concave Dynamic Island Silhouette (Original MIT Geometry)

struct KresNotchSilhouette: InsettableShape {
    var earRadius: CGFloat
    var bottomRadius: CGFloat
    var insetAmount: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(earRadius, bottomRadius) }
        set {
            earRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func inset(by amount: CGFloat) -> KresNotchSilhouette {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rawRect: CGRect) -> Path {
        let rect = rawRect.insetBy(dx: insetAmount, dy: insetAmount)
        let ear = max(0, min(earRadius, rect.width / 4, rect.height / 2))
        let bot = max(0, min(bottomRadius - insetAmount, (rect.width - ear * 2) / 2, rect.height - ear))

        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + ear, y: rect.minY + ear), control: CGPoint(x: rect.minX + ear, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bot))
        p.addQuadCurve(to: CGPoint(x: rect.minX + ear + bot, y: rect.maxY), control: CGPoint(x: rect.minX + ear, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - ear - bot, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bot), control: CGPoint(x: rect.maxX - ear, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - ear, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Surface

struct NotchBackgroundSurface: View {
    let surfaceStyle: NotchSurfaceStyle
    let notchShape: KresNotchSilhouette
    let glassTint: Color?
    let reduceTransparency: Bool
    let isOpen: Bool
    let hasTrack: Bool
    let isPlaying: Bool
    let glowIntensity: Double
    let accentColor: Color
    let secondaryAccentColor: Color

    var body: some View {
        ZStack {
            switch surfaceStyle {
            case .pureBlack:
                Color.black
            case .liquidGlass:
                Color.black.opacity(reduceTransparency ? 0.96 : 0.88)
                    .overlay {
                        Color.clear.rustGlassMaterial(
                            .regular,
                            in: notchShape,
                            tint: glassTint,
                            interactive: false,
                            reduceTransparency: reduceTransparency,
                            castsShadow: false
                        )
                        .opacity(0.45)
                    }
            }

            if isOpen, hasTrack, !reduceTransparency, glowIntensity > 0.01 {
                let glowOpacity = isPlaying ? glowIntensity : glowIntensity * 0.4
                RadialGradient(
                    colors: [accentColor.opacity(0.65), secondaryAccentColor.opacity(0.28), Color.clear],
                    center: UnitPoint(x: 0.16, y: 0.58),
                    startRadius: 4,
                    endRadius: 150
                )
                .opacity(glowOpacity)
                .drawingGroup()
                .animation(.easeInOut(duration: 0.45), value: isPlaying)
                .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Resting Playback Live Activity

struct NotchRestingPlaybackView: View {
    @Environment(AppState.self) private var appState
    let hasNotch: Bool
    let topSafeInset: CGFloat
    let hardwareNotchWidth: CGFloat
    let showsLyricsChin: Bool
    let accentColor: Color
    let secondaryAccentColor: Color
    let reduceMotion: Bool
    let artNamespace: Namespace.ID
    @Binding var activeLineIndex: Int?

    var body: some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil
        if hasNotch {
            notchedRestingBody(engine: engine, hasTrack: hasTrack)
        } else {
            floatingRestingBody(engine: engine, hasTrack: hasTrack)
        }
    }

    private func notchedRestingBody(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if appState.notchShowsArtwork {
                    restingArtwork(engine: engine, hasTrack: hasTrack)
                } else {
                    Color.clear.frame(width: 21, height: 21)
                }

                Spacer(minLength: hardwareNotchWidth)

                if appState.notchShowsEqualizer {
                    restingSpectrum(engine: engine, hasTrack: hasTrack)
                } else {
                    Color.clear.frame(width: 22, height: 14)
                }
            }
            .frame(height: max(30, topSafeInset))

            if showsLyricsChin {
                restingLyricLine(engine: engine).padding(.bottom, 5)
            }
        }
    }

    private func floatingRestingBody(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        HStack(spacing: 10) {
            if appState.notchShowsArtwork {
                restingArtwork(engine: engine, hasTrack: hasTrack)
            }

            if appState.customization.notchRestingStyle == .minimalEqualizer {
                Spacer(minLength: 8)
            } else if showsLyricsChin {
                restingLyricLine(engine: engine).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                fallbackTitle(engine: engine).frame(maxWidth: .infinity, alignment: .leading)
            }

            if appState.notchShowsEqualizer {
                restingSpectrum(engine: engine, hasTrack: hasTrack)
            }
        }
        .frame(minHeight: 34)
        .padding(.vertical, showsLyricsChin ? 4 : 0)
    }

    private func restingArtwork(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 5, targetSize: 22)
            .frame(width: 21, height: 21)
            .scaleEffect(engine.isPlaying || !hasTrack ? 1.0 : 0.85)
            .matchedGeometryEffect(id: "notchArt", in: artNamespace)
            .animation(.spring(response: 0.32, dampingFraction: 0.78), value: engine.isPlaying)
    }

    private func restingSpectrum(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        NotchSpectrumBars(
            isPlaying: engine.isPlaying && hasTrack,
            primaryColor: accentColor,
            secondaryColor: secondaryAccentColor,
            reduceMotion: reduceMotion
        )
        .frame(width: 22, height: 14)
    }

    @ViewBuilder
    private func restingLyricLine(engine: DualDeckAudioEngine) -> some View {
        if let doc = appState.currentLyrics, doc.isSynced, !doc.lines.isEmpty {
            VStack(alignment: hasNotch ? .center : .leading, spacing: 1) {
                if let activeLineIndex, doc.lines.indices.contains(activeLineIndex) {
                    LiveLyricLine(
                        line: doc.lines[activeLineIndex],
                        engine: engine,
                        offsetSeconds: appState.lyricsOffsetSeconds,
                        isPlaying: engine.isPlaying,
                        fontSize: 12,
                        alignment: hasNotch ? .center : .leading,
                        reduceMotion: reduceMotion
                    )
                    .lineLimit(1)
                    .id(activeLineIndex)

                    if appState.customization.notchShowsTranslation {
                        let extraLines = appState.lyricExtras.lines(for: doc)
                        if extraLines.indices.contains(activeLineIndex),
                           let translation = extraLines[activeLineIndex].translation, !translation.isEmpty {
                            Text(verbatim: translation)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.60))
                                .lineLimit(1)
                        }
                    }
                } else {
                    fallbackTitle(engine: engine)
                }
            }
            .trackingActiveLine(of: doc, appState: appState, index: $activeLineIndex)
        } else {
            fallbackTitle(engine: engine)
        }
    }

    private func fallbackTitle(engine: DualDeckAudioEngine) -> some View {
        HStack(spacing: 5) {
            Text(engine.currentTrack?.title ?? "KresMusic")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            if engine.currentTrack?.isExplicit == true {
                ExplicitBadge(style: .compact)
            }
            if let artist = engine.currentTrack?.artistDisplay {
                Text("· \(artist)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Expanded Playback Live Activity

struct NotchExpandedPlaybackView: View {
    @Environment(AppState.self) private var appState
    let accentColor: Color
    let secondaryAccentColor: Color
    let reduceMotion: Bool
    let artNamespace: Namespace.ID
    @Binding var activeLineIndex: Int?

    private var custom: FeatureCustomizationStore { appState.customization }

    var body: some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil

        VStack(spacing: 8) {
            headerRow(engine: engine, hasTrack: hasTrack)

            if custom.notchShowProgressOnHover {
                NotchScrubberView(engine: engine, hasTrack: hasTrack, accentColor: accentColor)
            }

            transportRow(engine: engine)
        }
        .trackingOptionalActiveLine(of: appState.currentLyrics, appState: appState, index: $activeLineIndex)
    }

    private func headerRow(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        let artSize = CGFloat(custom.notchArtworkSize)
        return HStack(alignment: .center, spacing: 11) {
            Button {
                MainWindow.show()
            } label: {
                HStack(alignment: .center, spacing: 11) {
                    ArtworkImage(
                        url: engine.currentTrack?.mediumArtworkURL,
                        cornerRadius: max(9, artSize * 0.22),
                        targetSize: artSize
                    )
                    .frame(width: artSize, height: artSize)
                    .overlay {
                        RoundedRectangle(cornerRadius: max(9, artSize * 0.22), style: .continuous)
                            .fill(Color.black.opacity(engine.isPlaying || !hasTrack ? 0 : 0.34))
                    }
                    .scaleEffect(engine.isPlaying || !hasTrack ? 1.0 : 0.88)
                    .matchedGeometryEffect(id: "notchArt", in: artNamespace)
                    .animation(
                        .spring(response: custom.notchSpringResponse, dampingFraction: custom.notchSpringDamping),
                        value: engine.isPlaying
                    )

                    headerMetadata(engine: engine, hasTrack: hasTrack)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open KresMusic")
            .accessibilityValue(
                engine.currentTrack.map { "\($0.title), \($0.artistDisplay)" } ?? String(localized: "Not Playing")
            )

            if appState.notchShowsEqualizer {
                NotchSpectrumBars(
                    isPlaying: engine.isPlaying && hasTrack,
                    primaryColor: accentColor,
                    secondaryColor: secondaryAccentColor,
                    reduceMotion: reduceMotion
                )
                .frame(width: 24, height: 16)
                .frame(width: 40)
            }
        }
        .frame(height: artSize)
    }

    private func headerMetadata(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if engine.currentTrack?.isExplicit == true {
                    ExplicitBadge(style: .compact)
                }
            }

            Text(engine.currentTrack?.artistDisplay ?? "KresMusic")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(hasTrack ? accentColor : .white.opacity(0.58))
                .lineLimit(1)

            if let doc = appState.currentLyrics, doc.isSynced,
               let activeLineIndex, doc.lines.indices.contains(activeLineIndex) {
                Text(doc.lines[activeLineIndex].text)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.white.opacity(0.52))
                    .lineLimit(1)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func transportRow(engine: DualDeckAudioEngine) -> some View {
        HStack(spacing: 20) {
            if custom.notchShowLikeOnHover, let track = engine.currentTrack {
                let liked = appState.isTrackLiked(track.id)
                NotchTransportButton(
                    symbol: liked ? "heart.fill" : "heart",
                    size: 13.5,
                    tint: liked ? accentColor : .white.opacity(0.68),
                    help: liked ? "Unlike" : "Like"
                ) {
                    appState.toggleLike(track: track)
                    RushHaptics.alignment()
                }
            } else {
                Color.clear.frame(width: 26, height: 26)
            }

            NotchTransportButton(symbol: "backward.fill", size: 15, help: "Previous") { engine.previous() }

            NotchTransportButton(
                symbol: engine.isPlaying ? "pause.fill" : "play.fill",
                size: 18,
                prominent: true,
                help: engine.isPlaying ? "Pause" : "Play"
            ) { engine.togglePlayPause() }

            NotchTransportButton(symbol: "forward.fill", size: 15, help: "Next") { engine.next() }

            NotchTransportButton(
                symbol: "arrow.up.left.and.arrow.down.right",
                size: 11.5,
                tint: .white.opacity(0.58),
                help: "Open KresMusic"
            ) { MainWindow.show() }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Scrubber, Buttons & Spectrum

struct NotchScrubberView: View {
    let engine: DualDeckAudioEngine
    let hasTrack: Bool
    let accentColor: Color

    @State private var isScrubbing = false
    @State private var scrubFraction: Double = 0

    var body: some View {
        HStack(spacing: 8) {
            Text(formatTime(isScrubbing ? scrubFraction * engine.duration : engine.position))
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.62))
                .frame(width: 36, alignment: .leading)

            GeometryReader { geo in
                let liveFraction = engine.duration > 0 ? min(max(engine.position / engine.duration, 0), 1) : 0
                let fraction = isScrubbing ? scrubFraction : liveFraction
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.18)).frame(height: 4).scaleEffect(y: isScrubbing ? 1.5 : 1.0)
                    Capsule()
                        .fill(hasTrack ? accentColor : Color.white.opacity(0.45))
                        .frame(width: max(0, geo.size.width * fraction), height: 4)
                        .scaleEffect(y: isScrubbing ? 1.5 : 1.0)
                }
                .animation(.easeOut(duration: 0.14), value: isScrubbing)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard hasTrack, engine.duration > 0 else { return }
                            isScrubbing = true
                            scrubFraction = min(max(Double(value.location.x / max(1, geo.size.width)), 0), 1)
                        }
                        .onEnded { value in
                            guard hasTrack, engine.duration > 0 else { return }
                            let target = min(max(Double(value.location.x / max(1, geo.size.width)), 0), 1) * engine.duration
                            engine.seek(to: target)
                            isScrubbing = false
                        }
                )
            }
            .frame(height: 12)
            .accessibilityLabel("Playback Position")

            PlayerRemainingTimeButton(
                position: isScrubbing ? scrubFraction * engine.duration : engine.position,
                duration: engine.duration,
                playbackRate: Double(engine.playbackRate),
                font: .system(size: 11, weight: .medium).monospacedDigit(),
                foregroundColor: .white.opacity(0.62)
            )
            .frame(width: 40, alignment: .trailing)
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct NotchTransportButton: View {
    let symbol: String
    let size: CGFloat
    var prominent: Bool = false
    var tint: Color = .white
    let help: LocalizedStringKey
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride
    @State private var hovering = false

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: prominent ? 34 : 26, height: prominent ? 34 : 26)
                .background(
                    prominent ? Color.white.opacity(hovering ? 0.22 : 0.14) : Color.white.opacity(hovering ? 0.12 : 0.0),
                    in: Circle()
                )
                .scaleEffect(hovering ? (reduceMotion ? 1.0 : 1.04) : 1.0)
                .animation(RustGlassTuning.snap(reduceMotion: reduceMotion), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .iconHelp(help)
    }
}

struct NotchSpectrumBars: View {
    let isPlaying: Bool
    let primaryColor: Color
    let secondaryColor: Color
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: !isPlaying || reduceMotion)) { context in
            let moment = isPlaying ? MusicPulse.shared.moment(at: context.date) : .silence
            let bass = CGFloat(moment.bass)
            let mid = CGFloat(moment.mid)
            let treble = CGFloat(moment.treble)
            let levels: [CGFloat] = isPlaying
                ? [
                    max(0.20, min(0.95, bass * 0.90 + 0.14)),
                    max(0.28, min(1.00, bass * 0.65 + mid * 0.55 + 0.18)),
                    max(0.32, min(1.00, mid * 1.15 + 0.22)),
                    max(0.24, min(0.96, mid * 0.55 + treble * 0.65 + 0.16)),
                    max(0.18, min(0.90, treble * 0.95 + 0.14))
                ]
                : [0.22, 0.22, 0.22, 0.22, 0.22]

            HStack(alignment: .center, spacing: 2.0) {
                ForEach(0..<5, id: \.self) { index in
                    Capsule()
                        .fill(LinearGradient(colors: [primaryColor, secondaryColor], startPoint: .top, endPoint: .bottom))
                        .frame(width: 2.4, height: max(2.6, 14 * levels[index]))
                }
            }
        }
        .listensToSong(isPlaying)
        .accessibilityHidden(true)
    }
}

private extension View {
    @ViewBuilder
    func trackingOptionalActiveLine(of document: LyricDocument?, appState: AppState, index: Binding<Int?>) -> some View {
        if let document {
            self.trackingActiveLine(of: document, appState: appState, index: index)
        } else {
            self
        }
    }
}
#endif
