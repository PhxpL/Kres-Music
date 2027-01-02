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

    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let attenuatedOpacity = contrast == .increased ? 0.88 : 0.76
        content.opacity(isEnabled && !isFocused ? attenuatedOpacity : 1.0)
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

struct SyllableRunAttribute: TextAttribute, Hashable, Sendable {
    let syllableIndex: Int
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
        let frameAlignment = Alignment(horizontal: alignment, vertical: .center)

        Group {
            if line.syllables.isEmpty {
                Text(verbatim: line.text)
                    .font(baseFont)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(alignment.textAlignment)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: frameAlignment)
            } else {
                let progresses = line.syllables.map { $0.progress(atMs: currentMs) }
                unifiedSyllableText(for: line.syllables)
                    .font(baseFont)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(alignment.textAlignment)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: frameAlignment)
                    .textRenderer(
                        WordSweepTextRenderer(
                            progresses: progresses,
                            unsungOpacity: unsungOpacity,
                            liftOffset: reduceMotion ? 0 : -1.5
                        )
                    )
            }
        }
        // VoiceOver reads the line, not one word after another.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: line.text))
    }

    /// Reconstructs the display string with spaces inserted strictly where `trailingSpace` indicates,
    /// keeping Thai/CJK syllables unspaced while separating spaced words.
    static func renderedString(for line: LyricLine) -> String {
        guard !line.syllables.isEmpty else { return line.text }
        var output = ""
        output.reserveCapacity(line.text.count)
        for (index, syl) in line.syllables.enumerated() {
            output.append(syl.text)
            if syl.trailingSpace && index + 1 < line.syllables.count {
                output.append(" ")
            }
        }
        return output
    }

    private func unifiedSyllableText(for syllables: [LyricSyllable]) -> Text {
        var parts: [Text] = []
        parts.reserveCapacity(syllables.count * 2)
        for (index, syl) in syllables.enumerated() {
            parts.append(
                Text(verbatim: syl.text)
                    .customAttribute(SyllableRunAttribute(syllableIndex: index))
            )
            if syl.trailingSpace && index + 1 < syllables.count {
                parts.append(Text(verbatim: " "))
            }
        }
        return Self.joinTextParts(parts)
    }

    private static func joinTextParts(_ parts: [Text]) -> Text {
        guard !parts.isEmpty else { return Text(verbatim: "") }
        var level = parts
        while level.count > 1 {
            var next: [Text] = []
            next.reserveCapacity((level.count + 1) / 2)
            var idx = 0
            while idx < level.count {
                if idx + 1 < level.count {
                    next.append(Text("\(level[idx])\(level[idx + 1])"))
                } else {
                    next.append(level[idx])
                }
                idx += 2
            }
            level = next
        }
        return level[0]
    }
}

struct WordSweepTextRenderer: TextRenderer {
    let progresses: [Double]
    let unsungOpacity: Double
    let liftOffset: CGFloat

    var displayPadding: EdgeInsets {
        EdgeInsets(top: 3, leading: 0, bottom: 2, trailing: 0)
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        for line in layout {
            for run in line {
                let progress: Double
                if let syllableIndex = run[SyllableRunAttribute.self]?.syllableIndex,
                   progresses.indices.contains(syllableIndex) {
                    progress = progresses[syllableIndex]
                } else {
                    progress = 0
                }

                if progress >= 1.0 {
                    var copy = ctx
                    copy.opacity = 1.0
                    copy.draw(run)
                } else if progress <= 0.0 {
                    var copy = ctx
                    copy.opacity = unsungOpacity
                    copy.draw(run)
                } else {
                    var lifted = ctx
                    if liftOffset != 0 {
                        lifted.translateBy(x: 0, y: liftOffset * sin(progress * .pi))
                    }

                    let rect = run.typographicBounds.rect
                    let splitX = rect.minX + rect.width * CGFloat(progress)
                    let verticalPad: CGFloat = 32
                    let horizontalPad: CGFloat = 16
                    let clipMinY = rect.minY - verticalPad
                    let clipHeight = rect.height + verticalPad * 2

                    var sung = lifted
                    let sungLeft = rect.minX - horizontalPad
                    sung.clip(
                        to: Path(
                            CGRect(
                                x: sungLeft,
                                y: clipMinY,
                                width: max(0, splitX - sungLeft),
                                height: clipHeight
                            )
                        )
                    )
                    sung.opacity = 1.0
                    sung.draw(run)

                    var unsung = lifted
                    let unsungRight = rect.maxX + horizontalPad
                    unsung.clip(
                        to: Path(
                            CGRect(
                                x: splitX,
                                y: clipMinY,
                                width: max(0, unsungRight - splitX),
                                height: clipHeight
                            )
                        )
                    )
                    unsung.opacity = unsungOpacity
                    unsung.draw(run)
                }
            }
        }
    }
}
