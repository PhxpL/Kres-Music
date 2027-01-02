import RushCore
import SwiftUI

struct LyricLineRow: View {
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
    var blurUnfocused: Bool = false
    var isInABLoop: Bool = false
    var loopAccent: Color = .white

    @State private var isHovered = false

    /// 1 on a Mac, and more or less with the text size setting of an iPhone or iPad.
    @ScaledMetric(relativeTo: .title) private var textPercent: CGFloat = 100
    private var textScale: CGFloat { textPercent / 100 }

    private var fontSize: CGFloat { ((compact ? 21 : 30) * textScale).rounded() }
    private var extraFontSize: CGFloat { ((compact ? 13 : 17) * textScale).rounded() }
    private var backingFontSize: CGFloat { ((compact ? 12.5 : 15.5) * textScale).rounded() }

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

        VStack(alignment: horizontalAlignment, spacing: line.isBackgroundOnly ? 0 : 2) {
            if !line.isBackgroundOnly {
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
            }

            if let bg = line.displayBackgroundText {
                // Small, thin, parenthesis-free backing vocal tucked between main lyric lines.
                Text(bg)
                    .font(.system(size: backingFontSize, weight: isActive ? .regular : .light))
                    .foregroundStyle(.white.opacity(
                        isActive
                            ? (contrast == .increased ? 0.86 : 0.68)
                            : (contrast == .increased ? 0.70 : max(0.36, focusOpacity * 0.74))
                    ))
                    .multilineTextAlignment(line.alignment == .trailing ? .trailing : .leading)
                    .padding(.top, line.isBackgroundOnly ? 0 : 1)
                    .padding(.leading, horizontalAlignment == .leading && !line.isBackgroundOnly ? 2 : 0)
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
                .padding(.top, 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .padding(.leading, isInABLoop ? 10 : 0)
        .overlay(alignment: .leading) {
            if isInABLoop {
                Capsule(style: .continuous)
                    .fill(loopAccent)
                    .frame(width: 3)
                    .padding(.vertical, 3)
            }
        }
        .modifier(UnfocusedLyricBlur(isEnabled: blurUnfocused && isSynced, isFocused: isActive || isHovered))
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

private struct UnfocusedLyricBlur: ViewModifier {
    let isEnabled: Bool
    let isFocused: Bool

    func body(content: Content) -> some View {
        if isEnabled {
            content.blur(radius: isFocused ? 0 : 1.8)
        } else {
            content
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
    @Environment(\.rushBatterySaver) private var batterySaver

    var body: some View {
        if line.alignment == .instrumental || line.isWordSynced {
            let interval = RushMotion.frameInterval(reduceMotion: reduceMotion, batterySaver: batterySaver)
            TimelineView(.animation(minimumInterval: interval, paused: !isPlaying)) { context in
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

struct ActiveLineTracker: ViewModifier {
    let doc: LyricDocument
    let appState: AppState
    @Binding var index: Int?

    struct SyncKey: Equatable {
        let doc: LyricDocument
        let isPlaying: Bool
        let offsetMs: Int
        let rateHundredths: Int
        let seekRevision: UInt64
    }

    func body(content: Content) -> some View {
        let key = SyncKey(doc: doc, appState: appState)
        content.task(id: key) {
            await trackLines(for: key)
        }
    }

    @MainActor
    private func trackLines(for key: SyncKey) async {
        while !Task.isCancelled {
            let nowPos = appState.engine.interpolatedPosition(at: Date()) + appState.sungOffsetSeconds
            let nowMs = Int((nowPos * 1000.0).rounded())
            let active = WordSyncedLyricsView.activeLineIndex(in: doc.lines, atMs: nowMs)
            if index != active {
                index = active
            }
            guard key.isPlaying else { return }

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

extension ActiveLineTracker.SyncKey {
    @MainActor
    init(doc: LyricDocument, appState: AppState) {
        self.init(
            doc: doc,
            isPlaying: appState.engine.isPlaying,
            offsetMs: Int((appState.sungOffsetSeconds * 1000.0).rounded()),
            rateHundredths: Int((appState.engine.playbackRate * 100.0).rounded()),
            seekRevision: appState.engine.seekRevision
        )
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
