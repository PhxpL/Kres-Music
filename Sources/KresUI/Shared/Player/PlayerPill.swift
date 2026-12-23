import RushCore
import SwiftUI

/// The controls of the player bar while it is small: cover, play, repeat, queue, lyrics and volume.
struct PlayerPill: View {
    struct Metrics {
        let size: CGSize
        let coverSize: CGFloat
        let coverInset: CGFloat
    }

    static func metrics(_ place: PlayerBarPlace) -> Metrics {
        switch place {
        case .top: Metrics(size: CGSize(width: 66, height: 274), coverSize: 46, coverInset: 10)
        // Slim enough for the sidebar of a phone.
        case .bottom: Metrics(size: CGSize(width: 52, height: 262), coverSize: 36, coverInset: 8)
        }
    }

    let metrics: Metrics
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var showVolume = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil

        VStack(spacing: 2) {
            Button {
                withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                    appState.isNowPlayingExpanded = true
                }
            } label: {
                // The cover travels here from the full bar and is drawn over this spot.
                Color.clear
                    .frame(width: metrics.coverSize + 8, height: metrics.coverSize + 8)
                    .contentShape(Circle())
            }
            .buttonStyle(RushPressStyle(pressedScale: 0.96))
            .disabled(!hasTrack)
            .iconHelp("Full-Screen Player")

            Spacer(minLength: 0)

            RustGlassInnerButton(kind: .subtle, shape: .circle, help: engine.isPlaying ? "Pause" : "Play") {
                engine.togglePlayPause()
            } label: {
                if engine.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 38, height: 38)
                } else {
                    icon(engine.isPlaying ? "pause.fill" : "play.fill", size: 19, isOn: false)
                }
            }

            Spacer(minLength: 0)

            RustGlassInnerButton(kind: engine.repeatMode == .off ? .subtle : .filled, shape: .circle, help: "Repeat") {
                engine.cycleRepeatMode()
            } label: {
                icon(engine.repeatMode == .one ? "repeat.1" : "repeat", isOn: engine.repeatMode != .off)
            }

            panelButton(.queue, symbol: "list.bullet", help: "Queue")
            panelButton(.lyrics, symbol: appState.sidePanel == .lyrics ? "quote.bubble.fill" : "quote.bubble", help: "Lyrics")

            RustGlassInnerButton(kind: showVolume ? .filled : .subtle, shape: .circle, help: "Volume") {
                showVolume.toggle()
            } label: {
                icon(engine.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", isOn: false)
            }
            .scrollWheelVolume(volume: Binding(get: { engine.volume }, set: { engine.volume = $0 }))
            .popover(isPresented: $showVolume, arrowEdge: .leading) { volumePopover }
        }
        .padding(.top, metrics.coverInset - 4)
        .padding(.bottom, 10)
        .onChange(of: appState.isPlayerBarSmall) { _, isSmall in
            if !isSmall { showVolume = false }
        }
    }

    private func panelButton(_ panel: SidePanelMode, symbol: String, help: LocalizedStringKey) -> some View {
        let isOpen = appState.sidePanel == panel
        return RustGlassInnerButton(kind: isOpen ? .filled : .subtle, shape: .circle, help: help) {
            withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                appState.toggleSidePanel(panel)
            }
        } label: {
            icon(symbol, isOn: isOpen)
        }
    }

    private func icon(_ symbol: String, size: CGFloat = 16, isOn: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(isOn ? appState.accent : .white.opacity(0.88))
            .frame(width: 38, height: 38)
            .contentShape(Circle())
    }

    private var volumePopover: some View {
        let engine = appState.engine
        return HStack(spacing: 10) {
            RustGlassInnerButton(kind: .subtle, shape: .circle, help: engine.volume == 0 ? "Unmute" : "Mute") {
                engine.toggleMute()
                RushHaptics.alignment()
            } label: {
                icon(engine.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", size: 13, isOn: false)
            }
            RustGlassDropletSlider(
                value: Binding(get: { Double(engine.volume) }, set: { engine.volume = Float($0) }),
                range: 0...1,
                scale: 0.88,
                accent: appState.accent,
                reduceTransparencyOverride: appState.reduceTransparencyOverride,
                reduceMotionOverride: appState.reduceMotionOverride
            )
            .frame(width: 150)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

/// How far the song is, as a ring around the cover. On its own so that only the ring redraws.
struct PlayerPillProgressRing: View {
    let engine: DualDeckAudioEngine
    let accent: Color

    var body: some View {
        let progress = engine.duration > 0 ? min(1, max(0, engine.position / engine.duration)) : 0
        Circle()
            .stroke(Color.black.opacity(0.45), lineWidth: 3)
            .overlay {
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .padding(1.5)
    }
}

/// The outgoing controls leave first and the new ones arrive once the glass is nearly there.
struct PlayerBarFade: ViewModifier {
    let isShown: Bool
    /// With less motion the glass does not travel, so there is nothing to wait for.
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .animation(reduceMotion ? .easeOut(duration: 0.12) : .easeOut(duration: isShown ? 0.22 : 0.12).delay(isShown ? 0.18 : 0)) { layer in
                layer.opacity(isShown ? 1 : 0)
            }
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }
}
