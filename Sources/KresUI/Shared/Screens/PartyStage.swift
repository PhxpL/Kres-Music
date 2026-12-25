import RushCore
import SwiftUI

/// The big screen of a party: karaoke, who sings next, the code to join and the cheers of the guests.
struct PartyStage: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        GeometryReader { screen in
            // Sizes follow the screen, since a TV is seen from across the room.
            let unit = max(0.7, min(screen.size.width / 1440, screen.size.height / 810))
            HStack(spacing: 0) {
                KaraokeView(onLeaveStage: { appState.closePartyStage() })
                    .overlay(alignment: .topLeading) { nowSinging(unit).padding(28 * unit) }
                    .overlay { cheers(unit) }
                    .clipped()
                side(unit)
                    .frame(width: 290 * unit)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                    .background(RushTheme.baseBackground)
            }
        }
        .background(RushTheme.baseBackground)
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
            .font(.kres(22 * unit, weight: .bold))
            .foregroundStyle(appState.onAccent)
            .padding(.horizontal, 18 * unit)
            .padding(.vertical, 9 * unit)
            .background(appState.accentFill, in: Capsule())
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Singing now: \(name)")
        }
    }

    private func side(_ unit: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 22 * unit) {
            if let link = appState.partyLink {
                VStack(spacing: 10 * unit) {
                    QRCodeView(text: link, size: 200 * unit)
                    Text("Scan to add songs").font(.kres(16 * unit, weight: .bold))
                }
                .frame(maxWidth: .infinity)
            }
            nextSongs(unit)
            if !appState.singing.board.isEmpty { board(unit) }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24 * unit)
        .animation(RushMotion.ui(reduceMotion: reduceMotion), value: appState.singing.board)
    }

    @ViewBuilder
    private func nextSongs(_ unit: CGFloat) -> some View {
        let next = appState.engine.upcomingHeld.prefix(5)
        VStack(alignment: .leading, spacing: 12 * unit) {
            heading("Next Singers", unit)
            if next.isEmpty {
                Text("No one yet. Add a song!").font(.kres(14 * unit)).foregroundStyle(RushTheme.secondaryText)
            }
            ForEach(next) { track in
                VStack(alignment: .leading, spacing: 1) {
                    if let name = appState.partyOwner(of: track) {
                        Text(verbatim: name).font(.kres(16 * unit, weight: .bold))
                    }
                    Text(verbatim: track.title).font(.kres(13 * unit)).foregroundStyle(RushTheme.secondaryText)
                }
                .lineLimit(1)
            }
        }
    }

    private func board(_ unit: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10 * unit) {
            heading("Best Scores", unit)
            ForEach(Array(appState.singing.board.enumerated()), id: \.offset) { index, result in
                HStack(spacing: 10 * unit) {
                    Text(index + 1, format: .number).foregroundStyle(RushTheme.secondaryText)
                    Text(verbatim: result.guest ?? result.title).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(result.points, format: .number).monospacedDigit().foregroundStyle(appState.accent)
                }
                .font(.kres(15 * unit, weight: .bold))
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
