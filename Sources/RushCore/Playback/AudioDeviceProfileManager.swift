import Foundation
import Observation
import os

private let deviceProfileLog = Logger(subsystem: "com.kresmusic.player", category: "AudioDeviceProfile")

public enum AudioOutputTransport: String, Codable, Sendable, Equatable {
    case builtIn
    case bluetooth
    case usb
    case airPlay
    case hdmiOrDisplay
    case other

    public var symbolName: String {
        switch self {
        case .builtIn: return "laptopcomputer"
        case .bluetooth: return "headphones"
        case .usb: return "cable.connector"
        case .airPlay: return "airplayaudio"
        case .hdmiOrDisplay: return "tv"
        case .other: return "hifispeaker"
        }
    }

    public var label: String {
        switch self {
        case .builtIn: return "Built-In"
        case .bluetooth: return "Bluetooth"
        case .usb: return "USB"
        case .airPlay: return "AirPlay"
        case .hdmiOrDisplay: return "Display"
        case .other: return "Output"
        }
    }
}

public struct AudioOutputDevice: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let transport: AudioOutputTransport
    public let isWiredHeadphones: Bool

    public init(
        id: String,
        name: String,
        transport: AudioOutputTransport,
        isWiredHeadphones: Bool = false
    ) {
        self.id = id
        self.name = name
        self.transport = transport
        self.isWiredHeadphones = isWiredHeadphones
    }

    /// True when the active output behaves like speakers/TV rather than personal headphones,
    /// so we never carry a headphone AutoEq curve over onto laptop/monitor speakers.
    public var isSpeakerLike: Bool {
        if isWiredHeadphones { return false }
        if HeadphoneCorrection.match(deviceName: name) != nil { return false }
        switch transport {
        case .hdmiOrDisplay:
            return true
        case .builtIn:
            return !name.localizedCaseInsensitiveContains("headphone")
        case .bluetooth, .usb, .airPlay, .other:
            return false
        }
    }

    public var displaySymbolName: String {
        if isWiredHeadphones || HeadphoneCorrection.match(deviceName: name) != nil || name.localizedCaseInsensitiveContains("headphone") {
            return "headphones"
        }
        return transport.symbolName
    }
}

public struct SavedAudioDeviceProfile: Codable, Equatable, Sendable {
    public let deviceId: String
    public var deviceName: String
    public var transport: AudioOutputTransport
    public var settings: AudioDSPSettings
    public var autoMatchedHeadphones: String?
    public var maxVolume: Double?
    public var preampDb: Double?
    public var updatedAt: Date

    public init(
        deviceId: String,
        deviceName: String,
        transport: AudioOutputTransport,
        settings: AudioDSPSettings,
        autoMatchedHeadphones: String?,
        maxVolume: Double? = nil,
        preampDb: Double? = nil,
        updatedAt: Date = Date()
    ) {
        self.deviceId = deviceId
        self.deviceName = deviceName
        self.transport = transport
        self.settings = settings
        self.autoMatchedHeadphones = autoMatchedHeadphones
        self.maxVolume = Self.clampedMaxVolume(maxVolume)
        self.preampDb = Self.clampedPreampDb(preampDb)
        self.updatedAt = updatedAt
    }

    public static func clampedMaxVolume(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return min(max(value, 0.05), 1.0)
    }

    public static func clampedPreampDb(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return min(max(value, -12.0), 0.0)
    }
}

/// Manages per-output-device `AudioDSPSettings` profiles and automatic CoreAudio AutoEq matching.
@MainActor
@Observable
public final class AudioDeviceProfileManager {
    public static let shared = AudioDeviceProfileManager()

    static let enabledDefaultsKey = "rush.audio.perDeviceProfilesEnabled"
    static let profilesDefaultsKey = "rush.audio.deviceProfiles"
    static let maxStoredProfiles = 64

