import RushCore
import SwiftUI

// MARK: - Mini Player & Trackpad

struct MiniPlayerSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var extras = appState.extras
        @Bindable var custom = appState.customization

        if AppFeature.miniPlayer.isAvailable() {
            SettingsGroup {
                SettingsRow("Floating Mini Player", icon: "pip") {
                    Button(appState.isMiniPlayerVisible ? "Hide" : "Show") {
                        appState.toggleMiniPlayer()
                    }
                    .buttonStyle(.rushProminent)
                }
                SettingsToggle("Always on Top", icon: "pin", isOn: $custom.miniPlayerAlwaysOnTop)
                SettingsToggle("Compact Strip", icon: "rectangle.compress.vertical", isOn: $custom.miniPlayerCompactDefault)
                SettingsToggle("Swipe to Skip", icon: "hand.draw", isOn: $custom.miniPlayerSwipeToSkip)
                SettingsToggle("Scroll for Volume", icon: "speaker.wave.2", isOn: $custom.miniPlayerScrollVolume)
            }
        }

        if AppFeature.trackpadBass.isAvailable() {
            SettingsGroup("Trackpad") {
                SettingsToggle("Feel the Bass", icon: "hand.tap", isOn: $extras.trackpadBass)
                if extras.trackpadBass {
                    SettingsSlider(
                        title: "Strength",
                        value: Text(verbatim: extras.trackpadBassStrength.formatted(.percent.precision(.fractionLength(0)))),
                        position: $extras.trackpadBassStrength,
                        range: 0.1...1,
                        step: 0.1,
                        icon: "waveform"
                    )
                    .onChange(of: extras.trackpadBassStrength) { _, strength in
                        AppState.surfaces?.tryTrackpadBass(strength: strength)
                    }
                }
            }
        }
    }
}

// MARK: - Desktop Pet

struct DesktopPetSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var extras = appState.extras
        @Bindable var custom = appState.customization

        if AppFeature.desktopPet.isAvailable() {
            SettingsGroup {
                SettingsToggle("Show Desktop Pet", icon: "pawprint", isOn: $extras.isPetVisible)
                if extras.isPetVisible {
                    PetChooser()
                    SettingsRow("Name", icon: "character.cursor.ibeam") {
                        SettingsField("Name", text: $extras.petName).frame(width: 180)
                    }
                    SettingsSlider(
                        title: "Size",
                        value: Text(verbatim: extras.petSize.formatted(.percent.precision(.fractionLength(0)))),
                        position: $extras.petSize,
                        range: 0.6...1.8,
                        step: 0.1,
                        icon: "arrow.up.left.and.arrow.down.right"
                    )
                    SettingsToggle("Song Bubble", icon: "text.bubble", isOn: $custom.petShowsSongBubble)
                }
            }
        }
    }
}

// MARK: - Lyrics

struct LyricsSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState
        @Bindable var extras = appState.lyricExtras

        SettingsGroup {
            SettingsSlider(
                title: "Lyrics Timing",
                value: Text(verbatim: String(format: "%+.1f s", state.defaultLyricsOffsetSeconds)),
                position: $state.defaultLyricsOffsetSeconds,
                range: -5...5,
                step: 0.2,
                icon: "timer"
            ) {
                if abs(state.defaultLyricsOffsetSeconds) >= 0.05 {
                    Button("Reset") {
                        state.defaultLyricsOffsetSeconds = 0
                        state.lyricsOffsetSeconds = 0
                    }
                }
            }
            SettingsRow("Where Lyrics Come From", icon: "text.quote", help: "BetterLyrics · lrc.red · LRCLIB · YouTube") {
                if let document = state.currentLyrics {
                    Text(verbatim: document.source.rawValue)
                        .font(.kres(12, weight: .semibold))
                        .foregroundStyle(state.accent)
                }
            }
        }

        SettingsGroup {
            SettingsRow("Translate Lyrics Into", icon: "character.book.closed") {
                Picker("Translate Lyrics Into", selection: $extras.chosenTarget) {
                    Text(SystemDevice.isTouch ? "Same as This Device" : "Same as This Mac").tag(String?.none)
                    Divider()
                    ForEach(LyricExtras.targets, id: \.self) { target in
                        Text(verbatim: LyricExtras.name(of: target)).tag(String?.some(target))
                    }
                }
                .controlSize(.regular)
                .tint(.white)
            }
            SettingsToggle(
                "Translate Without Google",
                icon: "cpu",
                isOn: $extras.staysOnDevice
            )
        }

        DesktopLyricsSettingsView()
    }
}

