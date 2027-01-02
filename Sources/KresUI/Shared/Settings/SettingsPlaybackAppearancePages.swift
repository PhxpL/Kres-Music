import RushCore
import SwiftUI

// MARK: - Appearance

struct AppearanceSettings: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @AppStorage("rush.station.ambientVideo") private var stationAmbientVideoEnabled = true

    private static let strengths: [(name: LocalizedStringKey, value: Double)] = [
        ("Low", 0.15),
        ("Medium", 0.48),
        ("High", 0.88)
    ]

    var body: some View {
        @Bindable var state = appState
        @Bindable var extras = appState.extras
        @Bindable var custom = appState.customization

        SettingsGroup("Layout") {
            SettingsCardChoice(
                "Interface Density",
                subtitle: "Adjusts row padding, section spacing, and card gaps across lists and shelves.",
                options: UIDensity.allCases,
                selection: $state.uiDensity,
                icon: Self.densityIcon(for:),
                name: \.name,
                detail: Self.densityDetail(for:)
            )
        }

        if AppFeature.visualizer.isAvailable() {
            SettingsGroup("Full-Screen Player") {
                SettingsChoice(
                    "Visualizer",
                    icon: "waveform.path",
                    options: VisualizerStyle.allCases,
                    selection: $extras.visualizer,
                    name: \.name
                )
                SettingsChoice(
                    "Cover Style",
                    icon: "record.circle",
                    options: CoverStyle.allCases,
                    selection: $extras.coverStyle,
                    name: \.name
                )
                if extras.coverStyle == .turntable {
                    SettingsChoice(
                        "Record",
                        icon: "opticaldisc",
                        options: RecordStyle.allCases,
                        selection: $extras.record,
                        name: \.name
                    )
                }
            }
        }

        SettingsGroup("Player & Lyrics") {
            SettingsChoice("Player Layout", icon: "rectangle.split.2x1", options: PlayerLayout.allCases, selection: $custom.playerLayout, name: \.label)
            SettingsToggle("Art Transition", icon: "square.on.square", isOn: $custom.artTransition)
            SettingsToggle("Show Best Part", icon: "star.circle", help: "Jump to the song's chorus or highlight from the cover", isOn: $custom.showBestPart)
            SettingsToggle("Hide Volume Bar", icon: "speaker.slash", isOn: $custom.hideVolumeBar)
            SettingsToggle("Hide Lyrics Preview", icon: "text.bubble", isOn: $custom.hideLyricsPreview)
            SettingsToggle("Blur Unfocused Lyrics", icon: "drop", isOn: $custom.blurUnfocusedLyrics)
        }

        SettingsGroup {
            SettingsToggle("Explicit Badges", icon: "e.square", isOn: $custom.showExplicitBadges)
        }

        SettingsGroup("Glass") {
            VStack(alignment: .leading, spacing: 12) {
                SettingsSlider(
                    title: "Glass Strength",
                    value: Text(verbatim: percent(state.glassTintLevel)),
                    position: $state.glassTintLevel,
                    range: 0...1,
                    icon: "sparkles"
                )
                HStack(spacing: 8) {
                    ForEach(Self.strengths, id: \.value) { strength in
                        Button(strength.name) {
                            let reduce = sysReduceMotion || state.reduceMotionOverride
                            withAnimation(RushMotion.ui(reduceMotion: reduce)) {
                                state.glassTintLevel = strength.value
                            }
                            RushHaptics.alignment()
                        }
                        .buttonStyle(.rush(isSelected: abs(state.glassTintLevel - strength.value) < 0.08))
                    }
                    Spacer()
                    if abs(state.glassTintLevel - RustGlassMaterial.defaultGlassTint) > 0.02 {
                        Button("Reset") { state.glassTintLevel = RustGlassMaterial.defaultGlassTint }
                    }
                }
                .controlSize(.small)
            }
        }

        SettingsGroup(AppFeature.seeThroughWindow.isAvailable() ? "Window" : nil) {
            if AppFeature.seeThroughWindow.isAvailable() {
                SettingsCardChoice(
                    "Window Material",
                    subtitle: state.windowMaterialMode.detailDescription,
                    options: WindowMaterialMode.allCases,
                    selection: $state.windowMaterialMode,
                    icon: Self.materialIcon(for:),
                    name: \.name,
                    detail: Self.materialDetail(for:)
                )
                SettingsToggle(
                    "Smart Auto Material",
                    subtitle: "Step down automatically when unfocused or in Battery Saver.",
                    icon: "leaf",
                    isOn: $state.windowMaterialSmartAuto
                )
                if state.windowMaterialMode != .solid {
                    SettingsSlider(
                        title: "Transparency",
                        value: Text(verbatim: percent(state.backdropTransparency)),
                        position: Binding {
                            state.backdropTransparency
                        } set: { new in
                            RushHaptics.fireIfCrossedDetent(
                                from: state.backdropTransparency,
                                to: new,
                                detents: [0.42, 0.50]
                            )
                            state.backdropTransparency = new
                        },
                        range: 0.15...0.85
                    )
                }
            }
            SettingsToggle(
                "Follow the Song's Color",
                subtitle: state.windowMaterialMode == .solid
                    ? "Off in Solid mode to keep a single uniform background color."
                    : nil,
                icon: "paintpalette",
                isOn: $state.songReactiveBackdropEnabled
            )
            .disabled(state.windowMaterialMode == .solid)
            .opacity(state.windowMaterialMode == .solid ? 0.55 : 1.0)
            SettingsToggle(
                "Moving Covers",
                icon: "film",
                isOn: $state.movingCoversEnabled
            )
            SettingsToggle(
                "Station Live Video Background",
                subtitle: "Show a dimmed live video backdrop when playing a YouTube Station in Now Playing and Lock Screen.",
                icon: "dot.radiowaves.left.and.right",
                isOn: $stationAmbientVideoEnabled
            )
        }

        SettingsGroup("Accessibility") {
            SettingsToggle(
                "Reduce Transparency",
                icon: "circle.lefthalf.filled",
                isOn: $state.reduceTransparencyOverride
            )
            SettingsToggle(
                "Reduce Motion",
                icon: "figure.walk.motion",
                isOn: $state.reduceMotionOverride
            )
        }
    }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }

    private static func densityIcon(for density: UIDensity) -> String {
        switch density {
        case .crate: "rectangle.grid.1x2"
        case .studio: "list.bullet.indent"
        case .lounge: "square.grid.2x2"
        }
    }

    private static func densityDetail(for density: UIDensity) -> LocalizedStringKey {
        switch density {
        case .crate: "Compact rows"
        case .studio: "Balanced default"
        case .lounge: "Spacious & airy"
        }
    }

    private static func materialIcon(for mode: WindowMaterialMode) -> String {
        switch mode {
        case .solid: "rectangle.fill"
        case .chromeGlass: "sidebar.left"
        case .fullWindow: "macwindow"
        }
    }

    private static func materialDetail(for mode: WindowMaterialMode) -> LocalizedStringKey {
        switch mode {
        case .solid: "Opaque window"
        case .chromeGlass: "Glass chrome only"
        case .fullWindow: "Full translucency"
        }
    }
}

