import RushCore
import SwiftUI

/// "1.25x", which `%.2g` would round to "1.2x".
func playbackRateText(_ rate: Float) -> String {
    String(format: "%gx", (Double(rate) * 100).rounded() / 100)
}

struct AudioQuickControlsPopover: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        @Bindable var engine = appState.engine

        VStack(alignment: .leading, spacing: 14) {
            Text("Audio & Playback")
                .font(.kres(14, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.white)

            qualityPicker(engine: engine)
            crossfadeControl(engine: engine)
            speedControl(engine: engine)

            Toggle(isOn: $engine.loudnessNormalization) {
                Text("Even Out Volume")
                    .font(.kres(12, weight: .medium))
            }
            .accessibilityLabel("Even Out Volume")
            .toggleStyle(.switch)
            .tint(appState.accent)
            .controlSize(.small)

            Button {
                appState.showAudioLabsSheet = true
            } label: {
                Label("Audio Labs", systemImage: "waveform.badge.magnifyingglass")
                    .font(.kres(12, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.rush)

            if let device = AudioDeviceProfileManager.shared.activeDevice,
               AudioDeviceProfileManager.shared.isEnabled {
                HStack(spacing: 6) {
                    Image(systemName: device.displaySymbolName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(appState.accent)
                    Text(verbatim: device.name)
                        .font(.kres(11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.86))
                        .lineLimit(1)
                    Spacer()
                    if let hp = engine.dspSettings.headphones {
                        Text(verbatim: hp)
                            .font(.kres(10, weight: .semibold))
                            .foregroundStyle(appState.accent)
                            .lineLimit(1)
                    }
                }
            }

            if let range = engine.abLoop.validRange, engine.abLoop.isActive {
                HStack(spacing: 6) {
                    Image(systemName: "repeat")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(appState.accent)
                    Text(verbatim: "A–B \(formatTimeDuration(range.lowerBound))–\(formatTimeDuration(range.upperBound))")
                        .font(.kres(11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.86))
                    Spacer()
                    Button("Clear") {
                        engine.clearABLoop()
                    }
                    .buttonStyle(.rush)
                    .controlSize(.mini)
                }
            }

            if let asset = engine.currentAsset, !asset.isLocalFile {
                RushHairline()
                HStack {
                    Text("Active Stream")
                        .font(.kres(11))
                        .foregroundStyle(.white.opacity(0.72))
                    Spacer()
                    Text(verbatim: "YouTube Music • \(asset.bitrateKbps) kbps")
                        .font(.kres(11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(16)
        .frame(width: 296)
        .rustGlassMaterial(
            .thick,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous),
            tint: appState.palette.subtleGlassTint,
            reduceTransparency: reduceTransparency,
            castsShadow: false
        )
    }

    private func qualityPicker(engine: DualDeckAudioEngine) -> some View {
        @Bindable var boundEngine = engine
        return VStack(alignment: .leading, spacing: 6) {
            Text("Streaming Quality")
                .font(.kres(11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
            Picker("Streaming Quality", selection: $boundEngine.audioQuality) {
                ForEach(AudioQuality.allCases, id: \.self) { quality in
                    Text(quality.shortLabel).tag(quality)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private func crossfadeControl(engine: DualDeckAudioEngine) -> some View {
        @Bindable var boundEngine = engine
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Crossfade")
                    .font(.kres(12, weight: .medium))
                Spacer()
                Text(engine.crossfadeSeconds < 1.0 ? "Gapless" : "\(Int(engine.crossfadeSeconds))s")
                    .font(.kres(12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.72))
            }
            RustGlassDropletSlider(
                value: $boundEngine.crossfadeSeconds,
                range: 0...12,
                step: 1,
                scale: 0.88,
                accent: appState.accent,
                reduceTransparencyOverride: appState.reduceTransparencyOverride,
                reduceMotionOverride: appState.reduceMotionOverride,
                valueText: { "\(Int($0))s" }
            )
            .accessibilityLabel("Crossfade")
        }
    }

    private func speedControl(engine: DualDeckAudioEngine) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Playback Speed")
                    .font(.kres(12, weight: .medium))
                Spacer()
                Text(playbackRateText(engine.playbackRate))
                    .font(.kres(12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.72))
            }
            RustGlassDropletSlider(
                value: Binding(get: { Double(engine.playbackRate) }, set: { engine.playbackRate = Float($0) }),
                range: 0.5...2.0,
                step: 0.05,
                scale: 0.88,
                accent: appState.accent,
                reduceTransparencyOverride: appState.reduceTransparencyOverride,
                reduceMotionOverride: appState.reduceMotionOverride,
                valueText: { playbackRateText(Float($0)) }
            )
            .accessibilityLabel("Playback Speed")
        }
    }
}

private extension AudioQuality {
    var shortLabel: LocalizedStringKey {
        switch self {
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Data Saver"
        }
    }
}

/// Isolated scrubber child view so 4Hz `engine.position` ticks only invalidate the slider and timestamps,
/// never the parent `FloatingGlassPlayerBar` glass surface, artwork, AirPlay picker, or transport controls.
struct PlayerBarScrubberCluster: View {
    let engine: DualDeckAudioEngine
    let hasTrack: Bool
    let accent: Color
    let reduceTransparencyOverride: Bool
    let reduceMotionOverride: Bool

    @State private var isDraggingSeek = false
    @State private var dragPosition: TimeInterval = 0

    var body: some View {
        VStack(spacing: 3) {
            let dur = max(1.0, engine.duration)
            let displayedPos = isDraggingSeek ? dragPosition : engine.position
            RustGlassDropletSlider(
                value: Binding(get: { displayedPos }, set: { dragPosition = $0 }),
                range: 0...dur,
                scale: 0.84,
                accent: accent,
                reduceTransparencyOverride: reduceTransparencyOverride,
                reduceMotionOverride: reduceMotionOverride,
                onEditingChanged: { editing in
                    if editing {
                        dragPosition = engine.position
                        isDraggingSeek = true
                    } else {
                        engine.seek(to: dragPosition)
                        isDraggingSeek = false
                    }
                },
                valueText: { formatTimeDuration($0) }
            )
            .accessibilityLabel("Playback Position")
            .disabled(!hasTrack)

            HStack {
                Text(formatTimeDuration(displayedPos))
                Spacer()
                PlayerRemainingTimeButton(
                    position: displayedPos,
                    duration: engine.duration,
                    playbackRate: Double(engine.playbackRate)
                )
            }
            .font(.kres(11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.72))
        }
        .frame(minWidth: 100, maxWidth: .infinity)
    }
}