// MARK: - Desktop Lyrics

struct DesktopLyricsSettingsView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        if AppFeature.desktopLyrics.isAvailable() {
            let lyricSettings = Bindable(appState.desktopLyricsSettings)
            SettingsGroup {
                SettingsToggle("Desktop Lyrics", icon: "captions.bubble", isOn: $state.isDesktopLyricsVisible)
                if state.isDesktopLyricsVisible {
                    SettingsRow("Placement", icon: "macwindow.on.rectangle") {
                        Picker("Placement", selection: lyricSettings.placement) {
                            ForEach(DesktopLyricsPlacement.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }

                    if appState.desktopLyricsSettings.placement == .floatingGlass {
                        SettingsToggle(
                            "Let Clicks Through",
                            icon: "cursorarrow.click",
                            isOn: $state.desktopLyricsIgnoreClicks
                        )
                    } else {
                        SettingsRow("Position", icon: "rectangle.center.inset.filled") {
                            HStack(spacing: 8) {
                                Picker("Position", selection: lyricSettings.positionPreset) {
                                    ForEach(DesktopLyricsPositionPreset.allCases) { preset in
                                        Text(preset.label).tag(preset)
                                    }
                                }
                                .labelsHidden()
                                .controlSize(.regular)
                                .tint(.white)

                                Button(appState.desktopLyricsSettings.isRepositioningWallpaper ? "Done" : "Drag…") {
                                    appState.desktopLyricsSettings.isRepositioningWallpaper.toggle()
                                }
                                .controlSize(.small)
                            }
                        }
                    }

                    SettingsChoice(
                        "Second Line",
                        icon: "text.aligncenter",
                        options: DesktopLyricsSecondLine.allCases,
                        selection: lyricSettings.secondLineMode,
                        name: \.label
                    )

                    SettingsToggle("Word-by-Word Highlight", icon: "text.word.spacing", isOn: lyricSettings.wordByWordHighlight)
                    SettingsToggle("Hide When Paused", icon: "pause.circle", isOn: lyricSettings.hideWhenPaused)

                    SettingsDisclosure(title: "Typography, Color & Layout", subtitle: "Font, weight, size, alignment, opacity, shadow, width, and animation", icon: "textformat") {
                        SettingsRow("Font", icon: "textformat") {
                            Picker("Font", selection: lyricSettings.fontDesign) {
                                ForEach(DesktopLyricsFontDesign.allCases) { design in
                                    Text(design.label).tag(design)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }

                        SettingsRow("Weight", icon: "bold") {
                            Picker("Weight", selection: lyricSettings.fontWeight) {
                                ForEach(DesktopLyricsFontWeight.allCases) { weight in
                                    Text(weight.label).tag(weight)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }

                        SettingsSlider(
                            title: "Size",
                            value: Text(verbatim: "\(Int(appState.desktopLyricsSettings.fontSize)) pt"),
                            position: lyricSettings.fontSize,
                            range: 18...64,
                            step: 2,
                            icon: "textformat.size"
                        )

                        SettingsChoice(
                            "Alignment",
                            icon: "text.alignleft",
                            options: DesktopLyricsTextAlignment.allCases,
                            selection: lyricSettings.textAlignment,
                            name: \.label
                        )

                        SettingsRow("Color", icon: "paintpalette") {
                            Picker("Color", selection: lyricSettings.colorMode) {
                                ForEach(DesktopLyricsColorMode.allCases) { color in
                                    Text(color.label).tag(color)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }

                        SettingsSlider(
                            title: "Text Opacity",
                            value: Text(
                                verbatim: appState.desktopLyricsSettings.textOpacity
                                    .formatted(.percent.precision(.fractionLength(0)))
                            ),
                            position: lyricSettings.textOpacity,
                            range: 0.5...1.0,
                            step: 0.05,
                            icon: "circle.lefthalf.striped.horizontal"
                        )

                        SettingsChoice(
                            "Shadow",
                            icon: "shadow",
                            options: DesktopLyricsShadowStrength.allCases,
                            selection: lyricSettings.shadowStrength,
                            name: \.label
                        )

                        SettingsRow("Movement", icon: "sparkles") {
                            Picker("Movement", selection: lyricSettings.animationStyle) {
                                ForEach(DesktopLyricsAnimation.allCases) { anim in
                                    Text(anim.label).tag(anim)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }

                        SettingsSlider(
                            title: "Max Width",
                            value: Text(verbatim: "\(Int(appState.desktopLyricsSettings.maxWidth)) pt"),
                            position: lyricSettings.maxWidth,
                            range: 520...1200,
                            step: 20,
                            icon: "arrow.left.and.right"
                        )

                        if appState.desktopLyricsSettings.placement == .wallpaper {
                            SettingsSlider(
                                title: "Vertical Margin",
                                value: Text(verbatim: "\(Int(appState.desktopLyricsSettings.verticalOffset)) pt"),
                                position: lyricSettings.verticalOffset,
                                range: 16...160,
                                step: 8,
                                icon: "arrow.up.and.down"
                            )
                        }

                        SettingsRow("Reset Style Defaults", icon: "arrow.counterclockwise") {
                            Button("Reset") {
                                appState.desktopLyricsSettings.resetDefaults()
                                appState.showResetNotice(String(localized: "Desktop Lyrics"))
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Notch Player

struct NotchPlayerSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState
        let custom = Bindable(appState.customization)

        if !SystemDevice.isTouch {
            SettingsGroup {
                SettingsToggle("Notch Player", icon: "macbook", isOn: $state.isNotchPlayerEnabled)
                if appState.isNotchPlayerEnabled {
                    SettingsRow("Display Placement", icon: "display") {
                        Picker("Display Placement", selection: custom.notchDisplayMode) {
                            ForEach(NotchDisplayMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }
                    SettingsChoice(
                        "Resting View",
                        icon: "rectangle.compress.vertical",
                        options: NotchRestingStyle.allCases,
                        selection: custom.notchRestingStyle,
                        name: \.label
                    )
                    SettingsChoice(
                        "Surface Style",
                        icon: "circle.lefthalf.filled",
                        options: NotchSurfaceStyle.allCases,
                        selection: custom.notchSurfaceStyle,
                        name: \.label
                    )
                    SettingsRow("Accent Color", icon: "paintpalette") {
                        Picker("Accent Color", selection: custom.notchAccentColorMode) {
                            ForEach(NotchAccentColorMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }
                    SettingsToggle("Show Synced Lyrics", icon: "quote.bubble", isOn: $state.notchShowsLyrics)
                    SettingsToggle("Show Album Art", icon: "photo", isOn: $state.notchShowsArtwork)
                    SettingsToggle("Show Song-Colored Equalizer", icon: "waveform", isOn: $state.notchShowsEqualizer)
                    SettingsDisclosure(title: "Size, Motion & Glow", subtitle: "Width, height, artwork size, spring feel, and glow", icon: "slider.horizontal.3") {
                        SettingsSlider(
                            title: "Expanded Width",
                            value: Text(verbatim: "\(Int(appState.customization.notchExpandedWidth)) pt"),
                            position: custom.notchExpandedWidth,
                            range: 320...520,
                            step: 4,
                            icon: "arrow.left.and.right"
                        )
                        SettingsSlider(
                            title: "Expanded Height",
                            value: Text(verbatim: "\(Int(appState.customization.notchExpandedHeight)) pt"),
                            position: custom.notchExpandedHeight,
                            range: 108...168,
                            step: 2,
                            icon: "arrow.up.and.down"
                        )
                        SettingsSlider(
                            title: "Artwork Size",
                            value: Text(verbatim: "\(Int(appState.customization.notchArtworkSize)) pt"),
                            position: custom.notchArtworkSize,
                            range: 38...64,
                            step: 2,
                            icon: "photo"
                        )
                        SettingsSlider(
                            title: "Spring Speed",
                            value: Text(verbatim: String(format: "%.2fs", appState.customization.notchSpringResponse)),
                            position: custom.notchSpringResponse,
                            range: 0.18...0.60,
                            step: 0.02,
                            icon: "hare"
                        )
                        SettingsSlider(
                            title: "Spring Smoothness",
                            value: Text(verbatim: String(format: "%.2f", appState.customization.notchSpringDamping)),
                            position: custom.notchSpringDamping,
                            range: 0.55...1.00,
                            step: 0.01,
                            icon: "waveform.path.ecg"
                        )
                        SettingsSlider(
                            title: "Artwork Glow",
                            value: Text(verbatim: "\(Int(appState.customization.notchGlowIntensity * 100))%"),
                            position: custom.notchGlowIntensity,
                            range: 0.0...0.65,
                            step: 0.05,
                            icon: "sparkles"
                        )
                        SettingsSlider(
                            title: "Corner Roundness",
                            value: Text(verbatim: "\(Int(appState.customization.notchCornerRadius)) pt"),
                            position: custom.notchCornerRadius,
                            range: 10...24,
                            step: 1,
                            icon: "square.on.circle"
                        )
                        SettingsRow("Width Behavior", icon: "ruler") {
                            Picker("Width Behavior", selection: custom.notchWidthMode) {
                                ForEach(NotchWidthMode.allCases) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }
                        if appState.customization.notchWidthMode == .custom {
                            SettingsSlider(
                                title: "Custom Resting Width",
                                value: Text(verbatim: "\(Int(appState.customization.notchCustomWidth)) pt"),
                                position: custom.notchCustomWidth,
                                range: 260...560,
                                step: 10,
                                icon: "ruler"
                            )
                        }
                        SettingsToggle("Show Lyric Translation", icon: "character.book.closed", isOn: custom.notchShowsTranslation)
                        SettingsToggle("Expand Controls on Hover", icon: "cursorarrow.motionlines", isOn: custom.notchExpandOnHover)
                        SettingsToggle("Show Progress Bar on Hover", icon: "minus.rectangle", isOn: custom.notchShowProgressOnHover)
                        SettingsToggle("Show Like Button on Hover", icon: "heart", isOn: custom.notchShowLikeOnHover)
                        SettingsToggle("Trackpad Swipe to Skip", icon: "hand.draw", isOn: custom.notchSwipeToSkip)
                        SettingsToggle("Scroll Wheel for Volume", icon: "speaker.wave.2", isOn: custom.notchScrollForVolume)
                        SettingsToggle("Hide in Full-Screen Apps", icon: "rectangle.expand.vertical", isOn: $state.notchHideInFullScreen)
                        if appState.notchHideInFullScreen {
                            SettingsToggle("Reveal at Top Screen Edge", icon: "arrow.up.to.line", isOn: custom.notchRevealAtTopEdge)
                        }
                        SettingsRow("Reset Notch Defaults", icon: "arrow.counterclockwise") {
                            Button("Reset") {
                                appState.customization.resetNotchDefaults()
                                appState.showResetNotice(String(localized: "Notch Player"))
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Quick Search

struct QuickSearchSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState
        let custom = Bindable(appState.customization)

        if !SystemDevice.isTouch {
            SettingsGroup {
                SettingsRow("Quick Search", icon: "sparkle.magnifyingglass") {
                    Button(appState.isQuickSearchVisible ? "Close" : "Open…") {
                        AppState.surfaces?.toggleQuickSearch(appState: appState)
                    }
                    .buttonStyle(.rushProminent)
                }

                #if os(macOS)
                SettingsRow("Shortcut", icon: "keyboard") {
                    ShortcutRecorderButton(action: .quickSearch, standalone: true)
                }
                #endif

                SettingsDisclosure(
                    title: "More Options",
                    icon: "slider.horizontal.3"
                ) {
                    SettingsChoice(
                        "Position",
                        icon: "macwindow",
                        options: QuickSearchPlacement.allCases,
                        selection: custom.quickSearchPlacement,
                        name: \.label
                    )
                    SettingsChoice(
                        "Default Action",
                        icon: "play.fill",
                        options: QuickSearchDefaultAction.allCases,
                        selection: custom.quickSearchDefaultAction,
                        name: \.label
                    )
                    SettingsChoice(
                        "When Song Matched",
                        icon: "sparkles",
                        options: SongRecognitionMatchBehavior.allCases,
                        selection: custom.recognitionOnMatch,
                        name: \.label
                    )
                    SettingsSlider(
                        title: "Listening Timeout",
                        value: Text(verbatim: "\(Int(appState.customization.recognitionTimeoutSeconds)) s"),
                        position: custom.recognitionTimeoutSeconds,
                        range: 6...24,
                        step: 2,
                        icon: "timer"
                    )
                    SettingsToggle("Pause Playback While Listening", icon: "pause.circle", isOn: custom.recognitionPauseMusic)
                    SettingsToggle("Resume Playback If No Match", icon: "play.circle", isOn: custom.recognitionResumeOnNoMatch)
                    SettingsToggle("Auto-Copy Matched Title & Artist", icon: "doc.on.doc", isOn: custom.recognitionAutoCopy)
                    SettingsRow("Apple Shortcut", subtitle: "Uses macOS Recognize Music (free, no token)", icon: "wand.and.stars") {
                        HStack(spacing: 8) {
                            #if os(macOS)
                            Button("Add Shortcut…") {
                                if let url = SongRecognizer.installShortcutURL() ?? URL(string: "shortcuts://gallery") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .controlSize(.small)
                            Button("Run") {
                                if let url = SongRecognizer.runShortcutURL(name: SongRecognizer.defaultShortcutName) {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .controlSize(.small)
                            #endif
                        }
                    }
                    SettingsRow("Maximum Results", icon: "list.number") {
                        Picker("Maximum Results", selection: custom.quickSearchMaxResults) {
                            Text("6").tag(6)
                            Text("10").tag(10)
                            Text("12").tag(12)
                            Text("15").tag(15)
                            Text("20").tag(20)
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }
                    SettingsRow("Search Speed", icon: "bolt") {
                        Picker("Search Speed", selection: custom.quickSearchDebounceMs) {
                            Text("Instant (100 ms)").tag(100)
                            Text("Balanced (180 ms)").tag(180)
                            Text("Relaxed (350 ms)").tag(350)
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }
                    SettingsToggle("Search YouTube Music", icon: "play.rectangle", isOn: custom.quickSearchIncludeYouTube)
                    SettingsToggle("Instant Local & History Matches", icon: "clock.arrow.circlepath", isOn: custom.quickSearchIncludeLocal)
                    SettingsToggle("Search Subsonic / Navidrome Server", icon: "server.rack", isOn: custom.quickSearchIncludeSubsonic)
                    SettingsToggle("Show Album Artwork", icon: "photo", isOn: custom.quickSearchShowArtwork)
                    SettingsToggle("Show Track Duration", icon: "clock", isOn: custom.quickSearchShowDuration)
                    SettingsToggle("Show Source Tags", icon: "tag", isOn: custom.quickSearchShowSourceTags)
                    SettingsToggle("Show Queue When Empty", icon: "list.bullet", isOn: custom.quickSearchShowQueueWhenEmpty)
                    SettingsToggle("Close Automatically After Playing", icon: "xmark.circle", isOn: custom.quickSearchAutoClose)
                }
            }
        }
    }
}
