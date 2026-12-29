import Foundation
import Observation
import SwiftUI

// MARK: - Notch Player Customization

enum NotchDisplayMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case auto
    case alwaysUnderMenuBar
    case builtInOnly
    case activeScreen

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .auto: "Automatic"
        case .alwaysUnderMenuBar: "Below Menu Bar"
        case .builtInOnly: "Built-In Display"
        case .activeScreen: "Follow Cursor"
        }
    }
}

enum NotchWidthMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case autoFitPerSong
    case compact
    case wide
    case custom

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .autoFitPerSong: "Auto-Fit Song"
        case .compact: "Compact"
        case .wide: "Wide"
        case .custom: "Custom"
        }
    }
}

enum NotchRestingStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case lyricsAndArtwork
    case titleAndArtist
    case minimalEqualizer

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .lyricsAndArtwork: "Lyrics & Cover"
        case .titleAndArtist: "Title & Artist"
        case .minimalEqualizer: "Minimal"
        }
    }
}

enum NotchSurfaceStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case pureBlack
    case liquidGlass

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .pureBlack: "Pure Black"
        case .liquidGlass: "Liquid Glass"
        }
    }
}

enum NotchAccentColorMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case albumAdaptive
    case pureWhite
    case warmAmber
    case softMint
    case skyBlue

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .albumAdaptive: "Album Color"
        case .pureWhite: "White"
        case .warmAmber: "Amber"
        case .softMint: "Mint"
        case .skyBlue: "Sky"
        }
    }

    func resolvedColor(albumAccent: Color) -> Color {
        switch self {
        case .albumAdaptive: albumAccent
        case .pureWhite: .white
        case .warmAmber: Color(red: 0.949, green: 0.604, blue: 0.380)
        case .softMint: Color(red: 0.38, green: 0.89, blue: 0.69)
        case .skyBlue: Color(red: 0.42, green: 0.72, blue: 1.0)
        }
    }
}

// MARK: - Quick Search Customization

enum QuickSearchPlacement: String, CaseIterable, Codable, Identifiable, Sendable {
    case topSpotlight
    case centerScreen

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .topSpotlight: "Top (Spotlight)"
        case .centerScreen: "Center of Screen"
        }
    }
}

enum QuickSearchDefaultAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case playNow
    case playNext
    case addToQueue

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .playNow: "Play Now"
        case .playNext: "Play Next"
        case .addToQueue: "Add to Queue"
        }
    }
}

// MARK: - Song Recognition Customization

enum SongRecognitionMatchBehavior: String, CaseIterable, Codable, Identifiable, Sendable {
    case showCard
    case autoPlay
    case addToUpNext

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .showCard: "Show Result"
        case .autoPlay: "Auto-Play Match"
        case .addToUpNext: "Add to Up Next"
        }
    }
}

enum SongRecognitionHUDPlacement: String, CaseIterable, Codable, Identifiable, Sendable {
    case topCenter
    case topRight
    case center

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .topCenter: "Top Center"
        case .topRight: "Top Right"
        case .center: "Center"
        }
    }
}

// MARK: - Player Layout

enum PlayerLayout: String, CaseIterable, Codable, Identifiable, Sendable {
    case classic
    case centered

    var id: String { rawValue }
    var label: LocalizedStringKey {
        switch self {
        case .classic: "Classic"
        case .centered: "Centered"
        }
    }
}

// MARK: - Unified Feature Customization Store

/// Persisted customization options for every KresMusic feature so everything can be configured
/// directly through Settings without needing to memorize keyboard shortcuts.
@MainActor
@Observable
final class FeatureCustomizationStore {
    private let defaults: UserDefaults
    @ObservationIgnored private var isApplying = false
    var onNotchChange: (() -> Void)?
    var onShortcutsToggle: ((Bool) -> Void)?