    public var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            store.set(isEnabled, forKey: Self.enabledDefaultsKey)
            if isEnabled, let activeDevice {
                if let resolved = applyDeviceChange(activeDevice, currentSettings: currentDSPSettingsProvider()),
                   let apply = onApplyProfile {
                    applyViaCallback(resolved, applySettings: apply)
                }
            } else if !isEnabled {
                activeProfileNote = nil
            }
        }
    }

    public private(set) var activeDevice: AudioOutputDevice?
    public private(set) var activeProfileNote: String?
    public private(set) var profiles: [String: SavedAudioDeviceProfile] = [:]

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private var isApplyingProfile = false
    @ObservationIgnored private var currentDSPSettingsProvider: @MainActor () -> AudioDSPSettings = {
        DualDeckAudioEngine.shared.dspSettings
    }
    @ObservationIgnored private var onApplyProfile: (@MainActor (AudioDSPSettings) -> Void)?
    #if os(macOS)
    @ObservationIgnored private var monitor: CoreAudioOutputMonitor?
    #endif

    public init(
        store: UserDefaults = .standard,
        startMonitoring: Bool = true
    ) {
        self.store = store
        if store.object(forKey: Self.enabledDefaultsKey) != nil {
            self.isEnabled = store.bool(forKey: Self.enabledDefaultsKey)
        } else {
            self.isEnabled = true
        }
        if let data = store.data(forKey: Self.profilesDefaultsKey),
           let decoded = try? JSONDecoder().decode([String: SavedAudioDeviceProfile].self, from: data) {
            self.profiles = decoded
        }

        if startMonitoring {
            #if os(macOS)
            let monitor = CoreAudioOutputMonitor { [weak self] device in
                Task { @MainActor [weak self] in
                    self?.handleSystemOutputChanged(device)
                }
            }
            self.monitor = monitor
            if let initial = monitor.currentDevice() {
                self.activeDevice = initial
            }
            monitor.start()
            #endif
        }
    }

    /// Connects `DualDeckAudioEngine` once it has initialized.
    public func attachEngine(
        currentSettings: @escaping @MainActor () -> AudioDSPSettings,
        applySettings: @escaping @MainActor (AudioDSPSettings) -> Void
    ) {
        currentDSPSettingsProvider = currentSettings
        onApplyProfile = applySettings
        if isEnabled, let activeDevice,
           let next = applyDeviceChange(activeDevice, currentSettings: currentSettings()) {
            applyViaCallback(next, applySettings: applySettings)
        }
    }

    /// Called by `DualDeckAudioEngine` whenever `dspSettings` changes so user tweaks persist to the active device.
    public func recordSettingsChange(_ settings: AudioDSPSettings) {
        guard isEnabled, !isApplyingProfile, let device = activeDevice else { return }
        let sanitized = Self.strippingTransientFlags(settings)
        let existing = profiles[device.id]
        if let existing, existing.settings == sanitized {
            return
        }
        let profile = SavedAudioDeviceProfile(
            deviceId: device.id,
            deviceName: device.name,
            transport: device.transport,
            settings: sanitized,
            autoMatchedHeadphones: existing?.autoMatchedHeadphones,
            maxVolume: existing?.maxVolume,
            preampDb: existing?.preampDb,
            updatedAt: Date()
        )
        profiles[device.id] = profile
        pruneAndPersistProfiles()
        activeProfileNote = Self.statusNote(for: profile, guardTriggered: false)
    }

    /// Resets the current output device's saved DSP profile back to defaults (retaining any AutoEq headphone match).
    public func resetActiveDeviceProfile(currentSettings: AudioDSPSettings) -> AudioDSPSettings? {
        guard let device = activeDevice else { return nil }
        var base = AudioDSPSettings()
        let matched = HeadphoneCorrection.match(deviceName: device.name)
        base.headphones = matched?.name
        let merged = Self.mergingTransientFlags(base, from: currentSettings)

        if isEnabled {
            let existing = profiles[device.id]
            let profile = SavedAudioDeviceProfile(
                deviceId: device.id,
                deviceName: device.name,
                transport: device.transport,
                settings: Self.strippingTransientFlags(merged),
                autoMatchedHeadphones: matched?.name,
                maxVolume: existing?.maxVolume,
                preampDb: existing?.preampDb,
                updatedAt: Date()
            )
            profiles[device.id] = profile
            pruneAndPersistProfiles()
            activeProfileNote = Self.statusNote(for: profile, guardTriggered: false)
        }
        if let apply = onApplyProfile {
            applyViaCallback(merged, applySettings: apply)
        }
        return merged
    }

    /// Evaluates a device switch purely and returns the `AudioDSPSettings` to apply (or `nil` if disabled).
    @discardableResult
    public func applyDeviceChange(
        _ device: AudioOutputDevice,
        currentSettings: AudioDSPSettings
    ) -> AudioDSPSettings? {
        activeDevice = device
        guard isEnabled else {
            activeProfileNote = nil
            return nil
        }

        if var saved = profiles[device.id] {
            saved.deviceName = device.name
            saved.transport = device.transport
            saved.updatedAt = Date()
            profiles[device.id] = saved
            pruneAndPersistProfiles()
            activeProfileNote = Self.statusNote(for: saved, guardTriggered: false)
            return Self.mergingTransientFlags(saved.settings, from: currentSettings)
        }

        var next = Self.strippingTransientFlags(currentSettings)
        var autoMatchedName: String?
        var guardTriggered = false

        if let matched = HeadphoneCorrection.match(deviceName: device.name) {
            next.headphones = matched.name
            autoMatchedName = matched.name
        } else if device.isSpeakerLike {
            if next.headphones != nil || next.crossfeed != .off {
                guardTriggered = true
            }
            next.headphones = nil
            next.crossfeed = .off
        }

        let profile = SavedAudioDeviceProfile(
            deviceId: device.id,
            deviceName: device.name,
            transport: device.transport,
            settings: next,
            autoMatchedHeadphones: autoMatchedName,
            updatedAt: Date()
        )
        profiles[device.id] = profile
        pruneAndPersistProfiles()
        activeProfileNote = Self.statusNote(for: profile, guardTriggered: guardTriggered)
        return Self.mergingTransientFlags(next, from: currentSettings)
    }

    private func handleSystemOutputChanged(_ device: AudioOutputDevice) {
        guard device != activeDevice || profiles[device.id] == nil else { return }
        deviceProfileLog.debug("Output device changed: \(device.name, privacy: .public) [\(device.transport.rawValue, privacy: .public)]")
        guard let next = applyDeviceChange(device, currentSettings: currentDSPSettingsProvider()),
              let apply = onApplyProfile else {
            return
        }
        applyViaCallback(next, applySettings: apply)
    }

    private func applyViaCallback(
        _ settings: AudioDSPSettings,
        applySettings: @MainActor (AudioDSPSettings) -> Void
    ) {
        isApplyingProfile = true
        defer { isApplyingProfile = false }
        applySettings(settings)
    }

    /// Applies per-device `maxVolume` ceiling and `preampDb` trim to KresMusic's own gain (never mutates system volume).
    public func clampedVolume(_ requested: Float, for deviceId: String?) -> Float {
        guard requested.isFinite else { return 0 }
        let safeRequested = min(max(requested, 0), 1)
        guard isEnabled, let deviceId, let profile = profiles[deviceId] else {
            return safeRequested
        }
        var gain = Double(safeRequested)
        if let maxVol = SavedAudioDeviceProfile.clampedMaxVolume(profile.maxVolume) {
            gain = min(gain, maxVol)
        }
        if let preamp = SavedAudioDeviceProfile.clampedPreampDb(profile.preampDb), preamp < 0 {
            gain *= pow(10.0, preamp / 20.0)
        }
        return Float(min(max(gain, 0), 1))
    }

    public func setSafetyLimits(maxVolume: Double?, preampDb: Double?, for deviceId: String) {
        guard var saved = profiles[deviceId] else { return }
        let nextMax = SavedAudioDeviceProfile.clampedMaxVolume(maxVolume)
        let nextPreamp = SavedAudioDeviceProfile.clampedPreampDb(preampDb)
        guard saved.maxVolume != nextMax || saved.preampDb != nextPreamp else { return }
        saved.maxVolume = nextMax
        saved.preampDb = nextPreamp
        saved.updatedAt = Date()
        profiles[deviceId] = saved
        pruneAndPersistProfiles()
    }

    private func pruneAndPersistProfiles() {
        if profiles.count > Self.maxStoredProfiles {
            let sorted = profiles.values.sorted { $0.updatedAt > $1.updatedAt }.prefix(Self.maxStoredProfiles)
            profiles = Dictionary(uniqueKeysWithValues: sorted.map { ($0.deviceId, $0) })
        }
        if let data = try? JSONEncoder().encode(profiles) {
            store.set(data, forKey: Self.profilesDefaultsKey)
        }
    }

    private static func strippingTransientFlags(_ settings: AudioDSPSettings) -> AudioDSPSettings {
        var copy = settings
        copy.reducesVocals = false
        copy.keyShift = 0
        copy.keepsSound = false
        return copy
    }

    private static func mergingTransientFlags(
        _ saved: AudioDSPSettings,
        from current: AudioDSPSettings
    ) -> AudioDSPSettings {
        var merged = saved
        merged.reducesVocals = current.reducesVocals
        merged.keyShift = current.keyShift
        merged.keepsSound = current.keepsSound
        return merged
    }

    private static func statusNote(for profile: SavedAudioDeviceProfile, guardTriggered: Bool) -> String {
        if let auto = profile.autoMatchedHeadphones, profile.settings.headphones == auto {
            return "Auto-matched \(auto)"
        }
        if guardTriggered {
            return "Speaker Safe Guard (AutoEq off)"
        }
        return "Saved for this device"
    }
}
