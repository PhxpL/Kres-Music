import KresCoreBindings
import RushCore
import SwiftUI

struct WordSyncedLyricsView: View {
    var compact: Bool = false

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @State private var isHoveringFooter = false
    @State private var rustCore = RustCoreBridge.shared
    @State private var isTranslating = false
    @State private var isShowingTranslation = false
    @State private var translatedLines: [FfiLyricLine]?
    @State private var translationStatus: String?
    @State private var translationTask: Task<Void, Never>?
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
                    let isPlaying = appState.engine.isPlaying
                    let offsetSeconds = appState.lyricsOffsetSeconds
                    // The word sweep redraws every frame inside the active row. The list around it
                    // is only rebuilt when the line changes, which a 10Hz clock watches for.
                    lyricsScrollContent(doc: doc, activeIndex: activeLineIndex, offsetSeconds: offsetSeconds, isPlaying: isPlaying)
                        .background {
                            TimelineView(.animation(minimumInterval: 1.0 / 10.0, paused: !isPlaying)) { context in
                                let position = appState.engine.interpolatedPosition(at: context.date) + offsetSeconds
                                let index = Self.activeLineIndex(in: doc.lines, atMs: Int((position * 1000.0).rounded()))
                                Color.clear
                                    .onChange(of: index, initial: true) { _, new in activeLineIndex = new }
                            }
                        }
                } else {
                    lyricsScrollContent(doc: doc, activeIndex: nil, offsetSeconds: 0, isPlaying: false)
                }

                if let status = translationStatus, !status.isEmpty {
                    Text(status)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }

                lyricsFooter(for: doc)
            } else {
                Spacer()
                ContentUnavailableView(
                    "No Lyrics Available",
                    systemImage: "quote.bubble",
                    description: Text("No synced or plain lyrics were found for this track.")
                )
                Spacer()
            }
        }
        .onChange(of: appState.engine.currentTrack?.id) { _, _ in
            resetTranslationState()
        }
        .onChange(of: appState.currentLyrics) { _, _ in
            resetTranslationState()
        }
        .onDisappear {
            translationTask?.cancel()
            translationTask = nil
        }
    }

    private func seek(to line: LyricLine, in doc: LyricDocument, offsetSeconds: Double) {
        guard doc.isSynced else { return }
        appState.engine.seek(to: line.seekTime(offsetSeconds: offsetSeconds))
        RushHaptics.alignment()
    }

    private func resetTranslationState() {
        translationTask?.cancel()
        translationTask = nil
        isTranslating = false
        isShowingTranslation = false
        translatedLines = nil
        translationStatus = nil
    }

    @MainActor
    @ViewBuilder
    private func lyricsScrollContent(doc: LyricDocument, activeIndex: Int?, offsetSeconds: Double, isPlaying: Bool) -> some View {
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
                            line: displayedLine(for: line, at: idx),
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
                        .onTapGesture {
                            seek(to: line, in: doc, offsetSeconds: offsetSeconds)
                        }
                        .accessibilityAddTraits(doc.isSynced ? .isButton : [])
                        .accessibilityAction { seek(to: line, in: doc, offsetSeconds: offsetSeconds) }
                        .accessibilityHint(doc.isSynced ? "Seek to this line" : "")
                    }

                    Color.clear.frame(height: compact ? 72 : 140)
                }
                .padding(.horizontal, compact ? 4 : 10)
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
            .onChange(of: activeIndex) { _, newIdx in
                guard let newIdx, newIdx < doc.lines.count else { return }
                withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                    proxy.scrollTo(doc.lines[newIdx].id, anchor: .center)
                }
            }
        }
    }

    @ViewBuilder
    private func lyricsFooter(for doc: LyricDocument) -> some View {
        let tint = appState.palette.subtleGlassTint
        let hasOffset = abs(appState.lyricsOffsetSeconds) >= 0.05

        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                // Consolidated Source + Reload capsule (zero nested glass)
                HStack(spacing: 6) {
                    Image(systemName: doc.isWordSynced ? "waveform" : "text.quote")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(appState.palette.accent)
                    Text(doc.source.rawValue)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.90))
                        .lineLimit(1)
                    if !compact {
                        Text(doc.isWordSynced ? "· Word-Synced" : (doc.isSynced ? "· Synced" : "· Plain"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                    }

                    Rectangle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 0.75, height: 14)
                        .padding(.horizontal, 4)

                    RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Reload Lyrics") {
                        isShowingTranslation = false
                        translatedLines = nil
                        translationStatus = nil
                        appState.refreshLyrics()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.84))
                            .frame(width: 28, height: 28)
                            .contentShape(Circle())
                    }

                    RustGlassInnerButton(
                        kind: isShowingTranslation ? .filled : .subtle,
                        shape: .circle,
                        help: isShowingTranslation ? "Show Original Lyrics" : "Translate Lyrics"
                    ) {
                        toggleTranslation(for: doc)
                    } label: {
                        if isTranslating {
                            ProgressView()
                                .controlSize(.mini)
                                .frame(width: 28, height: 28)
                        } else {
                            Image(systemName: "translate")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(isShowingTranslation ? appState.palette.accent : .white.opacity(0.84))
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 11)
                .padding(.trailing, 4)
                .padding(.vertical, 3)
                .modifier(LyricsFooterCapsuleSurface(onGlass: compact, tint: tint, reduceTransparency: reduceTransparency))

                Spacer(minLength: 4)

                // Consolidated Sync Offset stepper capsule (zero nested glass)
                if doc.isSynced {
                    HStack(spacing: 2) {
                        RustGlassInnerButton(kind: .subtle, shape: .capsule, help: "Earlier by 0.2s") {
                            appState.lyricsOffsetSeconds -= 0.2
                        } label: {
                            Text("-0.2s")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.84))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4.5)
                                .contentShape(Capsule())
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
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(hasOffset ? .white : .white.opacity(0.68))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4.5)
                                .contentShape(Capsule())
                        }

                        Rectangle()
                            .fill(Color.white.opacity(0.15))
                            .frame(width: 0.75, height: 11)

                        RustGlassInnerButton(kind: .subtle, shape: .capsule, help: "Later by 0.2s") {
                            appState.lyricsOffsetSeconds += 0.2
                        } label: {
                            Text("+0.2s")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.84))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4.5)
                                .contentShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
                    .modifier(LyricsFooterCapsuleSurface(onGlass: compact, tint: tint, reduceTransparency: reduceTransparency))
                }
            }
            .padding(.horizontal, compact ? 4 : 10)
            .padding(.bottom, 2)
            .opacity(compact || isHoveringFooter || hasOffset ? 1.0 : 0.74)
            .animation(RustGlassTuning.snap(reduceMotion: reduceMotion), value: isHoveringFooter)
            .onHover { hovering in
                isHoveringFooter = hovering
            }
        }
    }

    private func displayedLine(for line: LyricLine, at idx: Int) -> LyricLine {
        guard isShowingTranslation,
              let tLines = translatedLines,
              idx < tLines.count else { return line }
        return LyricLine(
            id: line.id,
            startMs: line.startMs,
            endMs: line.endMs,
            text: tLines[idx].text,
            syllables: [],
            backgroundText: line.backgroundText,
            alignment: line.alignment
        )
    }

    private func toggleTranslation(for doc: LyricDocument) {
        if isShowingTranslation {
            if reduceMotion {
                isShowingTranslation = false
            } else {
                withAnimation(RustGlassTuning.snap(reduceMotion: false)) {
                    isShowingTranslation = false
                }
            }
            return
        }
        if translatedLines != nil {
            if reduceMotion {
                isShowingTranslation = true
            } else {
                withAnimation(RustGlassTuning.snap(reduceMotion: false)) {
                    isShowingTranslation = true
                }
            }
            return
        }
        guard !isTranslating else { return }
        isTranslating = true
        let targetLang = Locale.current.language.languageCode?.identifier ?? "en"
        let ffiDoc = FfiLyricsDocument(
            provider: doc.source.rawValue,
            syncType: doc.isWordSynced ? "word" : (doc.isSynced ? "line" : "plain"),
            lines: doc.lines.map { line in
                FfiLyricLine(
                    timeMs: UInt64(max(0, line.startMs)),
                    endMs: UInt64(max(0, line.endMs)),
                    text: line.text,
                    isBackground: false,
                    words: []
                )
            }
        )
        let trackId = appState.engine.currentTrack?.id
        translationTask?.cancel()
        translationTask = Task {
            do {
                if let result = try await rustCore.translateLyrics(document: ffiDoc, targetLang: targetLang),
                   !Task.isCancelled,
                   appState.engine.currentTrack?.id == trackId {
                    translatedLines = result.lines
                    isShowingTranslation = !result.alreadyInTargetLang
                    translationStatus = result.alreadyInTargetLang ? "Already in \(targetLang)" : nil
                }
            } catch {
                if !Task.isCancelled {
                    translationStatus = error.localizedDescription
                }
            }
            if !Task.isCancelled {
                isTranslating = false
            }
        }
    }

    /// O(log N) binary search for the latest line whose `startMs <= ms`.
    static func activeLineIndex(in lines: [LyricLine], atMs ms: Int) -> Int? {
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

    private var fontSize: CGFloat {
        compact ? 21 : 30
    }

    private var backingFontSize: CGFloat {
        compact ? 14 : 18
    }

    private var focusOpacity: Double {
        guard isSynced else { return 0.90 }
        if isActive { return 1.0 }
        let base: Double
        switch distance {
        case 1: base = isPast ? 0.38 : 0.64
        case 2: base = isPast ? 0.28 : 0.46
        default: base = isPast ? 0.22 : 0.34
        }
        return isHovered ? min(0.92, base + 0.24) : base
    }

    var body: some View {
        let horizontalAlignment: HorizontalAlignment = line.alignment == .trailing ? .trailing : .leading
        let frameAlignment: Alignment = line.alignment == .trailing ? .trailing : .leading

        VStack(alignment: horizontalAlignment, spacing: 6) {
            if line.alignment == .instrumental {
                if isActive {
                    TimelineView(.animation(minimumInterval: RushMotion.frameInterval(reduceMotion: reduceMotion), paused: !isPlaying)) { context in
                        let currentMs = Int(((engine.interpolatedPosition(at: context.date) + offsetSeconds) * 1000.0).rounded())
                        InstrumentalDotsView(
                            startMs: line.startMs,
                            endMs: line.endMs,
                            currentMs: currentMs,
                            isActive: true
                        )
                    }
                } else {
                    InstrumentalDotsView(
                        startMs: line.startMs,
                        endMs: line.endMs,
                        currentMs: 0,
                        isActive: false
                    )
                }
            } else if isActive && line.isWordSynced {
                // Split into words once, not on every frame.
                let wordGroups = line.wordGroups
                TimelineView(.animation(minimumInterval: RushMotion.frameInterval(reduceMotion: reduceMotion), paused: !isPlaying)) { context in
                    let currentMs = Int(((engine.interpolatedPosition(at: context.date) + offsetSeconds) * 1000.0).rounded())
                    WordSweepText(
                        wordGroups: wordGroups,
                        text: line.text,
                        currentMs: currentMs,
                        fontSize: fontSize,
                        alignment: line.alignment,
                        reduceMotion: reduceMotion
                    )
                }
            } else {
                Text(line.text)
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundStyle(.white.opacity(focusOpacity))
                    .multilineTextAlignment(line.alignment == .trailing ? .trailing : .leading)
            }

            if let bg = line.backgroundText, !bg.isEmpty {
                Text(bg)
                    .font(.system(size: backingFontSize, weight: .semibold))
                    .foregroundStyle(.white.opacity(isActive ? 0.72 : 0.32))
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

private struct InstrumentalDotsView: View {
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

private struct WordSweepText: View {
    let wordGroups: [[LyricSyllable]]
    let text: String
    let currentMs: Int
    let fontSize: CGFloat
    let alignment: LyricAlignment
    let reduceMotion: Bool

    var body: some View {
        let baseFont = Font.system(size: fontSize, weight: .bold)
        WrappingHStack(
            horizontalSpacing: 7,
            verticalSpacing: 4,
            alignment: alignment == .trailing ? .trailing : .leading,
            contentKey: "\(fontSize) \(text)"
        ) {
            ForEach(Array(wordGroups.enumerated()), id: \.offset) { _, wordSyllables in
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
                                .foregroundStyle(.white.opacity(0.42))
                        } else {
                            Text(syl.text)
                                .font(baseFont)
                                .foregroundStyle(.white.opacity(0.42))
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
            }
        }
    }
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
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for size in sizes {
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout CacheData) {
        let maxWidth = bounds.width
        let sizes = measuredSizes(for: subviews, maxWidth: maxWidth, cache: &cache)
        var rows: [[(subview: LayoutSubview, size: CGSize)]] = []
        var currentRow: [(subview: LayoutSubview, size: CGSize)] = []
        var rowWidth: CGFloat = 0

        for (index, subview) in subviews.enumerated() {
            let size = sizes[index]
            let addedWidth = currentRow.isEmpty ? size.width : (horizontalSpacing + size.width)
            if rowWidth + addedWidth > maxWidth && !currentRow.isEmpty {
                rows.append(currentRow)
                currentRow = [(subview, size)]
                rowWidth = size.width
            } else {
                currentRow.append((subview, size))
                rowWidth += addedWidth
            }
        }
        if !currentRow.isEmpty {
            rows.append(currentRow)
        }

        var y = bounds.minY
        for row in rows {
            let totalWidth = row.reduce(CGFloat(0)) { $0 + $1.size.width }
                + CGFloat(max(0, row.count - 1)) * horizontalSpacing
            let rowHeight = row.reduce(CGFloat(0)) { max($0, $1.size.height) }
            var x: CGFloat = alignment == .trailing ? max(bounds.minX, bounds.maxX - totalWidth) : bounds.minX
            for item in row {
                item.subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(item.size))
                x += item.size.width + horizontalSpacing
            }
            y += rowHeight + verticalSpacing
        }
    }
}