    // MARK: Notch Player
    var notchDisplayMode: NotchDisplayMode {
        didSet { save(notchDisplayMode.rawValue, "rush.notch.displayMode"); onNotchChange?() }
    }
    var notchWidthMode: NotchWidthMode {
        didSet { save(notchWidthMode.rawValue, "rush.notch.widthMode"); onNotchChange?() }
    }
    var notchCustomWidth: Double {
        didSet {
            let clamped = min(max(notchCustomWidth, 260), 560)
            if clamped != notchCustomWidth { notchCustomWidth = clamped; return }
            save(notchCustomWidth, "rush.notch.customWidth"); onNotchChange?()
        }
    }
    var notchRestingStyle: NotchRestingStyle {
        didSet { save(notchRestingStyle.rawValue, "rush.notch.restingStyle"); onNotchChange?() }
    }
    var notchSurfaceStyle: NotchSurfaceStyle {
        didSet { save(notchSurfaceStyle.rawValue, "rush.notch.surfaceStyle"); onNotchChange?() }
    }
    var notchCornerRadius: Double {
        didSet {
            let clamped = min(max(notchCornerRadius, 10), 24)
            if clamped != notchCornerRadius { notchCornerRadius = clamped; return }
            save(notchCornerRadius, "rush.notch.cornerRadius"); onNotchChange?()
        }
    }
    var notchShowsTranslation: Bool {
        didSet { save(notchShowsTranslation, "rush.notch.showsTranslation"); onNotchChange?() }
    }
    var notchExpandOnHover: Bool {
        didSet { save(notchExpandOnHover, "rush.notch.expandOnHover"); onNotchChange?() }
    }
    var notchShowProgressOnHover: Bool {
        didSet { save(notchShowProgressOnHover, "rush.notch.showProgressOnHover"); onNotchChange?() }
    }
    var notchShowLikeOnHover: Bool {
        didSet { save(notchShowLikeOnHover, "rush.notch.showLikeOnHover"); onNotchChange?() }
    }
    var notchSwipeToSkip: Bool {
        didSet { save(notchSwipeToSkip, "rush.notch.swipeToSkip"); onNotchChange?() }
    }
    var notchScrollForVolume: Bool {
        didSet { save(notchScrollForVolume, "rush.notch.scrollForVolume"); onNotchChange?() }
    }
    var notchRevealAtTopEdge: Bool {
        didSet { save(notchRevealAtTopEdge, "rush.notch.revealAtTopEdge"); onNotchChange?() }
    }
    var notchExpandedWidth: Double {
        didSet {
            let clamped = min(max(notchExpandedWidth, 320), 520)
            if clamped != notchExpandedWidth { notchExpandedWidth = clamped; return }
            save(notchExpandedWidth, "rush.notch.expandedWidth"); onNotchChange?()
        }
    }
    var notchExpandedHeight: Double {
        didSet {
            let clamped = min(max(notchExpandedHeight, 108), 168)
            if clamped != notchExpandedHeight { notchExpandedHeight = clamped; return }
            save(notchExpandedHeight, "rush.notch.expandedHeight"); onNotchChange?()
        }
    }
    var notchArtworkSize: Double {
        didSet {
            let clamped = min(max(notchArtworkSize, 38), 64)
            if clamped != notchArtworkSize { notchArtworkSize = clamped; return }
            save(notchArtworkSize, "rush.notch.artworkSize"); onNotchChange?()
        }
    }
    var notchSpringResponse: Double {
        didSet {
            let clamped = min(max(notchSpringResponse, 0.18), 0.60)
            if clamped != notchSpringResponse { notchSpringResponse = clamped; return }
            save(notchSpringResponse, "rush.notch.springResponse"); onNotchChange?()
        }
    }
    var notchSpringDamping: Double {
        didSet {
            let clamped = min(max(notchSpringDamping, 0.55), 1.00)
            if clamped != notchSpringDamping { notchSpringDamping = clamped; return }
            save(notchSpringDamping, "rush.notch.springDamping"); onNotchChange?()
        }
    }
    var notchAccentColorMode: NotchAccentColorMode {
        didSet { save(notchAccentColorMode.rawValue, "rush.notch.accentColorMode"); onNotchChange?() }
    }
    var notchGlowIntensity: Double {
        didSet {
            let clamped = min(max(notchGlowIntensity, 0.0), 0.65)
            if clamped != notchGlowIntensity { notchGlowIntensity = clamped; return }
            save(notchGlowIntensity, "rush.notch.glowIntensity"); onNotchChange?()
        }
    }

