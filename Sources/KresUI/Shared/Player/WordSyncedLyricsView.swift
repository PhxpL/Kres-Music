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
                        offsetSeconds: appState.lyricsOffsetSeconds,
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

    private func seek(to line: LyricLine, in doc: LyricDocument, offsetSeconds: Double) {
        guard doc.isSynced else { return }
        appState.engine.seek(to: line.seekTime(offsetSeconds: offsetSeconds))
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
                            blurUnfocused: shouldBlurUnfocused
                        )
                    }

                    Color.clear.frame(height: compact ? 72 : 140)
                }
                .padding(.horizontal, compact ? 4 : 0)
            }
            // Smooth scroll-edge dissolve so lyrics never clip sharply
            .mask(scrollEdgeFadeMask)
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

    private var scrollEdgeFadeMask: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .black, location: compact ? 0.06 : 0.08),
                .init(color: .black, location: compact ? 0.89 : 0.85),
                .init(color: .clear, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func lyricLineRowView(
        doc: LyricDocument,
        extraLines: [LyricExtras.Line],
        idx: Int,
        activeIndex: Int?,
        isPlaying: Bool,
        blurUnfocused: Bool
    ) -> some View {
        let offsetSeconds = doc.isSynced ? appState.lyricsOffsetSeconds : 0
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
        .contentShape(Rectangle())
        // One stop for VoiceOver per line.
        .accessibilityElement(children: .combine)
        .onTapGesture {
            seek(to: line, in: doc, offsetSeconds: offsetSeconds)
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
        .accessibilityAction { seek(to: line, in: doc, offsetSeconds: offsetSeconds) }
        .accessibilityHint(doc.isSynced ? "Seek to this line" : "")
    }

    private var abLoopStatusBanner: some View {
        let loop = appState.engine.abLoop
        return HStack(spacing: 8) {
            Image(systemName: "repeat")
                .font(.system(size: 11, weight: .semibold))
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
        let hasOffset = abs(appState.lyricsOffsetSeconds) >= 0.05

        // Capsules closer together than this would flow into one another.
        GlassEffectContainer(spacing: short ? 0 : 10) {
            HStack(spacing: short ? (SystemDevice.isTouch ? 3 : 6) : 10) {
                sourceAndActionsCapsule(doc: doc, short: short, showsSource: showsSource, tint: tint, canRead: canRead)
                shareAndMiniPlayerCapsule(tint: tint)
                if !compact {
                    fullScreenFooterButton(tint: tint)
                }
                Spacer(minLength: SystemDevice.isTouch ? 0 : 4)
                if doc.isSynced {
                    timingOffsetCapsule(short: short, hasOffset: hasOffset, tint: tint)
                }
            }
            .padding(.horizontal, compact ? 4 : 0)
            .padding(.bottom, 2)
            .opacity(compact || isHoveringFooter || hasOffset ? 1.0 : 0.74)
            .animation(RustGlassTuning.snap(reduceMotion: reduceMotion), value: isHoveringFooter)
            .onHover { hovering in
                isHoveringFooter = hovering
            }
        }
    }

    private func sourceAndActionsCapsule(doc: LyricDocument, short: Bool, showsSource: Bool, tint: Color, canRead: Bool) -> some View {
        HStack(spacing: short ? 3 : 6) {
            sourceStatusLabel(doc: doc, short: short, showsSource: showsSource)

            Rectangle()
                .fill(Color.white.opacity(0.16))
                .frame(width: 0.75, height: 14)
                .padding(.horizontal, short ? 0 : 4)

            RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Reload Lyrics") {
                appState.refreshLyrics()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.84))
                    .frame(width: 28, height: 28)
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
        .padding(.leading, 11)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .modifier(LyricsFooterCapsuleSurface(onGlass: compact, tint: tint, reduceTransparency: reduceTransparency))
    }

    @ViewBuilder
    private func sourceStatusLabel(doc: LyricDocument, short: Bool, showsSource: Bool) -> some View {
        Image(systemName: doc.isWordSynced ? "waveform" : "text.quote")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(appState.accent)
            .help(Text(verbatim: doc.source.rawValue))
            .accessibilityLabel(Text(verbatim: doc.source.rawValue))
            .accessibilityHidden(showsSource)
        if showsSource {
            Text(doc.source.rawValue)
                .font(.kres(11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.90))
                .lineLimit(1)
                .help(Text(verbatim: doc.source.rawValue))
        }
        if !short {
            Text(doc.isWordSynced ? "· Word-Synced" : (doc.isSynced ? "· Synced" : "· Plain"))
                .font(.kres(11, weight: .medium))
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(1)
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
                    .frame(width: 28, height: 28)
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

    private func fullScreenFooterButton(tint: Color) -> some View {
        RustGlassInnerButton(
            kind: appState.isCoverLyricsFullScreen ? .filled : .subtle,
            shape: .circle,
            help: "Full Screen (Cover & Lyrics) · Press Esc to exit"
        ) {
            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                appState.enterCoverLyricsFullScreen()
            }
            RushHaptics.alignment()
        } label: {
            footerIcon("arrow.up.left.and.arrow.down.right", isOn: appState.isCoverLyricsFullScreen)
        }
        .padding(3)
        .modifier(LyricsFooterCapsuleSurface(onGlass: compact, tint: tint, reduceTransparency: reduceTransparency))
    }

    private func timingOffsetCapsule(short: Bool, hasOffset: Bool, tint: Color) -> some View {
        HStack(spacing: 2) {
            RustGlassInnerButton(kind: .subtle, shape: .capsule, help: "Earlier by 0.2s") {
                appState.lyricsOffsetSeconds -= 0.2
            } label: {
                timingStep("-0.2s", symbol: "minus", short: short)
            }

            Rectangle()
                .fill(Color.white.opacity(0.15))
                .frame(width: 0.75, height: 11)

            RustGlassInnerButton(
                kind: hasOffset ? .filled : .subtle,
                shape: .capsule,
                help: "Reset Timing Offset"
            ) {
                appState.lyricsOffsetSeconds = 0
            } label: {
                Text(String(format: "%+.1fs", appState.lyricsOffsetSeconds))
                    .font(.kres(11, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(hasOffset ? .white : .white.opacity(0.68))
                    .padding(.horizontal, short ? 3 : 8)
                    .padding(.vertical, 4.5)
                    .contentShape(Capsule())
            }

            Rectangle()
                .fill(Color.white.opacity(0.15))
                .frame(width: 0.75, height: 11)

            RustGlassInnerButton(kind: .subtle, shape: .capsule, help: "Later by 0.2s") {
                appState.lyricsOffsetSeconds += 0.2
            } label: {
                timingStep("+0.2s", symbol: "plus", short: short)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .modifier(LyricsFooterCapsuleSurface(onGlass: compact, tint: tint, reduceTransparency: reduceTransparency))
    }

    @ViewBuilder
    private func timingStep(_ text: String, symbol: String, short: Bool) -> some View {
        Group {
            if short {
                Image(systemName: symbol)
                    .frame(width: 26, height: 22)
            } else {
                Text(verbatim: text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
            }
        }
        .font(.kres(11, weight: .semibold))
        .foregroundStyle(.white.opacity(0.84))
        .contentShape(Capsule())
    }

    private func footerIcon(_ name: String, isOn: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 12, weight: .semibold))
            // Dark on a white circle, because the accent can be close to the color of the glass.
            .foregroundStyle(isOn ? .black.opacity(0.82) : .white.opacity(0.84))
            .frame(width: 28, height: 28)
            .background { if isOn { Circle().fill(.white.opacity(0.9)).padding(2) } }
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
