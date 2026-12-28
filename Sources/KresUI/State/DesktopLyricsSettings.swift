import Foundation
import Observation
import SwiftUI

enum DesktopLyricsPlacement: String, CaseIterable, Codable, Identifiable, Sendable {
    case floatingGlass
    case wallpaper

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .floatingGlass: return "Floating Over Windows"
        case .wallpaper: return "Wallpaper (Behind Icons)"
        }
    }
}

enum DesktopLyricsFontDesign: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case rounded
    case serif
    case monospaced

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .system: return "Sans"
        case .rounded: return "Rounded"
        case .serif: return "Serif"
        case .monospaced: return "Mono"
        }
    }

    var swiftUIDesign: Font.Design {
        switch self {
        case .system: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .monospaced: return .monospaced
        }
    }
}

enum DesktopLyricsFontWeight: String, CaseIterable, Codable, Identifiable, Sendable {
    case medium
    case semibold
    case bold
    case heavy

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .medium: return "Medium"
        case .semibold: return "Semibold"
        case .bold: return "Bold"
        case .heavy: return "Heavy"
        }
    }

    var swiftUIWeight: Font.Weight {
        switch self {
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        }
    }
}

enum DesktopLyricsTextAlignment: String, CaseIterable, Codable, Identifiable, Sendable {
    case leading
    case center
    case trailing

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .leading: return "Left"
        case .center: return "Center"
        case .trailing: return "Right"
        }
    }

    var swiftUITextAlignment: TextAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    var horizontalAlignment: HorizontalAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
}

enum DesktopLyricsColorMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case white
    case songColor
    case warmGold
    case iceBlue
    case softMint
    case rose

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .white: return "White"
        case .songColor: return "Song Color"
        case .warmGold: return "Warm Gold"
        case .iceBlue: return "Ice Blue"
        case .softMint: return "Soft Mint"
        case .rose: return "Rose"
        }
    }
}

enum DesktopLyricsShadowStrength: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case subtle
    case strong

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .none: return "None"
        case .subtle: return "Subtle"
        case .strong: return "Strong"
        }
    }

    var radius: CGFloat {
        switch self {
        case .none: return 0
        case .subtle: return 6
        case .strong: return 14
        }
    }

    var opacity: Double {
        switch self {
        case .none: return 0
        case .subtle: return 0.48
        case .strong: return 0.78
        }
    }
}

enum DesktopLyricsSecondLine: String, CaseIterable, Codable, Identifiable, Sendable {
    case nextLine
    case translation
    case reading
    case none

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .nextLine: return "Next Line"
        case .translation: return "Translation"
        case .reading: return "Pronunciation"
        case .none: return "Off"
        }
    }
}

enum DesktopLyricsAnimation: String, CaseIterable, Codable, Identifiable, Sendable {
    case fade
    case slideUp
    case scale
    case instant

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .fade: return "Fade"
        case .slideUp: return "Slide Up"
        case .scale: return "Scale"
        case .instant: return "Instant"
        }
    }
}

enum DesktopLyricsPositionPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case bottom
    case center
    case top

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .bottom: return "Bottom"
        case .center: return "Center"
        case .top: return "Top"
        }
    }
}

@MainActor
@Observable
final class DesktopLyricsSettings {
    private let defaults: UserDefaults
    var onChange: (() -> Void)?

    var placement: DesktopLyricsPlacement {
        didSet {
            defaults.set(placement.rawValue, forKey: "rush.desktopLyrics.placement")
            if placement == .floatingGlass { isRepositioningWallpaper = false }
            onChange?()
        }
    }

    var fontDesign: DesktopLyricsFontDesign {
        didSet {
            defaults.set(fontDesign.rawValue, forKey: "rush.desktopLyrics.fontDesign")
            onChange?()
        }
    }

    var fontWeight: DesktopLyricsFontWeight {
        didSet {
            defaults.set(fontWeight.rawValue, forKey: "rush.desktopLyrics.fontWeight")
            onChange?()
        }
    }

    var fontSize: Double {
        didSet {
            let clamped = min(max(fontSize, 18), 64)
            if clamped != fontSize { fontSize = clamped; return }
            defaults.set(fontSize, forKey: "rush.desktopLyrics.fontSize")
            onChange?()
        }
    }

    var textAlignment: DesktopLyricsTextAlignment {
        didSet {
            defaults.set(textAlignment.rawValue, forKey: "rush.desktopLyrics.textAlignment")
            onChange?()
        }
    }

    var colorMode: DesktopLyricsColorMode {
        didSet {
            defaults.set(colorMode.rawValue, forKey: "rush.desktopLyrics.colorMode")
            onChange?()
        }
    }

    var textOpacity: Double {
        didSet {
            let clamped = min(max(textOpacity, 0.5), 1.0)
            if clamped != textOpacity { textOpacity = clamped; return }
            defaults.set(textOpacity, forKey: "rush.desktopLyrics.textOpacity")
            onChange?()
        }
    }

