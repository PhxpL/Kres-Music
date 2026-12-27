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

enum DesktopLyricsColorMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case white
    case songColor
    case warmGold
    case iceBlue

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .white: return "White"
        case .songColor: return "Song Color"
        case .warmGold: return "Warm Gold"
        case .iceBlue: return "Ice Blue"
        }
    }
}

enum DesktopLyricsAnimation: String, CaseIterable, Codable, Identifiable, Sendable {
    case fade
    case slideUp
    case scale

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .fade: return "Fade"
        case .slideUp: return "Slide Up"
        case .scale: return "Scale"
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

    var fontSize: Double {
        didSet {
            let clamped = min(max(fontSize, 20), 56)
            if clamped != fontSize { fontSize = clamped; return }
            defaults.set(fontSize, forKey: "rush.desktopLyrics.fontSize")
            onChange?()
        }
    }

    var colorMode: DesktopLyricsColorMode {
        didSet {
            defaults.set(colorMode.rawValue, forKey: "rush.desktopLyrics.colorMode")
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

    /// Temporarily raises wallpaper lyrics so the user can drag them into place.
    var isRepositioningWallpaper: Bool = false {
        didSet { onChange?() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.placement = DesktopLyricsPlacement(rawValue: defaults.string(forKey: "rush.desktopLyrics.placement") ?? "") ?? .floatingGlass
        self.fontDesign = DesktopLyricsFontDesign(rawValue: defaults.string(forKey: "rush.desktopLyrics.fontDesign") ?? "") ?? .rounded
        let savedSize = defaults.double(forKey: "rush.desktopLyrics.fontSize")
        self.fontSize = savedSize >= 20 ? min(savedSize, 56) : 34
        self.colorMode = DesktopLyricsColorMode(rawValue: defaults.string(forKey: "rush.desktopLyrics.colorMode") ?? "") ?? .white
        self.animationStyle = DesktopLyricsAnimation(rawValue: defaults.string(forKey: "rush.desktopLyrics.animation") ?? "") ?? .slideUp
        self.positionPreset = DesktopLyricsPositionPreset(rawValue: defaults.string(forKey: "rush.desktopLyrics.positionPreset") ?? "") ?? .bottom
    }
}
