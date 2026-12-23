import RushCore
import SwiftUI

enum CardFormat: String, CaseIterable, Identifiable {
    case square, story

    var id: Self { self }
    var size: CGSize { self == .square ? CGSize(width: 1080, height: 1080) : CGSize(width: 1080, height: 1920) }

    var name: LocalizedStringKey {
        switch self {
        case .square: "Square"
        case .story: "Story"
        }
    }
}

enum CardBackground: String, CaseIterable, Identifiable {
    case cover, colour, dark

    var id: Self { self }

    var name: LocalizedStringKey {
        switch self {
        case .cover: "Cover"
        case .colour: "Color"
        case .dark: "Dark"
        }
    }
}

/// Sits behind cards and clips. Drawn once per card: blurring a cover is far too slow per frame.
struct CardBackdrop: View {
    let style: CardBackground
    let cover: PlatformImage?
    let palette: ArtworkPalette
    let size: CGSize

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.06)
            switch style {
            case .cover:
                if let cover {
                    Image(platformImage: cover)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width * 1.2, height: size.height * 1.2)
                        .blur(radius: 70, opaque: true)
                        .saturation(1.35)
                    Color.black.opacity(0.42)
                } else {
                    colours
                }
            case .colour:
                colours
            case .dark:
                RadialGradient(
                    colors: [palette.accent.opacity(0.28), .clear],
                    center: .topLeading, startRadius: 0, endRadius: size.width * 1.1
                )
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private var colours: some View {
        ZStack {
            LinearGradient(colors: [palette.accent, palette.secondaryAccent], startPoint: .topLeading, endPoint: .bottomTrailing)
            Color.black.opacity(0.38)
        }
    }
}

struct LyricCard: View {
    let track: Track
    let lines: [LyricLine]
    let cover: PlatformImage?
    let backdrop: Image
    let size: CGSize
    let fontSize: CGFloat
    /// Where a clip is in the song. Nil for a still card, with every line lit.
    var currentMs: Int?

    static let margin: CGFloat = 84

    var body: some View {
        ZStack {
            backdrop
                .resizable()
                .frame(width: size.width, height: size.height)

            VStack(alignment: .leading, spacing: 0) {
                header
                Spacer(minLength: 40)
                VStack(alignment: .leading, spacing: fontSize * 0.42) {
                    ForEach(lines) { line in
                        text(of: line)
                    }
                }
                Spacer(minLength: 40)
                KresMark(height: 44)
            }
            .padding(Self.margin)
            // Keeps clear of the buttons and captions that apps lay over a story.
            .padding(.vertical, size.height > size.width ? 190 : 0)
        }
        .frame(width: size.width, height: size.height)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var header: some View {
        HStack(spacing: 28) {
            if let cover {
                Image(platformImage: cover)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 132, height: 132)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: track.title)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(.white)
                Text(verbatim: track.artistDisplay)
                    .font(.system(size: 32, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func text(of line: LyricLine) -> some View {
        if let currentMs, line.isWordSynced {
            WordSweepText(line: line, currentMs: currentMs, fontSize: fontSize, alignment: .leading, reduceMotion: true)
                .opacity(1 - 0.5 * Self.ramp(from: line.endMs, to: currentMs))
        } else {
            Text(verbatim: line.text)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(currentMs.map { opacity(of: line, at: $0) } ?? 1)
        }
    }

    private func opacity(of line: LyricLine, at ms: Int) -> Double {
        0.42 + 0.58 * Self.ramp(from: line.startMs, to: ms) - 0.5 * Self.ramp(from: line.endMs, to: ms)
    }

    /// 0 before `start`, then smoothly up to 1 over a quarter of a second.
    private static func ramp(from start: Int, to ms: Int) -> Double {
        let x = min(1, max(0, Double(ms - start) / 250))
        return x * x * (3 - 2 * x)
    }

    /// The largest size at which the lines fit the card.
    static func fontSize(for lines: [LyricLine], in size: CGSize) -> CGFloat {
        let isTall = size.height > size.width
        let width = size.width - 2 * margin
        // What the header, the mark, the margins and the story's safe area leave.
        let height = size.height - 2 * margin - 132 - 44 - 80 - (isTall ? 380 : 0)
        let sizes: [CGFloat] = [112, 100, 90, 80, 72, 64, 56, 50, 44, 38, 32]
        return sizes.first { fontSize in
            let font = PlatformFont.systemFont(ofSize: fontSize, weight: .bold)
            let text = lines.reduce(CGFloat(0)) { total, line in
                total + (line.text as NSString).boundingRect(
                    // Word-timed lines are spaced a little wider than plain text.
                    with: CGSize(width: width * 0.93, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil
                ).height * 1.1
            }
            return text + CGFloat(lines.count - 1) * fontSize * 0.42 <= height
        } ?? 32
    }
}

struct KresMark: View {
    let height: CGFloat

    var body: some View {
        HStack(spacing: height * 0.32) {
            Image(platformImage: .appIcon)
                .resizable()
                .frame(width: height, height: height)
            Text(verbatim: "KresMusic")
                .font(.system(size: height * 0.62, weight: .semibold))
                .foregroundStyle(.white.opacity(0.82))
        }
    }
}