    // MARK: Quick Search
    var quickSearchPlacement: QuickSearchPlacement {
        didSet { save(quickSearchPlacement.rawValue, "rush.qs.placement") }
    }
    var quickSearchMaxResults: Int {
        didSet {
            let clamped = min(max(quickSearchMaxResults, 4), 25)
            if clamped != quickSearchMaxResults { quickSearchMaxResults = clamped; return }
            save(quickSearchMaxResults, "rush.qs.maxResults")
        }
    }
    var quickSearchIncludeYouTube: Bool {
        didSet { save(quickSearchIncludeYouTube, "rush.qs.includeYouTube") }
    }
    var quickSearchIncludeLocal: Bool {
        didSet { save(quickSearchIncludeLocal, "rush.qs.includeLocal") }
    }
    var quickSearchIncludeSubsonic: Bool {
        didSet { save(quickSearchIncludeSubsonic, "rush.qs.includeSubsonic") }
    }
    var quickSearchShowArtwork: Bool {
        didSet { save(quickSearchShowArtwork, "rush.qs.showArtwork") }
    }
    var quickSearchShowDuration: Bool {
        didSet { save(quickSearchShowDuration, "rush.qs.showDuration") }
    }
    var quickSearchShowSourceTags: Bool {
        didSet { save(quickSearchShowSourceTags, "rush.qs.showSourceTags") }
    }
    var quickSearchDefaultAction: QuickSearchDefaultAction {
        didSet { save(quickSearchDefaultAction.rawValue, "rush.qs.defaultAction") }
    }
    var quickSearchAutoClose: Bool {
        didSet { save(quickSearchAutoClose, "rush.qs.autoClose") }
    }
    var quickSearchDebounceMs: Int {
        didSet {
            let clamped = min(max(quickSearchDebounceMs, 80), 500)
            if clamped != quickSearchDebounceMs { quickSearchDebounceMs = clamped; return }
            save(quickSearchDebounceMs, "rush.qs.debounceMs")
        }
    }

    // MARK: Song Recognition (ShazamKit)
    var recognitionTimeoutSeconds: Double {
        didSet {
            let clamped = min(max(recognitionTimeoutSeconds, 6), 24)
            if clamped != recognitionTimeoutSeconds { recognitionTimeoutSeconds = clamped; return }
            save(recognitionTimeoutSeconds, "rush.rec.timeout")
        }
    }
    var recognitionPauseMusic: Bool {
        didSet { save(recognitionPauseMusic, "rush.rec.pauseMusic") }
    }
    var recognitionResumeOnNoMatch: Bool {
        didSet { save(recognitionResumeOnNoMatch, "rush.rec.resumeOnNoMatch") }
    }
    var recognitionOnMatch: SongRecognitionMatchBehavior {
        didSet { save(recognitionOnMatch.rawValue, "rush.rec.onMatch") }
    }
    var recognitionAutoCopy: Bool {
        didSet { save(recognitionAutoCopy, "rush.rec.autoCopy") }
    }
    var recognitionHUDPlacement: SongRecognitionHUDPlacement {
        didSet { save(recognitionHUDPlacement.rawValue, "rush.rec.hudPlacement") }
    }

    // MARK: Player, Mini Player, Sidebar, Lock Screen & Subsonic
    var showExplicitBadges: Bool {
        didSet { save(showExplicitBadges, "rush.ui.showExplicitBadges") }
    }
    var showQuickActionsInSidebar: Bool {
        didSet { save(showQuickActionsInSidebar, "rush.ui.showQuickActionsInSidebar") }
    }
    var skipStepSeconds: Double {
        didSet {
            let clamped = min(max(skipStepSeconds, 5), 60)
            if clamped != skipStepSeconds { skipStepSeconds = clamped; return }
            save(skipStepSeconds, "rush.playback.skipStepSeconds")
        }
    }
    var miniPlayerAlwaysOnTop: Bool {
        didSet { save(miniPlayerAlwaysOnTop, "rush.mini.alwaysOnTop") }
    }
    var miniPlayerCompactDefault: Bool {
        didSet { save(miniPlayerCompactDefault, "rush.mini.compactDefault") }
    }
    var miniPlayerSwipeToSkip: Bool {
        didSet { save(miniPlayerSwipeToSkip, "rush.mini.swipeToSkip") }
    }
    var miniPlayerScrollVolume: Bool {
        didSet { save(miniPlayerScrollVolume, "rush.mini.scrollVolume") }
    }
    var petShowsSongBubble: Bool {
        didSet { save(petShowsSongBubble, "rush.pet.showsSongBubble") }
    }
    var lockScreenDimStrength: Double {
        didSet {
            let clamped = min(max(lockScreenDimStrength, 0), 0.7)
            if clamped != lockScreenDimStrength { lockScreenDimStrength = clamped; return }
            save(lockScreenDimStrength, "rush.lockScreen.dimStrength")
        }
    }
    var lockScreenShowsLyrics: Bool {
        didSet { save(lockScreenShowsLyrics, "rush.lockScreen.showsLyrics") }
    }
    var subsonicMaxBitrate: Int {
        didSet { save(subsonicMaxBitrate, "rush.subsonic.maxBitrate") }
    }
    var subsonicRecentAlbumsCount: Int {
        didSet { save(subsonicRecentAlbumsCount, "rush.subsonic.recentAlbumsCount") }
    }
    var globalShortcutsEnabled: Bool {
        didSet {
            save(globalShortcutsEnabled, "rush.shortcuts.enabled")
            if !isApplying { onShortcutsToggle?(globalShortcutsEnabled) }
        }
    }

