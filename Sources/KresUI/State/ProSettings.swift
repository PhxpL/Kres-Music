import Foundation
import Observation
import RushCore
import SwiftUI

/// Settings of the features that belong to KresMusic Pro. Each is off, or as the app looks without it,
/// until someone turns it on.
@MainActor
@Observable
final class ProSettings {
    // The full-screen player
    var visualizer: VisualizerStyle { didSet { save(visualizer.rawValue, "rush.visualizer") } }
    var coverStyle: CoverStyle { didSet { save(coverStyle.rawValue, "rush.coverStyle") } }
    var record: RecordStyle { didSet { save(record.rawValue, "rush.record") } }

    // The lock screen
    var lockScreenClock: ClockStyle { didSet { save(lockScreenClock.rawValue, "rush.lockScreenClock") } }
    var lockScreenVisualizer: VisualizerStyle { didSet { save(lockScreenVisualizer.rawValue, "rush.lockScreenVisualizer") } }

    // The trackpad
    var trackpadBass: Bool { didSet { save(trackpadBass, "rush.trackpadBass") } }
    var trackpadBassStrength: Double { didSet { save(trackpadBassStrength, "rush.trackpadBassStrength") } }

    // The desktop pet
    var isPetVisible: Bool { didSet { save(isPetVisible, "rush.pet") } }
    var petSkin: PetSkin { didSet { save(petSkin.rawValue, "rush.petSkin") } }
    var petSize: Double { didSet { save(petSize, "rush.petSize") } }
    var petName: String { didSet { save(petName, "rush.petName") } }

    // Karaoke
    var karaokeScoring: Bool { didSet { save(karaokeScoring, "rush.karaokeScoring") } }
    var karaokeDuet: Bool { didSet { save(karaokeDuet, "rush.karaokeDuet") } }

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private var isApplying = false

    /// While Pro is not open nothing is read, so the app looks as it does without it, and the choices
    /// someone made are still there once it is.
    init(store: UserDefaults = .standard, isOpen: Bool = true) {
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
        reload(isOpen: isOpen)
    }

    func reload(isOpen: Bool) {
        let source = isOpen ? store : UserDefaults(suiteName: "rush.closed") ?? store
        func choice<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            source.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
        }
        isApplying = true
        defer { isApplying = false }
        visualizer = choice("rush.visualizer", .off)
        coverStyle = choice("rush.coverStyle", .cover)
        record = choice("rush.record", .black)
        lockScreenClock = choice("rush.lockScreenClock", .standard)
        lockScreenVisualizer = choice("rush.lockScreenVisualizer", .off)
        trackpadBass = source.bool(forKey: "rush.trackpadBass")
        trackpadBassStrength = source.object(forKey: "rush.trackpadBassStrength") as? Double ?? 0.6
        isPetVisible = source.bool(forKey: "rush.pet")
        petSkin = choice("rush.petSkin", .cream)
        petSize = source.object(forKey: "rush.petSize") as? Double ?? 1
        petName = source.string(forKey: "rush.petName") ?? ""
        karaokeScoring = source.bool(forKey: "rush.karaokeScoring")
        karaokeDuet = source.bool(forKey: "rush.karaokeDuet")
    }

    /// Whether anything that is turned on needs to hear the song.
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
