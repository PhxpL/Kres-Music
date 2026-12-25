import KresCoreBindings
import RushCore
import SwiftUI

struct ReplayCard: View {
    static let size = CGSize(width: 1080, height: 1920)

    let title: String
    let summary: FfiReplaySummary
    let backdrop: Image
    let cover: PlatformImage?

    var body: some View {
        ZStack {
            backdrop
                .resizable()
                .frame(width: Self.size.width, height: Self.size.height)

            VStack(alignment: .leading, spacing: 44) {
                HStack(alignment: .center, spacing: 34) {
                    if let cover {
                        Image(platformImage: cover)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 210, height: 210)
                            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    }
                    Text(verbatim: title)
                        .font(.system(size: 68, weight: .bold))
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                }

                HStack(alignment: .top, spacing: 60) {
                    figure(Int(summary.totalMinutes), "minutes")
                    figure(Int(summary.totalPlays), "plays")
                }

                ranking("Top Songs", summary.topTracks)
                ranking("Top Artists", summary.topArtists)
                Spacer(minLength: 0)
                KresMark(height: 48)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 90)
            .padding(.vertical, 190)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private func figure(_ value: Int, _ unit: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value, format: .number)
                .font(.system(size: 118, weight: .heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(unit)
                .font(.system(size: 38, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ranking(_ heading: LocalizedStringKey, _ entries: [FfiReplayEntry]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(heading)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
            ForEach(Array(entries.prefix(4).enumerated()), id: \.element.key) { index, entry in
                HStack(spacing: 24) {
                    Text(index + 1, format: .number)
                        .font(.system(size: 42, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 44, alignment: .leading)
                    Text(verbatim: entry.label)
                        .font(.system(size: 42, weight: .bold))
                        .lineLimit(1)
                }
            }
        }
    }
}

struct ReplayShareSheet: View {
    let title: String
    let summary: FfiReplaySummary
    let palette: ArtworkPalette

    @Environment(\.dismiss) private var dismiss
    @State private var background = CardBackground.cover
    @State private var cover: PlatformImage?
    @State private var coverPalette: ArtworkPalette?
    @State private var backdrop: CGImage?

    var body: some View {
        VStack(spacing: 14) {
            Text("Share Replay")
                .font(.kres(17, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            CardPreview(size: ReplayCard.size, fitting: CGSize(width: 300, height: 470)) { card }
            Picker("Background", selection: $background) {
                ForEach(CardBackground.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 300)
            HStack {
                CardButtons(name: title) { [card] in CardExport.image(of: card) }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.rushProminent)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .sheetSize(width: 480)
        .buttonStyle(.rush)
        .background(RushTheme.elevatedSurface)
        .preferredColorScheme(.dark)
        .task {
            // The history keeps names only, so the cover comes from the top song's id.
            if let id = summary.topTracks.first?.key, id.count == 11,
               let url = URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg") {
                cover = await ImageCache.shared.image(for: url, maxPixelSize: 512).flatMap(Self.middleSquare)
                coverPalette = await ArtworkColorExtractor.shared.palette(for: url)
            }
            drawBackdrop()
        }
        .onChange(of: background) { drawBackdrop() }
    }

    private var card: ReplayCard {
        ReplayCard(
            title: title,
            summary: summary,
            backdrop: backdrop.map { Image(decorative: $0, scale: 1) } ?? Image(size: CGSize(width: 1, height: 1)) { _ in },
            cover: cover
        )
    }

    private func drawBackdrop() {
        backdrop = CardExport.image(of: CardBackdrop(
            style: background, cover: cover, palette: coverPalette ?? palette, size: ReplayCard.size
        ))
    }

    /// The thumbnail is 4:3, with bars above and below a 16:9 picture that has the cover in the middle.
    private static func middleSquare(_ image: PlatformImage) -> PlatformImage? {
        guard let source = image.pixels else { return nil }
        let side = CGFloat(source.width) * 9 / 16
        let rect = CGRect(x: (CGFloat(source.width) - side) / 2, y: (CGFloat(source.height) - side) / 2, width: side, height: side)
        return source.cropping(to: rect).map(PlatformImage.from)
    }
}