    // MARK: Home, Player, Lyrics & Playback Customization
    var hideRecents: Bool {
        didSet { save(hideRecents, "rush.home.hideRecents") }
    }
    var hideTopPicks: Bool {
        didSet { save(hideTopPicks, "rush.home.hideTopPicks") }
    }
    var hideFindYourMood: Bool {
        didSet { save(hideFindYourMood, "rush.home.hideFindYourMood") }
    }
    var hideCategoryChips: Bool {
        didSet { save(hideCategoryChips, "rush.home.hideCategoryChips") }
    }
    var hideVideosFromHome: Bool {
        didSet { save(hideVideosFromHome, "rush.home.hideVideosFromHome") }
    }
    var playerLayout: PlayerLayout {
        didSet { save(playerLayout.rawValue, "rush.player.layout") }
    }
    var showBestPart: Bool {
        didSet { save(showBestPart, "rush.player.showBestPart") }
    }
    var artTransition: Bool {
        didSet { save(artTransition, "rush.player.artTransition") }
    }
    var hideVolumeBar: Bool {
        didSet { save(hideVolumeBar, "rush.player.hideVolumeBar") }
    }
    var hideLyricsPreview: Bool {
        didSet { save(hideLyricsPreview, "rush.player.hideLyricsPreview") }
    }
    var blurUnfocusedLyrics: Bool {
        didSet { save(blurUnfocusedLyrics, "rush.lyrics.blurUnfocused") }
    }
    var mixAlbumTracks: Bool {
        didSet { save(mixAlbumTracks, "rush.playback.mixAlbumTracks") }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        // Initialize defaults before calling reload() so every persisted field has one load path.
        notchDisplayMode = .auto
        notchWidthMode = .autoFitPerSong
        notchCustomWidth = 380
        notchRestingStyle = .lyricsAndArtwork
        notchSurfaceStyle = .pureBlack
        notchCornerRadius = 16
        notchShowsTranslation = false
        notchExpandOnHover = true
        notchShowProgressOnHover = true
        notchShowLikeOnHover = true
        notchSwipeToSkip = true
        notchScrollForVolume = true
        notchRevealAtTopEdge = true
        notchExpandedWidth = 364
        notchExpandedHeight = 124
        notchArtworkSize = 48
        notchSpringResponse = 0.36
        notchSpringDamping = 0.78
        notchAccentColorMode = .albumAdaptive
        notchGlowIntensity = 0.30

        quickSearchPlacement = .topSpotlight
        quickSearchMaxResults = 12
        quickSearchIncludeYouTube = true
        quickSearchIncludeLocal = true
        quickSearchIncludeSubsonic = true
        quickSearchShowArtwork = true
        quickSearchShowDuration = true
        quickSearchShowSourceTags = true
        quickSearchDefaultAction = .playNow
        quickSearchAutoClose = true
        quickSearchDebounceMs = 180

        recognitionTimeoutSeconds = 12
        recognitionPauseMusic = true
        recognitionResumeOnNoMatch = true
        recognitionOnMatch = .showCard
        recognitionAutoCopy = false
        recognitionHUDPlacement = .topCenter

        showExplicitBadges = true
        showQuickActionsInSidebar = true
        skipStepSeconds = 10
        miniPlayerAlwaysOnTop = true
        miniPlayerCompactDefault = false
        miniPlayerSwipeToSkip = true
        miniPlayerScrollVolume = true
        petShowsSongBubble = true
        lockScreenDimStrength = 0.25
        lockScreenShowsLyrics = false
        subsonicMaxBitrate = 0
        subsonicRecentAlbumsCount = 24
        globalShortcutsEnabled = false

        hideRecents = false
        hideTopPicks = false
        hideFindYourMood = false
        hideCategoryChips = false
        hideVideosFromHome = false
        playerLayout = .classic
        showBestPart = true
        artTransition = true
        hideVolumeBar = false
        hideLyricsPreview = false
        blurUnfocusedLyrics = true
        mixAlbumTracks = false

        reload()
    }

