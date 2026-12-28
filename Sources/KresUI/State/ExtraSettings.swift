import Foundation
import Observation
import RushCore
import SwiftUI

/// Visual, haptic, desktop pet, and karaoke customization settings.
/// Every option is free and unconditionally available to all users.
@MainActor
@Observable
final class ExtraSettings {
    // Full-screen player visuals
    var visualizer: VisualizerStyle { didSet { save(visualizer.rawValue, "rush.visualizer") } }
    var coverStyle: CoverStyle { didSet { save(coverStyle.rawValue, "rush.coverStyle") } }
    var record: RecordStyle { didSet { save(record.rawValue, "rush.record") } }

    // Lock screen
    var lockScreenClock: ClockStyle { didSet { save(lockScreenClock.rawValue, "rush.lockScreenClock") } }
    var lockScreenVisualizer: VisualizerStyle { didSet { save(lockScreenVisualizer.rawValue, "rush.lockScreenVisualizer") } }

    // Trackpad haptics
    var trackpadBass: Bool { didSet { save(trackpadBass, "rush.trackpadBass") } }
    var trackpadBassStrength: Double { didSet { save(trackpadBassStrength, "rush.trackpadBassStrength") } }

    // Desktop pet
    var isPetVisible: Bool { didSet { save(isPetVisible, "rush.pet") } }
    var petSkin: PetSkin { didSet { save(petSkin.rawValue, "rush.petSkin") } }
    var petSize: Double { didSet { save(petSize, "rush.petSize") } }
    var petName: String { didSet { save(petName, "rush.petName") } }

    // Karaoke
    var karaokeScoring: Bool { didSet { save(karaokeScoring, "rush.karaokeScoring") } }
    var karaokeDuet: Bool { didSet { save(karaokeDuet, "rush.karaokeDuet") } }

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private var isApplying = false

    init(store: UserDefaults = .standard) {
        self.store = store
        visualizer = .off
        coverStyle = .cover
        record = .black
        lockScreenClock = .standard
        lockScreenVisualizer = .off
        trackpadBass = false
        trackpadBassStrength = 0.6
        isPetVisible = false
        petSkin = .cream
        petSize = 1
        petName = ""
        karaokeScoring = false
        karaokeDuet = false
        reload()
    }

    func reload() {
        func choice<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            store.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
        }
        isApplying = true
        defer { isApplying = false }
        visualizer = choice("rush.visualizer", .off)
        coverStyle = choice("rush.coverStyle", .cover)
        record = choice("rush.record", .black)
        lockScreenClock = choice("rush.lockScreenClock", .standard)
        lockScreenVisualizer = choice("rush.lockScreenVisualizer", .off)
        trackpadBass = store.bool(forKey: "rush.trackpadBass")
        trackpadBassStrength = store.object(forKey: "rush.trackpadBassStrength") as? Double ?? 0.6
        isPetVisible = store.bool(forKey: "rush.pet")
        petSkin = choice("rush.petSkin", .cream)
        petSize = store.object(forKey: "rush.petSize") as? Double ?? 1
        petName = store.string(forKey: "rush.petName") ?? ""
        karaokeScoring = store.bool(forKey: "rush.karaokeScoring")
        karaokeDuet = store.bool(forKey: "rush.karaokeDuet")
    }

    /// Whether any active visual or haptic feature needs live audio analysis.
    var movesWithSound: Bool {
        visualizer != .off || coverStyle == .turntable || lockScreenVisualizer != .off || trackpadBass || isPetVisible
    }

    private func save(_ value: Any, _ key: String) {
        guard !isApplying else { return }
        store.set(value, forKey: key)
    }
}

enum VisualizerStyle: String, CaseIterable, Identifiable {
    case off, bars, waves, glow

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .off: "Off"
        case .bars: "Bars"
        case .waves: "Waves"
        case .glow: "Glow"
        }
    }
}

enum CoverStyle: String, CaseIterable, Identifiable {
    case cover, turntable

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .cover: "Album Cover"
        case .turntable: "Turntable"
        }
    }
}

enum RecordStyle: String, CaseIterable, Identifiable {
    case black, song, clear

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .black: "Black"
        case .song: "Song's Color"
        case .clear: "Transparent"
        }
    }
}

enum ClockStyle: String, CaseIterable, Identifiable {
    case standard, thin, rounded, serif, digital

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .standard: "Standard"
        case .thin: "Thin"
        case .rounded: "Rounded"
        case .serif: "Serif"
        case .digital: "Digital"
        }
    }

    func font(size: CGFloat) -> Font {
        switch self {
        case .standard: .system(size: size, weight: .bold)
        case .thin: .system(size: size, weight: .thin)
        case .rounded: .system(size: size, weight: .heavy, design: .rounded)
        case .serif: .system(size: size, weight: .medium, design: .serif)
        case .digital: .system(size: size * 0.92, weight: .semibold, design: .monospaced)
        }
    }
}
