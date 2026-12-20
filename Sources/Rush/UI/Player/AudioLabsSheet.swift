import AppKit
import RushCore
import SwiftUI
import UniformTypeIdentifiers

struct AudioLabsSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var headroomDb: Double = 0

    var body: some View {
        @Bindable var state = appState
        @Bindable var engine = appState.engine

        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Audio Labs")
                        .font(RushTheme.pageTitle(22))
                        .foregroundStyle(.white)
                    Text("10-Band Parametric EQ, Vibrant Bass, Auto Headroom & Spatial DSP")
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                }
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.glassProminent)
                .tint(appState.palette.accent)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            RushHairline()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Playback Speed
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Playback Speed")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text(String(format: "%.2gx", engine.playbackRate))
                                .font(.system(size: 12, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(appState.palette.accent)
                            if abs(engine.playbackRate - 1.0) > 0.01 {
                                Button("Reset") {
                                    engine.playbackRate = 1.0
                                }
                                .buttonStyle(.glass)
                                .controlSize(.small)
                            }
                        }

                        Slider(
                            value: Binding(
                                get: { Double(engine.playbackRate) },
                                set: { engine.playbackRate = Float($0) }
                            ),
                            in: 0.5...2.0,
                            step: 0.05
                        )

                        HStack(spacing: 8) {
                            ForEach([0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                                Button(String(format: "%.2gx", rate)) {
                                    engine.playbackRate = Float(rate)
                                }
                                .buttonStyle(.glass)
                                .controlSize(.small)
                            }
                        }
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 14)

                    // Sleep Timer & Skip Silence (Rust kres-audio)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Sleep Timer")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                if state.sleepTimerSelection == -1 {
                                    Text("Stops at end of track")
                                        .font(.system(size: 12))
                                        .foregroundStyle(appState.palette.accent)
                                } else if state.sleepTimerSelection > 0 {
                                    Text("\(formatTimeDuration(TimeInterval(state.sleepTimerRemainingSecs))) remaining")
                                        .font(.system(size: 12))
                                        .monospacedDigit()
                                        .foregroundStyle(appState.palette.accent)
                                }
                            }
                            Spacer()
                            Picker(
                                "Sleep Timer",
                                selection: Binding(
                                    get: { state.sleepTimerSelection },
                                    set: { state.setSleepTimer(selection: $0) }
                                )
                            ) {
                                Text("Off").tag(0)
                                Text("15m").tag(15)
                                Text("30m").tag(30)
                                Text("60m").tag(60)
                                Text("End").tag(-1)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 280)
                        }

                        RushHairline()

                        Toggle(isOn: .constant(false)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Skip Silence")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.65))
                                Text("Coming soon — awaiting live PCM audio tap integration (Rust RMS gate ready)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(RushTheme.secondaryText)
                            }
                        }
                        .toggleStyle(.switch)
                        .disabled(true)
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 14)

                    // 10-Band ISO Equalizer
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Toggle(isOn: $engine.dspSettings.isEQEnabled) {
                                Text("10-Band Equalizer")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            .toggleStyle(.switch)

                            Spacer()

                            Picker("Preset", selection: Binding(
                                get: { engine.dspSettings.preset },
                                set: { newPreset in
                                    engine.dspSettings.preset = newPreset
                                    if newPreset != .custom {
                                        engine.dspSettings.bandGains = newPreset.defaultGains
                                        if newPreset != .flat {
                                            engine.dspSettings.isEQEnabled = true
                                        }
                                    }
                                }
                            )) {
                                ForEach(EQPreset.allCases) { preset in
                                    Text(preset.rawValue).tag(preset)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 150)
                        }

                        // Vertical 10-band sliders
                        HStack(alignment: .bottom, spacing: 10) {
                            ForEach(0..<min(10, engine.dspSettings.bandGains.count), id: \.self) { idx in
                                VStack(spacing: 6) {
                                    Text(String(format: "%+.0f", engine.dspSettings.bandGains[idx]))
                                        .font(.system(size: 10, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(abs(engine.dspSettings.bandGains[idx]) > 0.1 ? appState.palette.accent : RushTheme.secondaryText)

                                    VerticalEQSlider(
                                        value: Binding(
                                            get: { engine.dspSettings.bandGains[idx] },
                                            set: { newVal in
                                                engine.dspSettings.bandGains[idx] = newVal
                                                engine.dspSettings.preset = .custom
                                                if !engine.dspSettings.isEQEnabled {
                                                    engine.dspSettings.isEQEnabled = true
                                                }
                                            }
                                        ),
                                        accent: appState.palette.accent
                                    )
                                    .frame(width: 28, height: 130)
                                    .opacity(engine.dspSettings.isEQEnabled ? 1.0 : 0.45)

                                    Text(AudioDSPSettings.bandLabels[idx])
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(RushTheme.secondaryText)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.vertical, 4)

                        RushHairline()

                        // Vibrant Bass
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Vibrant Bass")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text(String(format: "%.1f / 10", engine.dspSettings.vibrantBass))
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(RushTheme.secondaryText)
                            }
                            Slider(value: $engine.dspSettings.vibrantBass, in: 0...10, step: 0.5)
                                .disabled(!engine.dspSettings.isEQEnabled)
                        }

                        RushHairline()

                        // IntelliGainComp Auto Headroom
                        HStack {
                            Toggle(isOn: $engine.dspSettings.autoHeadroomComp) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Auto Headroom Compensation")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Text("Prevents clipping by pulling down pre-gain when boosting EQ or Spatial")
                                        .font(.system(size: 11))
                                        .foregroundStyle(RushTheme.secondaryText)
                                }
                            }
                            .toggleStyle(.switch)

                            Spacer()

                            Text(String(format: "%.1f dB", headroomDb))
                                .font(.system(size: 12, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(headroomDb < -0.1 ? .orange : RushTheme.secondaryText)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 14)

                    // Spatial Audio & Custom IR
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $engine.dspSettings.isSpatialEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Spatial Soundstage & Impulse Response")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("Algorithmic soundstage or custom .wav convolution IR")
                                    .font(.system(size: 11))
                                    .foregroundStyle(RushTheme.secondaryText)
                            }
                        }
                        .toggleStyle(.switch)

                        Picker("Spatial Profile", selection: $engine.dspSettings.spatialPreset) {
                            ForEach(SpatialPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .pickerStyle(.segmented)
                        .disabled(!engine.dspSettings.isSpatialEnabled)

                        if engine.dspSettings.spatialPreset == .customIR {
                            HStack {
                                Text(engine.dspSettings.customIRPath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "No .wav IR file loaded")
                                    .font(.system(size: 12))
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(1)
                                Spacer()
                                Button("Choose .wav IR…") {
                                    pickCustomIR()
                                }
                                .buttonStyle(.glass)
                                .controlSize(.small)
                            }
                        }
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 14)
                }
                .padding(20)
            }
        }
        .background(RushTheme.baseBackground)
        .frame(width: 600, height: 610)
        .onAppear {
            headroomDb = engine.dspSettings.computedHeadroomAttenuationDb()
        }
        .onChange(of: engine.dspSettings) { _, newSettings in
            headroomDb = newSettings.computedHeadroomAttenuationDb()
        }
    }

    private func pickCustomIR() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.wav]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Select a stereo or mono .wav impulse response file"
        if panel.runModal() == .OK, let url = panel.url {
            appState.engine.dspSettings.customIRPath = url.path
            appState.engine.dspSettings.isSpatialEnabled = true
            appState.engine.dspSettings.spatialPreset = .customIR
        }
    }
}