/// 3-column selectable layout card group using existing Settings colors (no new palette).
private struct SettingsCardChoice<Option: Identifiable & Equatable>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    let options: [Option]
    @Binding var selection: Option
    let icon: (Option) -> String
    let name: (Option) -> LocalizedStringKey
    let detail: (Option) -> LocalizedStringKey

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        options: [Option],
        selection: Binding<Option>,
        icon: @escaping (Option) -> String,
        name: @escaping (Option) -> LocalizedStringKey,
        detail: @escaping (Option) -> LocalizedStringKey
    ) {
        self.title = title
        self.subtitle = subtitle
        self.options = options
        _selection = selection
        self.icon = icon
        self.name = name
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.kres(14.5, weight: .semibold))
                    .foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.kres(12.5))
                        .foregroundStyle(.white.opacity(contrast == .increased ? 0.86 : 0.72))
                }
            }

            HStack(spacing: 10) {
                ForEach(options) { option in
                    let isSelected = selection == option
                    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                    Button {
                        let reduce = sysReduceMotion || appState.reduceMotionOverride
                        withAnimation(RushMotion.ui(reduceMotion: reduce)) {
                            selection = option
                        }
                        RushHaptics.alignment()
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: icon(option))
                                    .font(.kres(.subhead, weight: .semibold))
                                    .foregroundStyle(isSelected ? appState.accent : .white.opacity(0.76))
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.kres(.caption, weight: .semibold))
                                        .foregroundStyle(appState.accent)
                                }
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name(option))
                                    .font(.kres(13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(detail(option))
                                    .font(.kres(11.5))
                                    .foregroundStyle(.white.opacity(contrast == .increased ? 0.78 : 0.62))
                                    .lineLimit(1)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            isSelected ? appState.accent.opacity(0.14) : Color.white.opacity(0.045),
                            in: shape
                        )
                        .overlay {
                            shape.strokeBorder(
                                isSelected ? appState.accent.opacity(0.55) : Color.white.opacity(contrast == .increased ? 0.22 : 0.10),
                                lineWidth: isSelected ? 1.25 : 0.75
                            )
                        }
                        .contentShape(shape)
                    }
                    .buttonStyle(RushPressStyle(pressedScale: 0.985))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Playback

