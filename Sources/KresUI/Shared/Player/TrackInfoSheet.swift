import RushCore
import SwiftUI

struct TrackInfoSheet: View {
    let track: Track
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let isCurrent = appState.engine.currentTrack?.id == track.id
        let asset = isCurrent ? appState.engine.currentAsset : nil

        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 16) {
                ArtworkImage(url: track.mediumArtworkURL ?? track.highResArtworkURL, cornerRadius: 12, targetSize: 96)
                    .frame(width: 96, height: 96)
                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 12, style: .continuous), color: RushTheme.strongHairline)
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(track.title)
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)

                        if track.isExplicit {
                            Text("E")
                                .font(.kres(10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.82))
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .accessibilityLabel("Explicit")
                        }
                    }

                    Text(track.artistDisplay)
                        .font(.kres(14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)

                    if let album = track.album, !album.name.isEmpty {
                        Text(album.name)
                            .font(.kres(12, weight: .regular))
                            .foregroundStyle(.white.opacity(0.58))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)
            }

            RushHairline()

            VStack(spacing: 10) {
                if let length = songLength(isCurrent && appState.engine.duration > 0 ? appState.engine.duration : track.durationSeconds) {
                    infoRow(label: "Duration", value: length)
                }
                infoRow(label: "Track ID", value: track.id, monospaced: true)
                if let asset, !asset.isLocalFile {
                    infoRow(label: "Audio Format", value: "AAC · \(asset.bitrateKbps) kbps", monospaced: true)
                    infoRow(label: "Stream Source", value: "YouTube Music")
                    if let lufs = asset.loudnessDb {
                        infoRow(label: "Loudness", value: String(format: "%+.1f dB (rel. -14 LUFS)", lufs), monospaced: true)
                    }
                }
            }

            RushHairline()

            // One row while the names fit, else one button under another.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    actionButtons(track)
                    Spacer()
                    doneButton
                }
                VStack(spacing: 10) {
                    actionButtons(track)
                    doneButton
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(22)
        .sheetSize(width: 440)
        .rustGlassMaterial(
            .thick,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous),
            tint: appState.palette.subtleGlassTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: false
        )
        // As tall as its content needs on iPad/Mac, with a handle to pull it away on touch.
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func actionButtons(_ track: Track) -> some View {
        Button {
            Clipboard.copy("\(track.title) — \(track.artistDisplay)")
            RushHaptics.alignment()
        } label: {
            Label("Copy Title", systemImage: "doc.on.doc").fixedSize()
        }
        .buttonStyle(.rush)

        if let artist = track.artists.first, let artistId = artist.id, !artistId.isEmpty {
            Button {
                dismiss()
                appState.isNowPlayingExpanded = false
                appState.openArtist(id: artistId, name: artist.name)
            } label: {
                Label("Go to Artist", systemImage: "music.mic").fixedSize()
            }
            .buttonStyle(.rush)
        }
    }

    private var doneButton: some View {
        Button("Done") {
            dismiss()
        }
        .buttonStyle(.rushProminent)
        .keyboardShortcut(.defaultAction)
    }

    private func infoRow(label: LocalizedStringKey, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.kres(12, weight: .medium))
                .foregroundStyle(.white.opacity(0.60))
            Spacer()
            Text(value)
                .font(.kres(12, weight: .semibold, design: monospaced ? .monospaced : .default))
                .foregroundStyle(.white.opacity(0.92))
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .textSelection(.enabled)
        }
    }
}
