import RushCore
import SwiftUI

struct ABLoopPracticeCard: View {
    @Environment(AppState.self) private var appState
    let engine: DualDeckAudioEngine

    var body: some View {
        let loop = engine.abLoop
        let hasTrack = engine.currentTrack != nil
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("A–B Practice Loop")
                        .font(.kres(13, weight: .semibold))
                        .foregroundStyle(.white)
                    statusSubtitle(loop: loop)
                }
                Spacer()
                clearOrRestoreButton(loop: loop)
            }

            HStack(spacing: 8) {
                Button("Set A") { engine.setABLoopStart() }
                    .buttonStyle(.rush(isSelected: loop.startSeconds != nil))
                    .controlSize(.small)
                    .disabled(!hasTrack)

                Button("Set B") { _ = engine.setABLoopEnd() }
                    .buttonStyle(.rush(isSelected: loop.endSeconds != nil))
                    .controlSize(.small)
                    .disabled(!hasTrack)

                if loop.validRange != nil {
                    Button(loop.isActive ? "Pause Loop" : "Resume Loop") {
                        engine.toggleABLoopEnabled()
                    }
                    .buttonStyle(.rush(isSelected: loop.isActive))
                    .controlSize(.small)
                }

                Spacer()

                Picker(
                    "Step Up",
                    selection: Binding(
                        get: { loop.stepUpPercent },
                        set: { engine.setABLoopStepUp(percent: $0) }
                    )
                ) {
                    Text("Fixed Speed").tag(0)
                    Text("+5% / 2 loops").tag(5)
                    Text("+10% / 2 loops").tag(10)
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityLabel("Progressive Tempo Ramp")
            }
        }
        .padding(14)
        .rushElevatedCard(cornerRadius: 12)
    }

    @ViewBuilder
    private func statusSubtitle(loop: ABLoopConfig) -> some View {
        if let range = loop.validRange {
            let status = loop.isActive ? "Active · Loop #\(loop.completedLoops)" : "Paused"
            let start = formatTimeDuration(range.lowerBound)
            let end = formatTimeDuration(range.upperBound)
            Text(verbatim: "\(start) – \(end) · \(status)")
                .font(.kres(11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(loop.isActive ? appState.accent : RushTheme.secondaryText)
        } else if let start = loop.startSeconds {
            Text(verbatim: "A set at \(formatTimeDuration(start)) · Set B to start looping")
                .font(.kres(11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(appState.accent)
        } else {
            Text("Loop a section or right-click any synced lyric line")
                .font(.kres(11))
                .foregroundStyle(RushTheme.secondaryText)
        }
    }

    @ViewBuilder
    private func clearOrRestoreButton(loop: ABLoopConfig) -> some View {
        if loop.validRange != nil || loop.startSeconds != nil {
            Button("Clear") {
                engine.clearABLoop(removeSavedBookmark: true)
            }
            .buttonStyle(.rush)
            .controlSize(.small)
        } else if let saved = engine.savedLoopForCurrentTrack {
            let label = "Restore \(formatTimeDuration(saved.startSeconds))–\(formatTimeDuration(saved.endSeconds))"
            Button(label) {
                _ = engine.restoreSavedABLoop()
            }
            .buttonStyle(.rush)
            .controlSize(.small)
        }
    }
}

struct OutputDeviceProfileCard: View {
    @Environment(AppState.self) private var appState
    let engine: DualDeckAudioEngine

    var body: some View {
        @Bindable var profiles = AudioDeviceProfileManager.shared
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Toggle(isOn: $profiles.isEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Per-Device Audio Profiles")
                            .font(.kres(13, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Remembers EQ, Spatial, and AutoEq separately for each output")
                            .font(.kres(11))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                }
                .toggleStyle(.switch)
                .accessibilityLabel("Per-Device Audio Profiles")

                Spacer(minLength: 8)

                if profiles.isEnabled, profiles.activeDevice != nil {
                    Button("Reset Device") {
                        _ = profiles.resetActiveDeviceProfile(currentSettings: engine.dspSettings)
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                }
            }

            if let device = profiles.activeDevice {
                HStack(spacing: 8) {
                    Image(systemName: device.displaySymbolName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(appState.accent)
                    Text(verbatim: device.name)
                        .font(.kres(12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(verbatim: "· \(device.transport.label)")
                        .font(.kres(11))
                        .foregroundStyle(RushTheme.secondaryText)
                    Spacer()
                    if profiles.isEnabled, let note = profiles.activeProfileNote {
                        Text(verbatim: note)
                            .font(.kres(11, weight: .medium))
                            .foregroundStyle(appState.accent)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(14)
        .rushElevatedCard(cornerRadius: 12)
    }
}