    var shadowStrength: DesktopLyricsShadowStrength {
        didSet {
            defaults.set(shadowStrength.rawValue, forKey: "rush.desktopLyrics.shadowStrength")
            onChange?()
        }
    }

    var secondLineMode: DesktopLyricsSecondLine {
        didSet {
            defaults.set(secondLineMode.rawValue, forKey: "rush.desktopLyrics.secondLineMode")
            onChange?()
        }
    }

    var wordByWordHighlight: Bool {
        didSet {
            defaults.set(wordByWordHighlight, forKey: "rush.desktopLyrics.wordByWord")
            onChange?()
        }
    }

    var hideWhenPaused: Bool {
        didSet {
            defaults.set(hideWhenPaused, forKey: "rush.desktopLyrics.hideWhenPaused")
            onChange?()
        }
    }

    var animationStyle: DesktopLyricsAnimation {
        didSet {
            defaults.set(animationStyle.rawValue, forKey: "rush.desktopLyrics.animation")
            onChange?()
        }
    }

    var positionPreset: DesktopLyricsPositionPreset {
        didSet {
            defaults.set(positionPreset.rawValue, forKey: "rush.desktopLyrics.positionPreset")
            onChange?()
        }
    }

    var verticalOffset: Double {
        didSet {
            let clamped = min(max(verticalOffset, 16), 160)
            if clamped != verticalOffset { verticalOffset = clamped; return }
            defaults.set(verticalOffset, forKey: "rush.desktopLyrics.verticalOffset")
            onChange?()
        }
    }

    var maxWidth: Double {
        didSet {
            let clamped = min(max(maxWidth, 520), 1200)
            if clamped != maxWidth { maxWidth = clamped; return }
            defaults.set(maxWidth, forKey: "rush.desktopLyrics.maxWidth")
            onChange?()
        }
    }

    /// Temporarily raises wallpaper lyrics so the user can drag them into place.
    var isRepositioningWallpaper: Bool = false {
        didSet { onChange?() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.placement = DesktopLyricsPlacement(rawValue: defaults.string(forKey: "rush.desktopLyrics.placement") ?? "") ?? .floatingGlass
        self.fontDesign = DesktopLyricsFontDesign(rawValue: defaults.string(forKey: "rush.desktopLyrics.fontDesign") ?? "") ?? .rounded
        self.fontWeight = DesktopLyricsFontWeight(rawValue: defaults.string(forKey: "rush.desktopLyrics.fontWeight") ?? "") ?? .bold
        let savedSize = defaults.double(forKey: "rush.desktopLyrics.fontSize")
        self.fontSize = savedSize >= 18 ? min(savedSize, 64) : 34
        self.textAlignment = DesktopLyricsTextAlignment(rawValue: defaults.string(forKey: "rush.desktopLyrics.textAlignment") ?? "") ?? .center
        self.colorMode = DesktopLyricsColorMode(rawValue: defaults.string(forKey: "rush.desktopLyrics.colorMode") ?? "") ?? .white
        self.textOpacity = defaults.object(forKey: "rush.desktopLyrics.textOpacity") as? Double ?? 1.0
        self.shadowStrength = DesktopLyricsShadowStrength(rawValue: defaults.string(forKey: "rush.desktopLyrics.shadowStrength") ?? "") ?? .strong
        self.secondLineMode = DesktopLyricsSecondLine(rawValue: defaults.string(forKey: "rush.desktopLyrics.secondLineMode") ?? "") ?? .nextLine
        self.wordByWordHighlight = defaults.object(forKey: "rush.desktopLyrics.wordByWord") as? Bool ?? true
        self.hideWhenPaused = defaults.bool(forKey: "rush.desktopLyrics.hideWhenPaused")
        self.animationStyle = DesktopLyricsAnimation(rawValue: defaults.string(forKey: "rush.desktopLyrics.animation") ?? "") ?? .slideUp
        self.positionPreset = DesktopLyricsPositionPreset(rawValue: defaults.string(forKey: "rush.desktopLyrics.positionPreset") ?? "") ?? .bottom
        self.verticalOffset = defaults.object(forKey: "rush.desktopLyrics.verticalOffset") as? Double ?? 48
        self.maxWidth = defaults.object(forKey: "rush.desktopLyrics.maxWidth") as? Double ?? 920
    }

    func resetDefaults() {
        fontDesign = .rounded
        fontWeight = .bold
        fontSize = 34
        textAlignment = .center
        colorMode = .white
        textOpacity = 1.0
        shadowStrength = .strong
        secondLineMode = .nextLine
        wordByWordHighlight = true
        hideWhenPaused = false
        animationStyle = .slideUp
        positionPreset = .bottom
        verticalOffset = 48
        maxWidth = 920
    }
}