private struct VerticalEQSlider: View {
    @Binding var value: Double // -12 ... +12
    let accent: Color

    var body: some View {
        GeometryReader { geo in
            let height = max(1, geo.size.height)
            let norm = (value + 12.0) / 24.0
            let thumbY = height * (1.0 - norm)
            let midY = height * 0.5

            ZStack(alignment: .top) {
                Capsule()
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 5, height: height)

                // Fill from center (0 dB) to thumb
                let barTop = min(midY, thumbY)
                let barHeight = max(2, abs(thumbY - midY))
                Capsule()
                    .fill(accent)
                    .frame(width: 5, height: barHeight)
                    .offset(y: barTop)

                Circle()
                    .fill(.white)
                    .frame(width: 14, height: 14)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .offset(y: max(0, min(height - 14, thumbY - 7)))
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .highPriorityGesture(
                TapGesture(count: 2)
                    .onEnded {
                        value = 0.0
                        RushHaptics.alignment()
                    }
            )
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let clampedY = max(0, min(height, drag.location.y))
                        let newNorm = 1.0 - (clampedY / height)
                        let db = max(-12.0, min(12.0, ((newNorm * 24.0) - 12.0).rounded()))
                        if db != value {
                            let old = value
                            value = db
                            if db == 0.0 && old != 0.0 {
                                RushHaptics.alignment()
                            }
                        }
                    }
            )
        }
    }
}