    func reload() {
        func str<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            defaults.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
        }
        func bool(_ key: String, default fallback: Bool) -> Bool {
            defaults.object(forKey: key) as? Bool ?? fallback
        }
        func dbl(_ key: String, default fallback: Double) -> Double {
            defaults.object(forKey: key) as? Double ?? fallback
        }
        func int(_ key: String, default fallback: Int) -> Int {
            defaults.object(forKey: key) as? Int ?? fallback
        }

        isApplying = true
        defer { isApplying = false }

        // Notch
        notchDisplayMode = str("rush.notch.displayMode", .auto)
        notchWidthMode = str("rush.notch.widthMode", .autoFitPerSong)
        notchCustomWidth = dbl("rush.notch.customWidth", default: 380)
        notchRestingStyle = str("rush.notch.restingStyle", .lyricsAndArtwork)
        notchSurfaceStyle = str("rush.notch.surfaceStyle", .pureBlack)
        notchCornerRadius = dbl("rush.notch.cornerRadius", default: 16)
        notchShowsTranslation = bool("rush.notch.showsTranslation", default: false)
        notchExpandOnHover = bool("rush.notch.expandOnHover", default: true)
        notchShowProgressOnHover = bool("rush.notch.showProgressOnHover", default: true)
        notchShowLikeOnHover = bool("rush.notch.showLikeOnHover", default: true)
        notchSwipeToSkip = bool("rush.notch.swipeToSkip", default: true)
        notchScrollForVolume = bool("rush.notch.scrollForVolume", default: true)
        notchRevealAtTopEdge = bool("rush.notch.revealAtTopEdge", default: true)
        notchExpandedWidth = dbl("rush.notch.expandedWidth", default: 364)
        notchExpandedHeight = dbl("rush.notch.expandedHeight", default: 124)
        notchArtworkSize = dbl("rush.notch.artworkSize", default: 48)
        notchSpringResponse = dbl("rush.notch.springResponse", default: 0.36)
        notchSpringDamping = dbl("rush.notch.springDamping", default: 0.78)
        notchAccentColorMode = str("rush.notch.accentColorMode", .albumAdaptive)
        notchGlowIntensity = dbl("rush.notch.glowIntensity", default: 0.30)

        // Quick Search
        quickSearchPlacement = str("rush.qs.placement", .topSpotlight)
        quickSearchMaxResults = int("rush.qs.maxResults", default: 12)
        quickSearchIncludeYouTube = bool("rush.qs.includeYouTube", default: true)
        quickSearchIncludeLocal = bool("rush.qs.includeLocal", default: true)
        quickSearchIncludeSubsonic = bool("rush.qs.includeSubsonic", default: true)
        quickSearchShowArtwork = bool("rush.qs.showArtwork", default: true)
        quickSearchShowDuration = bool("rush.qs.showDuration", default: true)
        quickSearchShowSourceTags = bool("rush.qs.showSourceTags", default: true)
        quickSearchDefaultAction = str("rush.qs.defaultAction", .playNow)
        quickSearchAutoClose = bool("rush.qs.autoClose", default: true)
        quickSearchDebounceMs = int("rush.qs.debounceMs", default: 180)

        // Song Recognition
        recognitionTimeoutSeconds = dbl("rush.rec.timeout", default: 12)
        recognitionPauseMusic = bool("rush.rec.pauseMusic", default: true)
        recognitionResumeOnNoMatch = bool("rush.rec.resumeOnNoMatch", default: true)
        recognitionOnMatch = str("rush.rec.onMatch", .showCard)
        recognitionAutoCopy = bool("rush.rec.autoCopy", default: false)
        recognitionHUDPlacement = str("rush.rec.hudPlacement", .topCenter)

