import RushCore
import SwiftUI

struct LyricShareRequest: Identifiable {
    let id = UUID()
    let track: Track
    let document: LyricDocument
    let snippet: LyricSnippet
    let palette: ArtworkPalette
}

/// Pick up to four lines, then save them as an image or as a silent clip.
struct LyricShareSheet: View {
    let request: LyricShareRequest

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var snippet: LyricSnippet
    @State private var format = CardFormat.story
    @State private var background = CardBackground.cover
    @State private var cover: PlatformImage?
    @State private var backdrop: CGImage?
    @State private var clipProgress: Double?
    @State private var clipTask: Task<Void, Never>?
    @State private var message: LocalizedStringKey?

    init(request: LyricShareRequest) {
        self.request = request
        _snippet = State(initialValue: request.snippet)
    }

    private var document: LyricDocument { request.document }
    private var clip: ClosedRange<TimeInterval>? { snippet.clip(in: document) }
    private var fileName: String { "\(request.track.title) – \(request.track.artistDisplay)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Share Lyrics")
                    .font(.kres(17, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text("Pick up to four lines that follow each other.")
                    .font(.kres(12))
                    .foregroundStyle(RushTheme.secondaryText)
            }

            Group {
                // A phone is too narrow for two columns: the card goes over the lines.
                if SystemDevice.isTouch && sizeClass == .compact {
                    VStack(spacing: 14) {
                        preview(height: 260)
                        lineList
                    }
                } else {
                    HStack(alignment: .top, spacing: 18) {
                        lineList
                        preview(height: 400)
                    }
                }
            }
            .disabled(clipProgress != nil)

            footer
        }
        .padding(20)
        .sheetSize(width: 720, height: 610)
        .buttonStyle(.rush)
        .background(RushTheme.elevatedSurface)
        .preferredColorScheme(.dark)
        .task {
            cover = await ImageCache.shared.image(for: request.track.highResArtworkURL, maxPixelSize: 1200)
            drawBackdrop()
        }
        .onChange(of: format) { drawBackdrop() }
        .onChange(of: background) { drawBackdrop() }
        .onDisappear { clipTask?.cancel() }
    }

    private func preview(height: CGFloat) -> some View {
        VStack(spacing: 12) {
            CardPreview(size: format.size, fitting: CGSize(width: 250, height: height)) {
                card
            }
            Picker("Shape", selection: $format) {
                ForEach(CardFormat.allCases) { Text($0.name).tag($0) }
            }
            Picker("Background", selection: $background) {
                ForEach(CardBackground.allCases) { Text($0.name).tag($0) }
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 250)
    }

    private var card: LyricCard {
        let lines = snippet.chosenLines(in: document)
        return LyricCard(
            track: request.track,
            lines: lines,
            cover: cover,
            backdrop: backdrop.map { Image(decorative: $0, scale: 1) } ?? Image(size: CGSize(width: 1, height: 1)) { _ in },
            size: format.size,
            fontSize: LyricCard.fontSize(for: lines, in: format.size)
        )
    }

    private func drawBackdrop() {
        backdrop = CardExport.image(of: CardBackdrop(style: background, cover: cover, palette: request.palette, size: format.size))
    }

    private var lineList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(document.lines.indices, id: \.self) { index in
                        if LyricSnippet.canPick(index, in: document) {
                            lineRow(index)
                        }
                    }
                }
                .padding(6)
            }
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .onAppear { proxy.scrollTo(snippet.lines.lowerBound, anchor: .center) }
        }
    }

    private func lineRow(_ index: Int) -> some View {
        let isChosen = snippet.lines.contains(index)
        return Button {
            snippet = snippet.toggling(index, in: document)
        } label: {
            Text(verbatim: document.lines[index].text)
                .font(.kres(14, weight: isChosen ? .semibold : .regular))
                .foregroundStyle(isChosen ? .white : .white.opacity(0.62))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(isChosen ? request.palette.accent.opacity(0.32) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .id(index)
    }

    @ViewBuilder
    private var footer: some View {
        if let clipProgress {
            HStack(spacing: 12) {
                ProgressView(value: clipProgress) { Text("Making the clip…").font(.kres(12)) }
                Button("Cancel") { clipTask?.cancel() }
                    .keyboardShortcut(.cancelAction)
            }
        } else {
            HStack(spacing: 8) {
                CardButtons(name: fileName) { [card] in CardExport.image(of: card) }
                if FilePanel.isAvailable {
                    Button("Save Clip…", systemImage: "film", action: saveClip)
                        .disabled(clip == nil)
                        .help(clip == nil ? "These lyrics have no timing, so they can only be a card" : "A silent video for TikTok, Reels or Shorts. Add the song there.")
                }
                if let message {
                    Text(message)
                        .font(.kres(11))
                        .foregroundStyle(RushTheme.secondaryText)
                        .lineLimit(2)
                }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.rushProminent)
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    private func saveClip() {
        guard let clip, let url = CardExport.askWhere(name: fileName, type: .mpeg4Movie) else { return }
        message = nil
        clipProgress = 0
        let card = card
        clipTask = Task {
            do {
                try await CardExport.writeClip(to: url, card: card, clip: clip) { clipProgress = $0 }
                message = "Saved without sound. Add the song where you post it."
                FilePanel.reveal(url)
            } catch is CancellationError {
                message = nil
            } catch {
                message = "The clip could not be saved: \(error.localizedDescription)"
            }
            clipProgress = nil
        }
    }
}