struct PlaybackSettings: View {
    @Environment(AppState.self) private var appState
    /// Shown from Settings itself, so Done comes back here.
    let onOpenAudioLabs: () -> Void

    var body: some View {
        @Bindable var engine = appState.engine
        @Bindable var custom = appState.customization
        @AppStorage(PlayerTimeDisplayMode.storageKey) var timeModeRaw = PlayerTimeDisplayMode.total.rawValue

        SettingsGroup(footer: "Dolby Atmos uses native Spatial Audio passthrough for multichannel tracks.") {
            SettingsRow("Streaming Quality", icon: "waveform") {
                Picker("Streaming Quality", selection: $engine.audioQuality) {
                    ForEach(AudioQuality.allCases, id: \.self) { quality in
                        Text(verbatim: quality.label).tag(quality)
                    }
                }
                .controlSize(.regular)
                .tint(.white)
            }
            SettingsSlider(
                title: "Crossfade",
                value: engine.crossfadeSeconds < 1 ? Text("Gapless") : Text("\(Int(engine.crossfadeSeconds)) s"),
                position: $engine.crossfadeSeconds,
                range: 0...12,
                step: 1,
                icon: "arrow.triangle.2.circlepath"
            )
            SettingsSlider(
                title: "Playback Speed",
                value: Text(verbatim: String(format: "%.2g×", engine.playbackRate)),
                position: Binding(
                    get: { Double(engine.playbackRate) },
                    set: { engine.playbackRate = Float($0) }
                ),
                range: 0.5...2.0,
                step: 0.05,
                icon: "gauge.with.needle"
            ) {
                if abs(engine.playbackRate - 1.0) > 0.01 {
                    Button("1×") { engine.playbackRate = 1.0 }
                }
            }
            SettingsRow("Skip Step", icon: "goforward.10") {
                Picker("Skip Step", selection: $custom.skipStepSeconds) {
                    Text("5 s").tag(5.0)
                    Text("10 s").tag(10.0)
                    Text("15 s").tag(15.0)
                    Text("30 s").tag(30.0)
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
            }
            SettingsRow("Time Label Display", icon: "clock") {
                Picker("Time Label Display", selection: $timeModeRaw) {
                    Text("Total").tag(PlayerTimeDisplayMode.total.rawValue)
                    Text("Remaining").tag(PlayerTimeDisplayMode.remaining.rawValue)
                    Text("End Time").tag(PlayerTimeDisplayMode.endTime.rawValue)
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
            }
            SettingsToggle(
                "Smooth Volume",
                icon: "speaker.wave.2",
                help: "Uses a perceptual curve for finer volume control at low levels",
                isOn: $engine.isSmoothVolumeEnabled
            )
            SettingsToggle(
                "SponsorBlock",
                icon: "forward.end.alt",
                help: "Skips intros, outros, and non-music segments using SponsorBlock",
                isOn: $engine.isSponsorBlockEnabled
            )
            SettingsToggle(
                "Skip Disliked Songs",
                icon: "hand.thumbsdown",
                help: "Automatically skips songs you disliked when advancing the queue",
                isOn: $engine.isSkipDislikedEnabled
            )
            SettingsRow(
                "Dolby Atmos",
                icon: "dot.radiowaves.left.and.right",
                help: "Native Spatial Audio passthrough for Atmos & multichannel tracks"
            ) {
                Picker("Dolby Atmos", selection: $engine.dolbyAtmosMode) {
                    ForEach(DolbyAtmosMode.allCases) { mode in
                        Text(LocalizedStringKey(mode.rawValue)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
            }
            SettingsToggle("AutoPlay Similar Songs", icon: "infinity", isOn: $engine.isAutoPlayEnabled)
            SettingsToggle("Mix Album Tracks", icon: "shuffle.circle", isOn: $custom.mixAlbumTracks)
            SettingsToggle("Even Out Volume", icon: "speaker.wave.2", isOn: $engine.loudnessNormalization)
            SettingsToggle(
                "Skip Silence",
                icon: "forward.end",
                help: "Speeds smoothly through quiet gaps",
                isOn: $engine.skipSilence
            )
            SettingsToggle(
                "Fade Out Before Pausing",
                icon: "moon.zzz",
                help: "Smoothly lowers volume when pausing",
                isOn: $engine.fadeOutOnPause
            )
            SettingsToggle(
                "Don't Repeat in Session",
                icon: "repeat.1",
                help: "AutoPlay skips songs already played this session",
                isOn: $engine.noRepeatInSession
            )
        }

        SettingsGroup {
            SettingsRow("Audio Labs", icon: "slider.horizontal.3") {
                Button("Open…", action: onOpenAudioLabs)
            }
        }
    }
}