        // Player, UI & Servers
        showExplicitBadges = bool("rush.ui.showExplicitBadges", default: true)
        showQuickActionsInSidebar = bool("rush.ui.showQuickActionsInSidebar", default: true)
        skipStepSeconds = dbl("rush.playback.skipStepSeconds", default: 10)
        miniPlayerAlwaysOnTop = bool("rush.mini.alwaysOnTop", default: true)
        miniPlayerCompactDefault = bool("rush.mini.compactDefault", default: false)
        miniPlayerSwipeToSkip = bool("rush.mini.swipeToSkip", default: true)
        miniPlayerScrollVolume = bool("rush.mini.scrollVolume", default: true)
        petShowsSongBubble = bool("rush.pet.showsSongBubble", default: true)
        lockScreenDimStrength = dbl("rush.lockScreen.dimStrength", default: 0.25)
        lockScreenShowsLyrics = bool("rush.lockScreen.showsLyrics", default: false)
        subsonicMaxBitrate = int("rush.subsonic.maxBitrate", default: 0)
        subsonicRecentAlbumsCount = int("rush.subsonic.recentAlbumsCount", default: 24)
        globalShortcutsEnabled = bool("rush.shortcuts.enabled", default: false)

        // Home, Player, Lyrics & Playback
        hideRecents = bool("rush.home.hideRecents", default: false)
        hideTopPicks = bool("rush.home.hideTopPicks", default: false)
        hideFindYourMood = bool("rush.home.hideFindYourMood", default: false)
        hideCategoryChips = bool("rush.home.hideCategoryChips", default: false)
        hideVideosFromHome = bool("rush.home.hideVideosFromHome", default: false)
        playerLayout = str("rush.player.layout", .classic)
        showBestPart = bool("rush.player.showBestPart", default: true)
        artTransition = bool("rush.player.artTransition", default: true)
        hideVolumeBar = bool("rush.player.hideVolumeBar", default: false)
        hideLyricsPreview = bool("rush.player.hideLyricsPreview", default: false)
        blurUnfocusedLyrics = bool("rush.lyrics.blurUnfocused", default: true)
        mixAlbumTracks = bool("rush.playback.mixAlbumTracks", default: false)
    }

    func resetNotchDefaults() {
        notchDisplayMode = .auto
        notchWidthMode = .autoFitPerSong
        notchCustomWidth = 380
        notchRestingStyle = .lyricsAndArtwork
        notchSurfaceStyle = .pureBlack
        notchCornerRadius = 16
        notchShowsTranslation = false
        notchExpandOnHover = true
        notchShowProgressOnHover = true
        notchShowLikeOnHover = true
        notchSwipeToSkip = true
        notchScrollForVolume = true
        notchRevealAtTopEdge = true
        notchExpandedWidth = 364
        notchExpandedHeight = 124
        notchArtworkSize = 48
        notchSpringResponse = 0.36
        notchSpringDamping = 0.78
        notchAccentColorMode = .albumAdaptive
        notchGlowIntensity = 0.30
    }

    func resetAll() {
        resetNotchDefaults()

        quickSearchPlacement = .topSpotlight
        quickSearchMaxResults = 12
        quickSearchIncludeYouTube = true
        quickSearchIncludeLocal = true
        quickSearchIncludeSubsonic = true
        quickSearchShowArtwork = true
        quickSearchShowDuration = true
        quickSearchShowSourceTags = true
        quickSearchDefaultAction = .playNow
        quickSearchAutoClose = true
        quickSearchDebounceMs = 180

        recognitionTimeoutSeconds = 12
        recognitionPauseMusic = true
        recognitionResumeOnNoMatch = true
        recognitionOnMatch = .showCard
        recognitionAutoCopy = false
        recognitionHUDPlacement = .topCenter

        showExplicitBadges = true
        showQuickActionsInSidebar = true
        skipStepSeconds = 10
        miniPlayerAlwaysOnTop = true
        miniPlayerCompactDefault = false
        miniPlayerSwipeToSkip = true
        miniPlayerScrollVolume = true
        petShowsSongBubble = true
        lockScreenDimStrength = 0.25
        lockScreenShowsLyrics = false
        subsonicMaxBitrate = 0
        subsonicRecentAlbumsCount = 24
        globalShortcutsEnabled = false

        hideRecents = false
        hideTopPicks = false
        hideFindYourMood = false
        hideCategoryChips = false
        hideVideosFromHome = false
        playerLayout = .classic
        showBestPart = true
        artTransition = true
        hideVolumeBar = false
        hideLyricsPreview = false
        blurUnfocusedLyrics = true
        mixAlbumTracks = false
    }

    private func save(_ value: Any, _ key: String) {
        guard !isApplying else { return }
        defaults.set(value, forKey: key)
    }
}
