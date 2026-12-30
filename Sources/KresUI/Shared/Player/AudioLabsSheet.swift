import RushCore
import SwiftUI
import UniformTypeIdentifiers

struct AudioLabsSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var headroomDb: Double = 0
    @State private var isImportingAutoEq = false
    @State private var autoEqImportStatus: String?

    var body: some View {
        @Bindable var state = appState
        @Bindable var engine = appState.engine

        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Audio Labs")
                        .font(RushTheme.pageTitle(22))
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(.white)
                    Text("Equalizer, bass, spatial sound, speed and sleep timer")
                        .font(.kres(12))
                        .foregroundStyle(RushTheme.secondaryText)
                }
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.rushProminent)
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
                                .font(.kres(13, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text(playbackRateText(engine.playbackRate))
                                .font(.kres(12, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(appState.accent)
                            if abs(engine.playbackRate - 1.0) > 0.01 {
                                Button("Reset") {
                                    engine.playbackRate = 1.0
                                }
                                .buttonStyle(.rush)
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
                        .accessibilityLabel("Playback Speed")
                        .accessibilityValue(playbackRateText(engine.playbackRate))

                        HStack(spacing: 8) {
                            ForEach([0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                                Button(playbackRateText(Float(rate))) {
                                    engine.playbackRate = Float(rate)
                                }
                                .buttonStyle(.rush(isSelected: abs(Double(engine.playbackRate) - rate) < 0.01))
                                .controlSize(.small)
                            }
                        }
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 12)

                    // A–B Practice Loop & Tempo Ramp
                    ABLoopPracticeCard(engine: engine)

                    // Sleep Timer & Skip Silence (Rust kres-audio)
                    VStack(alignment: .leading, spacing: 12) {
                        labsRow {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Sleep Timer")
                                    .font(.kres(13, weight: .semibold))
                                    .foregroundStyle(.white)
                                if state.sleepTimerSelection == -1 {
                                    Text("Stops at end of track")
                                        .font(.kres(12))
                                        .foregroundStyle(appState.accent)
                                } else if state.sleepTimerSelection > 0 {
                                    Text("\(formatTimeDuration(TimeInterval(state.sleepTimerRemainingSecs))) remaining")
                                        .font(.kres(12))
                                        .monospacedDigit()
                                        .foregroundStyle(appState.accent)
                                }
                            }
                        } control: {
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
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 12)

                    // Output Device Profile (CoreAudio AutoEq & Per-Device Memory)
                    OutputDeviceProfileCard(engine: engine)

                    // Headphones
                    VStack(alignment: .leading, spacing: 8) {
                        labsRow {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Headphones")
                                    .font(.kres(13, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("Evens out the sound of the headphones you wear")
                                    .font(.kres(11))
                                    .foregroundStyle(RushTheme.secondaryText)
                            }
                        } control: {
                            Picker("Headphones", selection: $engine.dspSettings.headphones) {
                                Text("None").tag(String?.none)
                                ForEach(HeadphoneCorrection.all) { model in
                                    Text(verbatim: model.name).tag(String?.some(model.name))
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                        if let model = HeadphoneCorrection.named(engine.dspSettings.headphones) {
                            Text("Measured by \(model.source), from the AutoEq project")
                                .font(.kres(11))
                                .foregroundStyle(RushTheme.secondaryText)
                        }
                        HStack(spacing: 8) {
                            Button("Import AutoEq .txt…") {
                                isImportingAutoEq = true
                            }
                            .buttonStyle(.rush)
                            .controlSize(.small)
                            .fileImporter(
                                isPresented: $isImportingAutoEq,
                                allowedContentTypes: [.plainText]
                            ) { result in
                                handleAutoEqImport(result, engine: engine)
                            }
                            if let status = autoEqImportStatus {
                                Text(verbatim: status)
                                    .font(.kres(11))
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 12)

                    HeadphoneCrossfeedCard(engine: engine)

                    AmbientSoundscapeCard()

                    // 10-Band ISO Equalizer
                    VStack(alignment: .leading, spacing: 14) {
                        labsRow {
                            Toggle(isOn: $engine.dspSettings.isEQEnabled) {
                                Text("10-Band Equalizer")
                                    .font(.kres(13, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            .toggleStyle(.switch)
                            .accessibilityLabel("10-Band Equalizer")
                        } control: {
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
                                    Text(LocalizedStringKey(preset.rawValue)).tag(preset)
                                }
                            }
                            .labelsHidden()
                            .frame(width: SystemDevice.isTouch ? nil : 150)
                            // A menu brings its own room at the sides on a touch screen.
                            .padding(.leading, SystemDevice.isTouch ? -12 : 0)
                        }

                        // Vertical 10-band sliders
                        HStack(alignment: .bottom, spacing: SystemDevice.isTouch ? 3 : 10) {
                            ForEach(0..<min(10, engine.dspSettings.bandGains.count), id: \.self) { idx in
                                VStack(spacing: 6) {
                                    Text(verbatim: equalizerGainText(engine.dspSettings.bandGains[idx]))
                                        .font(.kres(10, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(abs(engine.dspSettings.bandGains[idx]) > 0.1 ? appState.accent : RushTheme.secondaryText)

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
                                        accent: appState.accent,
                                        band: AudioDSPSettings.bandLabels[idx]
                                    )
                                    .frame(height: 130)
                                    .frame(maxWidth: 28)
                                    .opacity(engine.dspSettings.isEQEnabled ? 1.0 : 0.45)

                                    Text(AudioDSPSettings.bandLabels[idx])
                                        .font(.kres(10, weight: .medium))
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
                                    .font(.kres(12, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text(String(format: "%.1f / 10", engine.dspSettings.vibrantBass))
                                    .font(.kres(11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(RushTheme.secondaryText)
                            }
                            Slider(value: $engine.dspSettings.vibrantBass, in: 0...10, step: 0.5)
                                .disabled(!engine.dspSettings.isEQEnabled)
                                .accessibilityLabel("Vibrant Bass")
                                .accessibilityValue(String(format: "%.1f / 10", engine.dspSettings.vibrantBass))
                        }

                        RushHairline()

                        // IntelliGainComp Auto Headroom
                        HStack {
                            Toggle(isOn: $engine.dspSettings.autoHeadroomComp) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Prevent Distortion")
                                        .font(.kres(12, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Text("Lowers the level a little so that boosts do not distort")
                                        .font(.kres(11))
                                        .foregroundStyle(RushTheme.secondaryText)
                                }
                            }
                            .toggleStyle(.switch)
                            .accessibilityLabel("Prevent Distortion")

                            Spacer()

                            Text(String(format: "%.1f dB", headroomDb))
                                .font(.kres(12, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(headroomDb < -0.1 ? .orange : RushTheme.secondaryText)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 12)

                    // Native Dolby Atmos & Apple Spatial Audio
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Image(systemName: "dot.radiowaves.left.and.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(appState.accent)
                                    Text("Dolby Atmos & Spatial Audio")
                                        .font(.kres(13, weight: .semibold))
                                        .foregroundStyle(.white)
                                }
                                Text("Native AVFoundation passthrough for E-AC-3, AC-3, and multichannel tracks")
                                    .font(.kres(11))
                                    .foregroundStyle(RushTheme.secondaryText)
                            }
                            Spacer(minLength: 8)
                            if let fmt = engine.liveAudioFormat, fmt.isSpatialPassthrough {
                                Text(fmt.isDolbyAtmos ? "Atmos Active" : "Multichannel")
                                    .font(.kres(10, weight: .bold))
                                    .foregroundStyle(appState.accent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(appState.accent.opacity(0.18), in: Capsule())
                            }
                        }

                        Picker("Dolby Atmos", selection: $engine.dolbyAtmosMode) {
                            ForEach(DolbyAtmosMode.allCases) { mode in
                                Text(LocalizedStringKey(mode.rawValue)).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        if let fmt = engine.liveAudioFormat, fmt.isSpatialPassthrough {
                            Text("Stereo DSP tap is bypassed automatically to preserve genuine spatial channels.")
                                .font(.kres(11))
                                .foregroundStyle(appState.accent.opacity(0.9))
                        }
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 12)

                    // Spatial Audio & Custom IR
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $engine.dspSettings.isSpatialEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Spatial Sound")
                                    .font(.kres(13, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("Makes the sound wider, or like a room you choose")
                                    .font(.kres(11))
                                    .foregroundStyle(RushTheme.secondaryText)
                            }
                        }
                        .toggleStyle(.switch)
                        .accessibilityLabel("Spatial Sound")

                        Picker("Spatial Sound", selection: $engine.dspSettings.spatialPreset) {
                            ForEach(SpatialPreset.choices(canOpenFiles: FilePanel.isAvailable)) { preset in
                                Text(LocalizedStringKey(preset.rawValue)).tag(preset)
                            }
                        }
                        .pickerStyle(.segmented)
                        // The switch above already carries the name.
                        .labelsHidden()
                        .disabled(!engine.dspSettings.isSpatialEnabled)

                        if engine.dspSettings.spatialPreset == .customIR {
                            HStack {
                                Text(engine.dspSettings.customIRPath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "–")
                                    .font(.kres(12))
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(1)
                                Spacer()
                                Button("Choose .wav IR…") {
                                    pickCustomIR()
                                }
                                .buttonStyle(.rush)
                                .controlSize(.small)
                            }
                        }
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 12)

                    // Late-Night Mode (Soft-Knee DRC + -0.5 dBFS Peak Limiter)
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Late-Night Mode")
                                .font(.kres(13, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("Lifts quiet passages and tames sudden peaks with a -0.5 dBFS limiter")
                                .font(.kres(11))
                                .foregroundStyle(RushTheme.secondaryText)
                        }

                        Picker("Late-Night Mode", selection: $engine.dspSettings.nightMode) {
                            ForEach(NightModePreset.allCases) { preset in
                                Text(LocalizedStringKey(preset.rawValue)).tag(preset)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .accessibilityLabel("Late-Night Mode")
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 12)

                    // Lyric-Aware Smart Mix
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: $engine.smartMixEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Smart Mix")
                                    .font(.kres(13, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("Times crossfades to vocal-free outro & intro windows and keeps albums gapless")
                                    .font(.kres(11))
                                    .foregroundStyle(RushTheme.secondaryText)
                            }
                        }
                        .toggleStyle(.switch)
                        .accessibilityLabel("Smart Mix")
                    }
                    .padding(14)
                    .rushElevatedCard(cornerRadius: 12)
                }
                .padding(20)
            }
        }
        .background(RushTheme.baseBackground)
        // An iPad has the height to show the equalizer's frequencies without scrolling.
        .sheetSize(width: 600, height: SystemDevice.isTouch ? 760 : 610)
        .onAppear {
            headroomDb = engine.dspSettings.computedHeadroomAttenuationDb()
        }
        .onChange(of: engine.dspSettings) { _, newSettings in
            headroomDb = newSettings.computedHeadroomAttenuationDb()
        }
    }

    /// A name with its control at the other end of the row, or below it on a phone.
    @ViewBuilder
    private func labsRow(@ViewBuilder name: () -> some View, @ViewBuilder control: () -> some View) -> some View {
        if SystemDevice.isTouch {
            SideOrBelow(minimumText: 200) {
                name()
                control()
            }
        } else {
            HStack {
                name()
                Spacer()
                control()
            }
        }
    }

    private func pickCustomIR() {
        if let url = FilePanel.openFile(type: .wav) {
            appState.engine.dspSettings.customIRPath = url.path
            appState.engine.dspSettings.isSpatialEnabled = true
            appState.engine.dspSettings.spatialPreset = .customIR
        }
    }

    private func handleAutoEqImport(_ result: Result<URL, Error>, engine: DualDeckAudioEngine) {
        switch result {
        case .failure(let error):
            autoEqImportStatus = error.localizedDescription
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                guard data.count <= AutoEqProfileParser.maxBytes,
                      let text = String(data: data, encoding: .utf8) else {
                    autoEqImportStatus = "File must be UTF-8 text (≤ 64 KB)."
                    return
                }
                let profile = try AutoEqProfileParser.parse(text, name: url.deletingPathExtension().lastPathComponent)
                engine.dspSettings.bandGains = profile.bandGains10().map(Double.init)
                engine.dspSettings.preset = .custom
                engine.dspSettings.isEQEnabled = true
                if let deviceId = AudioDeviceProfileManager.shared.activeDevice?.id {
                    let currentMax = AudioDeviceProfileManager.shared.profiles[deviceId]?.maxVolume
                    AudioDeviceProfileManager.shared.setSafetyLimits(
                        maxVolume: currentMax,
                        preampDb: -profile.headroomAttenuationDb,
                        for: deviceId
                    )
                    engine.refreshOutputVolume()
                }
                let trimText = String(format: "%.1f dB", -profile.headroomAttenuationDb)
                autoEqImportStatus = "Applied \(profile.name) (\(profile.filters.count) filters, preamp \(trimText))"
            } catch {
                autoEqImportStatus = "Invalid AutoEq file."
            }
        }
    }
}

/// A band's level, without the "-0" that a small cut would round to.
func equalizerGainText(_ db: Double) -> String {
    let whole = db.rounded()
    return whole == 0 ? "0" : String(format: "%+.0f", whole)
}

private struct VerticalEQSlider: View {
    @Binding var value: Double // -12 ... +12
    let accent: Color
    let band: String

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
        .focusable(interactions: .activate)
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            step(press.key == .upArrow ? 1 : -1)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(band) Hz"))
        .accessibilityValue(Text(verbatim: "\(equalizerGainText(value)) dB"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Reset") { value = 0 }
    }

    private func step(_ db: Double) {
        value = max(-12, min(12, value.rounded() + db))
    }
}
