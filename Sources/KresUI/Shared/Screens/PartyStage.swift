import RushCore
import SwiftUI

/// The big screen of a party: karaoke, who sings next, the code to join and the cheers of the guests.
struct PartyStage: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        ZStack {
            ArtworkMeshBackdrop(palette: appState.palette, isPlaying: appState.engine.isPlaying)
            Color.black.opacity(0.32).ignoresSafeArea()

            GeometryReader { screen in
                // Sizes follow the screen, since a TV is seen from across the room.
                let unit = max(0.7, min(screen.size.width / 1440, screen.size.height / 810))
                HStack(spacing: 0) {
                    KaraokeView(showsBackdrop: false, onLeaveStage: { appState.closePartyStage() })
                        .overlay(alignment: .top) { nowSinging(unit).padding(.top, 42 * unit) }
                        .overlay { cheers(unit) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()

                    side(unit)
                        .frame(width: 300 * unit)
                        .frame(maxHeight: .infinity, alignment: .topLeading)
                        .background {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(.ultraThinMaterial)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .fill(Color.black.opacity(0.28))
                                }
                                .overlay {
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .stroke(.white.opacity(0.14), lineWidth: 1)
                                }
                                .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
                        }
                        .padding(.top, 20 * unit)
                        .padding(.bottom, 20 * unit)
                        .padding(.trailing, 20 * unit)
                        .padding(.leading, 4 * unit)
                }
            }
            .ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .tint(appState.accent)
    }

    @ViewBuilder
    private func nowSinging(_ unit: CGFloat) -> some View {
        if let track = appState.engine.currentTrack, let name = appState.partyOwner(of: track) {
            HStack(spacing: 8 * unit) {
                Image(systemName: "music.microphone")
                Text(verbatim: name).lineLimit(1)
            }
            .font(.kres(20 * unit, weight: .bold))
            .foregroundStyle(appState.onAccent)
            .padding(.horizontal, 18 * unit)
            .padding(.vertical, 8 * unit)
            .background(appState.accentFill, in: Capsule())
            .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Singing now: \(name)")
        }
    }

    private func side(_ unit: CGFloat) -> some View {
        let guestCount = appState.partyGuests.count
        return VStack(alignment: .leading, spacing: 18 * unit) {
            HStack(spacing: 8 * unit) {
                Circle()
                    .fill(appState.accent)
                    .frame(width: 8 * unit, height: 8 * unit)
                Text("PARTY MODE")
                    .font(.kres(11 * unit, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.7))
                Spacer(minLength: 0)
                Text(guestCount == 1 ? "1 guest" : "\(guestCount) guests")
                    .font(.kres(11 * unit, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.horizontal, 9 * unit)
                    .padding(.vertical, 4 * unit)
                    .background(.white.opacity(0.10), in: Capsule())
            }

            if let link = appState.partyLink {
                VStack(spacing: 10 * unit) {
                    QRCodeView(text: link, size: 164 * unit)
                        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
                    VStack(spacing: 2 * unit) {
                        Text("Scan to add songs")
                            .font(.kres(15 * unit, weight: .bold))
                        Text("Same Wi-Fi · No app required")
                            .font(.kres(12 * unit))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .frame(maxWidth: .infinity)
            }

            Divider().overlay(.white.opacity(0.10))

            nextSongs(unit)

            if !appState.singing.board.isEmpty {
                Divider().overlay(.white.opacity(0.10))
                board(unit)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20 * unit)
        .animation(RushMotion.ui(reduceMotion: reduceMotion), value: appState.singing.board)
    }

    @ViewBuilder
    private func nextSongs(_ unit: CGFloat) -> some View {
        let next = appState.engine.upcomingHeld.prefix(5)
        VStack(alignment: .leading, spacing: 10 * unit) {
            Label("Next Singers", systemImage: "music.note.list")
                .font(.kres(13 * unit, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
                .accessibilityAddTraits(.isHeader)
            if next.isEmpty {
                VStack(spacing: 6 * unit) {
                    Image(systemName: "music.microphone")
                        .font(.system(size: 18 * unit, weight: .semibold))
                        .foregroundStyle(RushTheme.tertiaryText)
                    Text("No one yet. Add a song!")
                        .font(.kres(13 * unit))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18 * unit)
                .padding(.horizontal, 12 * unit)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                ForEach(next) { track in
                    HStack(spacing: 10 * unit) {
                        ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 7, targetSize: 36 * unit)
                            .frame(width: 36 * unit, height: 36 * unit)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: track.title)
                                .font(.kres(13 * unit, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if let name = appState.partyOwner(of: track) {
                                Text(verbatim: name)
                                    .font(.kres(12 * unit, weight: .medium))
                                    .foregroundStyle(appState.accent)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10 * unit)
                    .padding(.vertical, 8 * unit)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    private func board(_ unit: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10 * unit) {
            heading("Best Scores", unit)
            ForEach(Array(appState.singing.board.enumerated()), id: \.offset) { index, result in
                HStack(spacing: 10 * unit) {
                    Text(index + 1, format: .number)
                        .font(.kres(12 * unit, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 22 * unit, height: 22 * unit)
                        .background(.white.opacity(0.10), in: Circle())
                    Text(verbatim: result.guest ?? result.title).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(result.points, format: .number).monospacedDigit().foregroundStyle(appState.accent)
                }
                .font(.kres(14 * unit, weight: .bold))
            }
        }
    }

    private func heading(_ text: LocalizedStringKey, _ unit: CGFloat) -> some View {
        Text(text)
            .font(.kres(13 * unit, weight: .semibold))
            .foregroundStyle(RushTheme.secondaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private func cheers(_ unit: CGFloat) -> some View {
        GeometryReader { box in
            ForEach(appState.partyCheers) { cheer in
                RisingCheer(cheer: cheer, unit: unit, height: box.size.height, reduceMotion: reduceMotion)
                    .position(x: box.size.width * cheer.place, y: box.size.height - 70 * unit)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct RisingCheer: View {
    let cheer: ShownCheer
    let unit: CGFloat
    let height: CGFloat
    let reduceMotion: Bool
    @State private var isUp = false

    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: cheer.cheer.rawValue).font(.system(size: 54 * unit))
            Text(verbatim: cheer.name)
                .font(.kres(13 * unit, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 3)
        }
        .fixedSize()
        .offset(y: isUp && !reduceMotion ? -height * 0.6 : 0)
        .opacity(isUp ? 0 : 1)
        .onAppear {
            withAnimation(.easeOut(duration: ShownCheer.seconds)) { isUp = true }
        }
    }
}
