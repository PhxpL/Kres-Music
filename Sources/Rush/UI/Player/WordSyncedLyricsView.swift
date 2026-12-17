import RushCore
import SwiftUI

struct WordSyncedLyricsView: View {
    var compact: Bool = false

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @State private var isHoveringFooter = false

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
                TimelineView(.animation(minimumInterval: appState.engine.isPlaying ? 1.0 / 60.0 : 0.25)) { context in
                    let posSec = appState.engine.interpolatedPosition(at: context.date) + appState.lyricsOffsetSeconds
                    let currentMs = Int((posSec * 1000.0).rounded())
                    let activeIndex = doc.isSynced ? Self.activeLineIndex(in: doc.lines, atMs: currentMs) : nil

                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            LazyVStack(alignment: .leading, spacing: compact ? 16 : 24) {
                                Color.clear.frame(height: compact ? 36 : 72)

                                ForEach(Array(doc.lines.enumerated()), id: \.element.id) { idx, line in
                                    let isActive = idx == activeIndex
                                    let isPast = activeIndex != nil && idx < activeIndex!
                                    let distance = abs(idx - (activeIndex ?? 0))

                                    LyricLineRow(
                                        line: line,
                                        isActive: isActive,
                                        isPast: isPast,
                                        distance: distance,
                                        currentMs: currentMs,
                                        isSynced: doc.isSynced,
                                        compact: compact,
                                        reduceMotion: reduceMotion
                                    )
                                    .id(line.id)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        if doc.isSynced {
                                            appState.engine.seek(to: Double(line.startMs) / 1000.0)
                                            RushHaptics.alignment()
                                        }
                                    }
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
                        .frame(width: 0.75, height: 12)
                        .padding(.leading, 2)

                    RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Reload Lyrics") {
                        appState.refreshLyrics()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.84))
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 11)
                .padding(.trailing, 4)
                .padding(.vertical, 3)
                .rustGlassMaterial(
                    .clear,
                    in: Capsule(),
                    tint: tint,
                    interactive: false,
                    reduceTransparency: reduceTransparency,
                    castsShadow: false
                )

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
            .padding(.horizontal, compact ? 4 : 10)
            .padding(.bottom, 2)
            .opacity(compact || isHoveringFooter || hasOffset ? 1.0 : 0.74)
            .animation(RustGlassTuning.snap(reduceMotion: reduceMotion), value: isHoveringFooter)
            .onHover { hovering in
                isHoveringFooter = hovering
            }
        }
    }

    /// O(log N) binary search for the latest line whose `startMs <= ms`.
    static func activeLineIndex(in lines: [LyricLine], atMs ms: Int) -> Int? {
        guard !lines.isEmpty else { return nil }
        var low = 0
        var high = lines.count - 1
        var result: Int? = nil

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

private struct LyricLineRow: View {
    let line: LyricLine
    let isActive: Bool
    let isPast: Bool
    let distance: Int
    let currentMs: Int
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

    private var focusBlur: CGFloat {
        guard isSynced, !reduceMotion, !isActive, !isHovered, distance > 1 else { return 0 }
        return min(1.25, CGFloat(distance - 1) * 0.42)
    }

    var body: some View {
        let horizontalAlignment: HorizontalAlignment = line.alignment == .trailing ? .trailing : .leading
        let frameAlignment: Alignment = line.alignment == .trailing ? .trailing : .leading

        VStack(alignment: horizontalAlignment, spacing: 6) {
            if line.alignment == .instrumental {
                InstrumentalDotsView(
                    startMs: line.startMs,
                    endMs: line.endMs,
                    currentMs: currentMs,
                    isActive: isActive
                )
            } else if isActive && line.isWordSynced {
                WordSweepText(
                    syllables: line.syllables,
                    currentMs: currentMs,
                    fontSize: fontSize,
                    reduceMotion: reduceMotion
                )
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
        .blur(radius: focusBlur)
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
    let syllables: [LyricSyllable]
    let currentMs: Int
    let fontSize: CGFloat
    let reduceMotion: Bool

    private var words: [[LyricSyllable]] {
        var result: [[LyricSyllable]] = []
        var current: [LyricSyllable] = []
        for s in syllables {
            current.append(s)
            if s.trailingSpace {
                result.append(current)
                current = []
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    var body: some View {
        WrappingHStack(horizontalSpacing: 7, verticalSpacing: 4) {
            ForEach(Array(words.enumerated()), id: \.offset) { _, wordSyllables in
                HStack(spacing: 0) {
                    ForEach(wordSyllables) { syl in
                        let progress = syl.progress(atMs: currentMs)
                        let baseFont = Font.system(size: fontSize, weight: .bold)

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

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 500
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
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

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
