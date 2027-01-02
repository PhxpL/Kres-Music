import RushCore
import SwiftUI
import Translation

struct WordSyncedLyricsView: View {
    var compact: Bool = false

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @State private var isHoveringFooter = false
    @State private var activeLineIndex: Int?

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        VStack(spacing: compact ? 8 : 10) {
            if appState.isLoadingLyrics {
                Spacer()
                ProgressView("Fetching lyrics…")
                    .controlSize(.regular)
                Spacer()
            } else if let doc = appState.currentLyrics, !doc.lines.isEmpty {
                if doc.isSynced {
                    lyricsScrollContent(
                        doc: doc,
                        activeIndex: activeLineIndex,
                        offsetSeconds: appState.sungOffsetSeconds,
                        isPlaying: appState.engine.isPlaying
                    )
                    .trackingActiveLine(of: doc, appState: appState, index: $activeLineIndex)
                } else {
                    lyricsScrollContent(doc: doc, activeIndex: nil, offsetSeconds: 0, isPlaying: false)
                }

                if extras.showsTranslation, let problem = extras.problem {
                    Text(notice(for: problem))
                        .font(.kres(11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }

                if doc.isSynced,
                   appState.engine.abLoop.isActive || appState.engine.abLoop.startSeconds != nil {
                    abLoopStatusBanner
                }

                if !appState.isCoverLyricsFullScreen || compact {
                    fittedFooter(for: doc)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            } else {
                Spacer()
                ContentUnavailableView(
                    "No lyrics available",
                    systemImage: "quote.bubble",
                    description: Text(
                        appState.engine.currentTrack == nil
                            ? "Play a song to see lyrics"
                            : "No lyrics were found for this song."
                    )
                )
                .readableNotice()
                Spacer()
            }
        }
        .task(id: extrasRequest) {
            await extras.load(extrasRequest)
        }
        .onChange(of: activeLineIndex) { _, newValue in
            if appState.activeLyricLineIndex != newValue {
                appState.activeLyricLineIndex = newValue
            }
        }
        .onChange(of: appState.currentLyrics) { _, newDoc in
            if newDoc?.isSynced != true {
                activeLineIndex = nil
                if appState.activeLyricLineIndex != nil {
                    appState.activeLyricLineIndex = nil
                }
            }
        }
        .onDisappear {
            if appState.activeLyricLineIndex == activeLineIndex {
                appState.activeLyricLineIndex = nil
            }
        }
        // Only a view can show Apple's question about downloading a language.
        .translationTask(extras.download) { [number = extras.downloadNumber] session in
            nonisolated(unsafe) let session = session
            do {
                try await session.prepareTranslation()
                extras.finishDownload(number, accepted: true)
            } catch {
                extras.finishDownload(number, accepted: false)
            }
        }
    }

    private var extras: LyricExtras { appState.lyricExtras }

    private var extrasRequest: LyricExtras.Request {
        LyricExtras.Request(
            document: appState.isLoadingLyrics ? nil : appState.currentLyrics,
            showsReading: extras.showsReading,
            showsTranslation: extras.showsTranslation,
            target: extras.target,
            asksGoogle: !extras.staysOnDevice && appState.asksLyricsSites,
            keepsTranslations: !appState.isPrivateSession
        )
    }

    private func notice(for problem: LyricExtras.Problem) -> LocalizedStringKey {
        switch problem {
        case .alreadyInTarget: "These lyrics are already in your language."
        case .notDownloaded: "This language isn't downloaded for translation yet."
        case .failed: "Couldn't translate these lyrics. Try again."
        }
    }

    private func seek(
        to line: LyricLine,
        at idx: Int,
        in doc: LyricDocument,
        offsetSeconds: Double,
        proxy: ScrollViewProxy
    ) {
        guard doc.isSynced else { return }
        appState.engine.seek(to: line.seekTime(offsetSeconds: offsetSeconds))
        activeLineIndex = idx
        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
            proxy.scrollTo(line.id, anchor: .center)
        }
        RushHaptics.alignment()
    }

    @MainActor
    @ViewBuilder
    private func lyricsScrollContent(
        doc: LyricDocument,
        activeIndex: Int?,
        offsetSeconds: Double,
        isPlaying: Bool
    ) -> some View {
        let extraLines = extras.lines(for: doc)
        let shouldBlurUnfocused = appState.customization.blurUnfocusedLyrics && doc.isSynced && !reduceMotion && !appState.isBatterySaverActive
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: compact ? 16 : 24) {
                    Color.clear.frame(height: compact ? 36 : 72)

                    ForEach(doc.lines.indices, id: \.self) { idx in
                        lyricLineRowView(
                            doc: doc,
                            extraLines: extraLines,
                            idx: idx,
                            activeIndex: activeIndex,
                            isPlaying: isPlaying,
                            blurUnfocused: shouldBlurUnfocused,
                            proxy: proxy
                        )
                    }

                    Color.clear.frame(height: compact ? 72 : 140)
                }
                .padding(.horizontal, compact ? 4 : 0)
            }
            // Soft gradient edge fade so top/bottom lyrics dissolve smoothly instead of hard-clipping mid-glyph.
            .scrollEdgeEffectStyle(.soft, for: .vertical)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black.opacity(0.35), location: 0.045),
                        .init(color: .black, location: compact ? 0.10 : 0.13),
                        .init(color: .black, location: compact ? 0.90 : 0.87),
                        .init(color: .black.opacity(0.35), location: 0.955),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            // The lines grow when their translation arrives, which would push the one being sung away.
            .onChange(of: extraLines) { _, _ in
                guard let activeIndex, activeIndex < doc.lines.count else { return }
                proxy.scrollTo(doc.lines[activeIndex].id, anchor: .center)
            }
            .onChange(of: activeIndex) { _, newIdx in
                guard let newIdx, newIdx < doc.lines.count else { return }
                withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                    proxy.scrollTo(doc.lines[newIdx].id, anchor: .center)
                }
            }
        }
        // LyricLine.id is sequential (0, 1, 2...), so key the scroll container on doc to reset row state and scroll position on track changes.
        .id(doc)
    }

    private func lyricLineRowView(
        doc: LyricDocument,
        extraLines: [LyricExtras.Line],
        idx: Int,
        activeIndex: Int?,
        isPlaying: Bool,
        blurUnfocused: Bool,
        proxy: ScrollViewProxy
    ) -> some View {
        let offsetSeconds = doc.isSynced ? appState.sungOffsetSeconds : 0
        let line = doc.lines[idx]
        let isActive = idx == activeIndex
        let isPast = activeIndex.map { idx < $0 } ?? false
        let distance = abs(idx - (activeIndex ?? 0))
        let isInABLoop = doc.isSynced && appState.engine.abLoop.containsLine(line, offsetSeconds: offsetSeconds)

        return LyricLineRow(
            line: line,
            extra: extraLines.indices.contains(idx) ? extraLines[idx] : .init(),
            isActive: isActive,
            isPast: isPast,
            distance: distance,
            engine: appState.engine,
            offsetSeconds: offsetSeconds,
            isPlaying: isPlaying,
            isSynced: doc.isSynced,
            compact: compact,
            reduceMotion: reduceMotion,
            blurUnfocused: blurUnfocused,
            isInABLoop: isInABLoop,
            loopAccent: appState.accent
        )
        .id(line.id)
        .padding(.vertical, line.isBackgroundOnly ? -(compact ? 9 : 13) : 0)
        .contentShape(Rectangle())
        // One stop for VoiceOver per line.
        .accessibilityElement(children: .combine)
        .onTapGesture {
            seek(to: line, at: idx, in: doc, offsetSeconds: offsetSeconds, proxy: proxy)
        }
        .contextMenu {
            if doc.isSynced {
                if let range = ABLoopConfig.lyricLineRange(
                    at: idx,
                    in: doc,
                    offsetSeconds: offsetSeconds,
                    trackDuration: appState.engine.duration
                ) {
                    Button("Loop This Line", systemImage: "repeat") {
                        _ = appState.engine.setABLoopRange(start: range.start, end: range.end)
                    }
                }
                Button("Set Loop Start (A)", systemImage: "a.circle") {
                    appState.engine.setABLoopStart(line.seekTime(offsetSeconds: offsetSeconds))
                }
                if let endRange = ABLoopConfig.lyricLineRange(
                    at: idx,
                    in: doc,
                    offsetSeconds: offsetSeconds,
                    trackDuration: appState.engine.duration
                ),
                   let existingStart = appState.engine.abLoop.startSeconds,
                   endRange.end - existingStart >= ABLoopConfig.minimumSpanSeconds {
                    Button("Set Loop End (B)", systemImage: "b.circle") {
                        _ = appState.engine.setABLoopEnd(endRange.end)
                    }
                }
                if appState.engine.abLoop.isActive || appState.engine.abLoop.startSeconds != nil {
                    Button("Clear A–B Loop", systemImage: "xmark.circle") {
                        appState.engine.clearABLoop()
                    }
                }
                Divider()
            }
            if LyricSnippet.canPick(idx, in: doc) {
                Button("Share This Line…", systemImage: "square.and.arrow.up") {
                    appState.shareLyrics(line: idx)
                }
            }
        }
        .accessibilityAddTraits(doc.isSynced ? .isButton : [])
        .accessibilityAction { seek(to: line, at: idx, in: doc, offsetSeconds: offsetSeconds, proxy: proxy) }
        .accessibilityHint(doc.isSynced ? "Seek to this line" : "")
    }

    private var abLoopStatusBanner: some View {
        let loop = appState.engine.abLoop
        return HStack(spacing: 8) {
            Image(systemName: "repeat")
                .font(.kres(.micro, weight: .semibold))
                .foregroundStyle(appState.accent)
            if let range = loop.validRange {
                Text(verbatim: "A \(formatTimeDuration(range.lowerBound)) – B \(formatTimeDuration(range.upperBound)) · #\(loop.completedLoops)")
                    .font(.kres(11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.9))
                Spacer(minLength: 4)
                Button(loop.isActive ? "Pause" : "Resume") {
                    appState.engine.toggleABLoopEnabled()
                }
                .buttonStyle(.rush)
                .controlSize(.mini)
            } else if let start = loop.startSeconds {
                Text(verbatim: "Loop A: \(formatTimeDuration(start)) · Right-click a line to set B")
                    .font(.kres(11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.84))
                Spacer(minLength: 4)
            }
            Button("Clear") {
                appState.engine.clearABLoop()
            }
            .buttonStyle(.rush)
            .controlSize(.mini)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .modifier(
            LyricsFooterCapsuleSurface(
                onGlass: compact,
                tint: appState.palette.subtleGlassTint,
                reduceTransparency: reduceTransparency
            )
        )
    }

    /// The long footer where it fits, and the short one where it would make the player wider than the screen.
    private func fittedFooter(for doc: LyricDocument) -> some View {
        let canRead = LyricReading.canRead(doc.lines.map(\.text))
        return ViewThatFits(in: .horizontal) {
            if !compact {
                lyricsFooter(for: doc, short: false, canRead: canRead)
            }
            lyricsFooter(for: doc, short: true, canRead: canRead)
            // Rather no source name than one letter of it.
            lyricsFooter(for: doc, short: true, showsSource: false, canRead: canRead)
        }
    }

    @ViewBuilder
    private func lyricsFooter(for doc: LyricDocument, short: Bool, showsSource: Bool = true, canRead: Bool) -> some View {
        let tint = appState.palette.subtleGlassTint

        // Capsules closer together than this would flow into one another.
        GlassEffectContainer(spacing: short ? 0 : 10) {
            HStack(spacing: short ? 6 : 10) {
                sourceAndActionsCapsule(doc: doc, short: short, showsSource: showsSource, tint: tint, canRead: canRead)
                if compact {
                    shareAndMiniPlayerCapsule(tint: tint)
                }
                Spacer(minLength: 4)
            }
            .padding(.horizontal, compact ? 4 : 0)
            .padding(.bottom, 2)
            .opacity(compact || isHoveringFooter ? 1.0 : 0.74)
            .animation(RustGlassTuning.snap(reduceMotion: reduceMotion), value: isHoveringFooter)
            .onHover { hovering in
                isHoveringFooter = hovering
            }
        }
    }

    private func sourceAndActionsCapsule(doc: LyricDocument, short: Bool, showsSource: Bool, tint: Color, canRead: Bool) -> some View {
        let revealDetails = isHoveringFooter && showsSource
        return HStack(spacing: short ? 2 : 4) {
            sourceStatusLabel(doc: doc, short: short, showsSource: revealDetails)

            Rectangle()
                .fill(Color.white.opacity(0.16))
                .frame(width: 0.75, height: 12)
                .padding(.horizontal, 2)

            RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Reload Lyrics") {
                appState.refreshLyrics()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.kres(.caption, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.84))
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
            }

            if canRead {
                RustGlassInnerButton(
                    kind: extras.showsReading ? .filled : .subtle,
                    shape: .circle,
                    help: extras.showsReading ? "Hide Pronunciation" : "Show Pronunciation"
                ) {
                    extras.showsReading.toggle()
                } label: {
                    footerIcon("character.phonetic", isOn: extras.showsReading)
                }
            }

            translationFooterButton
        }
        // In the side panel a long source name gives way, so the panel keeps its width.
        .fixedSize(horizontal: !short, vertical: false)
        .padding(.leading, revealDetails ? 10 : 8)
        .padding(.trailing, 3)
        .padding(.vertical, 2)
        .modifier(LyricsFooterCapsuleSurface(onGlass: compact, tint: tint, reduceTransparency: reduceTransparency))
    }

    @ViewBuilder
    private func sourceStatusLabel(doc: LyricDocument, short: Bool, showsSource: Bool) -> some View {
        let kindLabel = doc.isWordSynced ? "Word-Synced" : (doc.isSynced ? "Synced" : "Plain")
        let summary = "\(doc.source.rawValue) · \(kindLabel)"
        Image(systemName: doc.isWordSynced ? "waveform" : "text.quote")
            .font(.kres(.micro, weight: .semibold))
            .foregroundStyle(appState.accent)
            .help(Text(verbatim: summary))
            .accessibilityLabel(Text(verbatim: summary))
            .accessibilityHidden(showsSource)
        if showsSource {
            Text(doc.source.rawValue)
                .font(.kres(11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.90))
                .lineLimit(1)
                .help(Text(verbatim: summary))
                .transition(.opacity.combined(with: .move(edge: .leading)))
            if !short {
                Text(verbatim: "· \(kindLabel)")
                    .font(.kres(11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                    .transition(.opacity)
            }
        }
    }

    private var translationFooterButton: some View {
        RustGlassInnerButton(
            kind: extras.showsTranslation ? .filled : .subtle,
            shape: .circle,
            help: extras.showsTranslation ? "Hide Translation" : "Translate Lyrics"
        ) {
            extras.showsTranslation.toggle()
        } label: {
            if extras.isTranslating {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 24, height: 24)
            } else {
                footerIcon("translate", isOn: extras.showsTranslation)
            }
        }
    }

    private func shareAndMiniPlayerCapsule(tint: Color) -> some View {
        HStack(spacing: 2) {
            RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Share Lyrics as a Card or Clip") {
                appState.shareLyrics(line: activeLineIndex)
            } label: {
                footerIcon("square.and.arrow.up", isOn: false)
            }
            if AppFeature.miniPlayer.isAvailable() {
                RustGlassInnerButton(
                    kind: appState.isMiniPlayerVisible ? .filled : .subtle,
                    shape: .circle,
                    help: appState.isMiniPlayerVisible ? "Hide Mini Player" : "Mini Player"
                ) {
                    appState.toggleMiniPlayer()
                } label: {
                    footerIcon("macwindow.on.rectangle", isOn: appState.isMiniPlayerVisible)
                }
            }
        }
        .padding(3)
        .modifier(LyricsFooterCapsuleSurface(onGlass: compact, tint: tint, reduceTransparency: reduceTransparency))
    }

    private func footerIcon(_ name: String, isOn: Bool) -> some View {
        Image(systemName: name)
            .font(.kres(.caption, weight: .semibold))
            // Dark on a white circle, because the accent can be close to the color of the glass.
            .foregroundStyle(isOn ? .black.opacity(0.82) : .white.opacity(0.84))
            .frame(width: 24, height: 24)
            .background { if isOn { Circle().fill(.white.opacity(0.9)).padding(1.5) } }
            .contentShape(Circle())
    }

    /// O(log N) binary search for the latest line whose `startMs <= ms`.
    nonisolated static func activeLineIndex(in lines: [LyricLine], atMs ms: Int) -> Int? {
        guard !lines.isEmpty else { return nil }
        var low = 0
        var high = lines.count - 1
        var result: Int?

        while low <= high {
            let mid = low + (high - low) / 2
            if lines[mid].startMs <= ms {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }
}

private struct LyricsFooterCapsuleSurface: ViewModifier {
    let onGlass: Bool
    let tint: Color
    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        if onGlass {
            content
                .background(Color.white.opacity(reduceTransparency ? 0.14 : 0.09), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth)
                }
        } else {
            content
                .rustGlassMaterial(
                    .clear,
                    in: Capsule(),
                    tint: tint,
                    interactive: false,
                    reduceTransparency: reduceTransparency,
                    castsShadow: false
                )
        }
    }
}
