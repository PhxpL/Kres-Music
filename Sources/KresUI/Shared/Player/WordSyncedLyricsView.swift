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
    private func lyricsScrollContent(doc: LyricDocument, activeIndex: Int?, offsetSeconds: Double, isPlaying: Bool) -> some View {
        let extraLines = extras.lines(for: doc)
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: compact ? 16 : 24) {
                    Color.clear.frame(height: compact ? 36 : 72)

                    ForEach(doc.lines.indices, id: \.self) { idx in
                        let line = doc.lines[idx]
                        let isActive = idx == activeIndex
                        let isPast = activeIndex != nil && idx < activeIndex!
                        let distance = abs(idx - (activeIndex ?? 0))
                        LyricLineRow(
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
                            reduceMotion: reduceMotion
                        )
                        .id(line.id)
                        .contentShape(Rectangle())
                        // One stop for VoiceOver per line.
                        .accessibilityElement(children: .combine)
                        .onTapGesture {
                            seek(to: line, in: doc, offsetSeconds: offsetSeconds)
                        }
                        .contextMenu {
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

                    Color.clear.frame(height: compact ? 72 : 140)
                }
                .padding(.horizontal, compact ? 4 : 0)
            }
            // Smooth Apple Music scroll-edge dissolve so lyrics never clip sharply
            .mask(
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
    }

    /// The long footer where it fits, and the short one where it would make the player wider than the screen.
    private func fittedFooter(for doc: LyricDocument) -> some View {
        ViewThatFits(in: .horizontal) {
            if !compact {
                lyricsFooter(for: doc, short: false)
            }
            lyricsFooter(for: doc, short: true)
            // Rather no source name than one letter of it.
            lyricsFooter(for: doc, short: true, showsSource: false)
        }
    }

    @ViewBuilder
    private func lyricsFooter(for doc: LyricDocument, short: Bool, showsSource: Bool = true) -> some View {
        let tint = appState.palette.subtleGlassTint
        let hasOffset = abs(appState.lyricsOffsetSeconds) >= 0.05

        // Capsules closer together than this would flow into one another.
        GlassEffectContainer(spacing: short ? 0 : 10) {
            HStack(spacing: short ? (SystemDevice.isTouch ? 3 : 6) : 10) {
                // Consolidated Source + Reload capsule (zero nested glass)
                HStack(spacing: short ? 3 : 6) {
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

                    if LyricReading.canRead(doc.lines.map(\.text)) {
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
                // In the side panel a long source name gives way, so the panel keeps its width.
                .fixedSize(horizontal: !short, vertical: false)
                .padding(.leading, 11)
                .padding(.trailing, 4)
                .padding(.vertical, 3)
                .modifier(LyricsFooterCapsuleSurface(onGlass: compact, tint: tint, reduceTransparency: reduceTransparency))

                HStack(spacing: 2) {
                    RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Share Lyrics as a Card or Clip") {
                        appState.shareLyrics(line: activeLineIndex)
                    } label: {
                        footerIcon("square.and.arrow.up", isOn: false)
                    }
                    if doc.isSynced, AppFeature.desktopLyrics.isAvailable() {
                        RustGlassInnerButton(
                            kind: appState.isDesktopLyricsVisible ? .filled : .subtle,
                            shape: .circle,
                            help: appState.isDesktopLyricsVisible ? "Hide Desktop Lyrics" : "Show Desktop Lyrics"
                        ) {
                            appState.isDesktopLyricsVisible.toggle()
                        } label: {
                            footerIcon("macwindow.on.rectangle", isOn: appState.isDesktopLyricsVisible)
                        }
                    }
                }
                .padding(3)
                .modifier(LyricsFooterCapsuleSurface(onGlass: compact, tint: tint, reduceTransparency: reduceTransparency))

                if !compact {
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

                Spacer(minLength: SystemDevice.isTouch ? 0 : 4)

                // Consolidated Sync Offset stepper capsule (zero nested glass)
                if doc.isSynced {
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

private struct LyricLineRow: View {
    let line: LyricLine
    let extra: LyricExtras.Line
    let isActive: Bool
    let isPast: Bool
    let distance: Int
    let engine: DualDeckAudioEngine
    let offsetSeconds: Double
    let isPlaying: Bool
    let isSynced: Bool
    let compact: Bool
    let reduceMotion: Bool

    @State private var isHovered = false

    /// 1 on a Mac, and more or less with the text size setting of an iPhone or iPad.
    @ScaledMetric(relativeTo: .title) private var textPercent: CGFloat = 100
    private var textScale: CGFloat { textPercent / 100 }

    private var fontSize: CGFloat { ((compact ? 21 : 30) * textScale).rounded() }
    private var extraFontSize: CGFloat { ((compact ? 13 : 17) * textScale).rounded() }
    private var backingFontSize: CGFloat { ((compact ? 14 : 18) * textScale).rounded() }

    @Environment(\.colorSchemeContrast) private var contrast

    private var focusOpacity: Double {
        guard isSynced else { return 0.90 }
        if isActive { return 1.0 }
        let base: Double
        switch distance {
        case 1: base = isPast ? 0.38 : 0.64
        case 2: base = isPast ? 0.28 : 0.46
        default: base = isPast ? 0.22 : 0.34
        }
        // Bold large text needs 3:1 against the cover colors, and more with Increase Contrast.
        let floor = contrast == .increased ? 0.7 : 0.45
        return isHovered ? min(0.92, max(floor, base) + 0.24) : max(floor, base)
    }

    var body: some View {
        let horizontalAlignment: HorizontalAlignment = line.alignment == .trailing ? .trailing : .leading
        let frameAlignment: Alignment = line.alignment == .trailing ? .trailing : .leading

        VStack(alignment: horizontalAlignment, spacing: 6) {
            if isActive {
                LiveLyricLine(
                    line: line,
                    engine: engine,
                    offsetSeconds: offsetSeconds,
                    isPlaying: isPlaying,
                    fontSize: fontSize,
                    alignment: horizontalAlignment,
                    reduceMotion: reduceMotion
                )
            } else if line.alignment == .instrumental {
                InstrumentalDotsView(startMs: line.startMs, endMs: line.endMs, currentMs: 0, isActive: false)
            } else {
                Text(line.text)
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundStyle(.white.opacity(focusOpacity))
                    .multilineTextAlignment(line.alignment == .trailing ? .trailing : .leading)
            }

            if !extra.isEmpty {
                VStack(alignment: horizontalAlignment, spacing: 3) {
                    if let reading = extra.reading {
                        Text(verbatim: reading)
                            .font(.system(size: extraFontSize, weight: .medium))
                    }
                    if let translation = extra.translation {
                        Text(verbatim: translation)
                            .font(.system(size: extraFontSize, weight: .semibold))
                    }
                }
                // Small text needs more contrast than the large line above it.
                .foregroundStyle(.white.opacity(isActive ? 0.9 : (contrast == .increased ? 0.9 : 0.78)))
                .multilineTextAlignment(line.alignment == .trailing ? .trailing : .leading)
            }

            if let bg = line.backgroundText, !bg.isEmpty {
                Text(bg)
                    .font(.system(size: backingFontSize, weight: .semibold))
                    .foregroundStyle(.white.opacity(isActive ? 0.72 : (contrast == .increased ? 0.7 : 0.45)))
                    .multilineTextAlignment(line.alignment == .trailing ? .trailing : .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .scaleEffect(
            reduceMotion ? 1.0 : (isActive ? 1.0 : (isHovered && isSynced ? 0.992 : 0.975)),
            anchor: line.alignment == .trailing ? .trailing : .leading
        )
        .animation(RustGlassTuning.smooth(reduceMotion: reduceMotion), value: isActive)
        .animation(RustGlassTuning.snap(reduceMotion: reduceMotion), value: isHovered)
        .onHover { hovering in
            guard isSynced else { return }
            isHovered = hovering
        }
    }
}

/// The line being sung, following the music.
struct LiveLyricLine: View {
    let line: LyricLine
    let engine: DualDeckAudioEngine
    let offsetSeconds: Double
    let isPlaying: Bool
    let fontSize: CGFloat
    let alignment: HorizontalAlignment
    let reduceMotion: Bool

    var body: some View {
        if line.alignment == .instrumental || line.isWordSynced {
            TimelineView(.animation(minimumInterval: RushMotion.frameInterval(reduceMotion: reduceMotion), paused: !isPlaying)) { context in
                let currentMs = Int(((engine.interpolatedPosition(at: context.date) + offsetSeconds) * 1000.0).rounded())
                if line.alignment == .instrumental {
                    InstrumentalDotsView(startMs: line.startMs, endMs: line.endMs, currentMs: currentMs, isActive: true)
                } else {
                    WordSweepText(
                        line: line,
                        currentMs: currentMs,
                        fontSize: fontSize,
                        alignment: alignment,
                        reduceMotion: reduceMotion
                    )
                }
            }
        } else {
            Text(line.text)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(alignment.textAlignment)
        }
    }
}

extension HorizontalAlignment {
    var textAlignment: TextAlignment {
        self == .trailing ? .trailing : (self == .center ? .center : .leading)
    }
}

extension View {
    /// Keeps `index` on the line being sung using a one-shot wake task scheduled for the next line boundary,
    /// avoiding continuous 10 Hz polling while holding on a line.
    func trackingActiveLine(of doc: LyricDocument, appState: AppState, index: Binding<Int?>) -> some View {
        modifier(ActiveLineTracker(doc: doc, appState: appState, index: index))
    }
}

private struct ActiveLineTracker: ViewModifier {
    let doc: LyricDocument
    let appState: AppState
    @Binding var index: Int?

    private struct SyncKey: Equatable {
        let lineCount: Int
        let isPlaying: Bool
        let positionBucketMs: Int
        let offsetMs: Int
        let rateHundredths: Int
    }

    func body(content: Content) -> some View {
        let position = appState.engine.position + appState.sungOffsetSeconds
        let key = SyncKey(
            lineCount: doc.lines.count,
            isPlaying: appState.engine.isPlaying,
            positionBucketMs: Int((position * 10.0).rounded()) * 100,
            offsetMs: Int((appState.sungOffsetSeconds * 1000.0).rounded()),
            rateHundredths: Int((appState.engine.playbackRate * 100.0).rounded())
        )
        content.task(id: key) {
            while !Task.isCancelled {
                let nowPos = appState.engine.interpolatedPosition(at: Date()) + appState.sungOffsetSeconds
                let nowMs = Int((nowPos * 1000.0).rounded())
                let active = WordSyncedLyricsView.activeLineIndex(in: doc.lines, atMs: nowMs)
                if index != active {
                    index = active
                }
                guard appState.engine.isPlaying else { return }

                let nextIndex: Int
                if let active {
                    nextIndex = active + 1
                } else if let first = doc.lines.firstIndex(where: { $0.startMs > nowMs }) {
                    nextIndex = first
                } else {
                    return
                }
                guard doc.lines.indices.contains(nextIndex) else { return }

                let rate = max(0.25, Double(appState.engine.playbackRate))
                let deltaSeconds = max(0.05, Double(doc.lines[nextIndex].startMs - nowMs) / 1000.0 / rate)
                try? await Task.sleep(for: .seconds(min(deltaSeconds, 10.0)))
            }
        }
    }
}

struct InstrumentalDotsView: View {
    let startMs: Int
    let endMs: Int
    let currentMs: Int
    let isActive: Bool

    var body: some View {
        let span = max(1, endMs - startMs)
        let progress = isActive ? min(1.0, max(0.0, Double(currentMs - startMs) / Double(span))) : 0.0

        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { idx in
                let threshold = Double(idx + 1) / 3.0
                let dotProgress = min(1.0, max(0.0, (progress - Double(idx) / 3.0) * 3.0))
                let active = isActive && (progress >= threshold || dotProgress > 0.1)
                Circle()
                    .fill(.white.opacity(active ? (0.45 + 0.55 * dotProgress) : 0.25))
                    .frame(width: 9, height: 9)
                    .scaleEffect(active ? 1.15 : 0.95)
            }
        }
        .padding(.vertical, 6)
    }
}

struct WordSweepText: View {
    let line: LyricLine
    let currentMs: Int
    let fontSize: CGFloat
    let alignment: HorizontalAlignment
    let reduceMotion: Bool

    @Environment(\.colorSchemeContrast) private var contrast
    /// Large bold words need 3:1 against the cover's colors, and more with Increase Contrast.
    private var unsungOpacity: Double { contrast == .increased ? 0.7 : 0.5 }

    var body: some View {
        let baseFont = Font.system(size: fontSize, weight: .bold)
        WrappingHStack(
            horizontalSpacing: max(7, fontSize * 0.24),
            verticalSpacing: max(4, fontSize * 0.13),
            alignment: alignment,
            contentKey: "\(fontSize) \(line.text)"
        ) {
            ForEach(Array(line.wordGroups.enumerated()), id: \.offset) { _, wordSyllables in
                HStack(spacing: 0) {
                    ForEach(wordSyllables) { syl in
                        let progress = syl.progress(atMs: currentMs)

                        if progress >= 1.0 {
                            Text(syl.text)
                                .font(baseFont)
                                .foregroundStyle(.white)
                        } else if progress <= 0.0 {
                            Text(syl.text)
                                .font(baseFont)
                                .foregroundStyle(.white.opacity(unsungOpacity))
                        } else {
                            Text(syl.text)
                                .font(baseFont)
                                .foregroundStyle(.white.opacity(unsungOpacity))
                                .overlay {
                                    Text(syl.text)
                                        .font(baseFont)
                                        .foregroundStyle(.white)
                                        .mask(alignment: .leading) {
                                            Rectangle()
                                                .scaleEffect(x: max(0.001, progress), y: 1, anchor: .leading)
                                        }
                                }
                                .offset(y: reduceMotion ? 0 : -1.5)
                        }
                    }
                }
                .layoutValue(key: EndsWithSpace.self, value: wordSyllables.last?.trailingSpace ?? true)
            }
        }
        // VoiceOver reads the line, not one word after another.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: line.text))
    }
}

/// Thai, Chinese and Japanese words follow each other without a gap.
private struct EndsWithSpace: LayoutValueKey {
    static let defaultValue = true
}

private struct WrappingHStack: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat
    var alignment: HorizontalAlignment = .leading
    /// What the word widths depend on. The sweep only recolours, so they stay measured.
    var contentKey: String

    struct CacheData {
        var maxWidth: CGFloat = -1
        var contentKey = ""
        var sizes: [CGSize] = []
    }

    func makeCache(subviews: Subviews) -> CacheData {
        CacheData()
    }

    // The default rebuilds the cache on every frame of the sweep.
    func updateCache(_ cache: inout CacheData, subviews: Subviews) {}

    private func measuredSizes(for subviews: Subviews, maxWidth: CGFloat, cache: inout CacheData) -> [CGSize] {
        if cache.maxWidth == maxWidth && cache.contentKey == contentKey && cache.sizes.count == subviews.count {
            return cache.sizes
        }
        let proposal = ProposedViewSize(width: maxWidth, height: nil)
        var sizes: [CGSize] = []
        sizes.reserveCapacity(subviews.count)
        for subview in subviews {
            sizes.append(subview.sizeThatFits(proposal))
        }
        cache.maxWidth = maxWidth
        cache.contentKey = contentKey
        cache.sizes = sizes
        return sizes
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout CacheData) -> CGSize {
        let maxWidth = proposal.width ?? 500
        let sizes = measuredSizes(for: subviews, maxWidth: maxWidth, cache: &cache)
        let rows = rows(of: subviews, sizes: sizes, maxWidth: maxWidth)
        let height = rows.reduce(CGFloat(0)) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * verticalSpacing
        return CGSize(width: maxWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout CacheData) {
        let maxWidth = bounds.width
        let sizes = measuredSizes(for: subviews, maxWidth: maxWidth, cache: &cache)
        var y = bounds.minY
        for row in rows(of: subviews, sizes: sizes, maxWidth: maxWidth) {
            let spare = max(0, maxWidth - row.width)
            var x = bounds.minX + (alignment == .trailing ? spare : (alignment == .center ? spare / 2 : 0))
            for index in row.items {
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sizes[index]))
                x += sizes[index].width + gap(after: subviews[index])
            }
            y += row.height + verticalSpacing
        }
    }

    private struct Row {
        var items: Range<Int>
        var width: CGFloat
        var height: CGFloat
    }

    private func gap(after subview: LayoutSubview) -> CGFloat {
        subview[EndsWithSpace.self] ? horizontalSpacing : 0
    }

    private func rows(of subviews: Subviews, sizes: [CGSize], maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        for index in subviews.indices {
            let size = sizes[index]
            if var row = rows.last {
                let width = row.width + gap(after: subviews[index - 1]) + size.width
                if width <= maxWidth {
                    row.items = row.items.lowerBound..<(index + 1)
                    row.width = width
                    row.height = max(row.height, size.height)
                    rows[rows.count - 1] = row
                    continue
                }
            }
            rows.append(Row(items: index..<(index + 1), width: size.width, height: size.height))
        }
        return rows
    }
}
