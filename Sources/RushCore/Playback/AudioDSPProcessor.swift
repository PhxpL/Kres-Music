import Accelerate
import AVFoundation
import CoreMedia
import Foundation
import os

public enum EQPreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case flat = "Flat"
    case bassBoost = "Bass Boost"
    case vocal = "Vocal"
    case electronic = "Electronic"
    case acoustic = "Acoustic"
    case lateNight = "Late Night"
    case custom = "Custom"

    public var id: String { rawValue }

    /// 10-band ISO gains in dB: [32, 64, 125, 250, 500, 1k, 2k, 4k, 8k, 16k]
    public var defaultGains: [Double] {
        switch self {
        case .flat:       return [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        case .bassBoost:  return [6.0, 5.2, 3.8, 1.5, 0.0, -0.5, 0.0, 1.0, 1.5, 1.0]
        case .vocal:      return [-2.0, -1.5, -0.5, 1.2, 2.8, 3.5, 3.0, 1.5, 0.5, -0.5]
        case .electronic: return [4.8, 4.0, 1.5, -1.0, -1.5, 0.5, 2.0, 3.5, 4.2, 3.8]
        case .acoustic:   return [2.0, 1.8, 1.0, 0.5, 1.2, 1.5, 2.2, 2.5, 2.0, 1.2]
        case .lateNight:  return [3.0, 2.2, 1.0, 0.0, -1.0, -0.5, 0.5, 1.5, 2.0, 1.5]
        case .custom:     return [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        }
    }
}

public enum SpatialPreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case off = "Off"
    case studio = "Studio"
    case wideStage = "Wide Stage"
    case concertHall = "Concert Hall"
    case customIR = "Custom IR (.wav)"

    public var id: String { rawValue }

    public var gainCompensationFactor: Double {
        switch self {
        case .off: return 1.0
        case .studio: return 1.08
        case .wideStage: return 1.18
        case .concertHall: return 1.24
        case .customIR: return 1.15
        }
    }
}

public enum NightModePreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case off = "Off"
    case gentle = "Gentle"
    case lateNight = "Late Night"

    public var id: String { rawValue }

    public var thresholdDb: Float {
        switch self {
        case .off: return 0
        case .gentle: return -18
        case .lateNight: return -24
        }
    }

    public var ratio: Float {
        switch self {
        case .off: return 1
        case .gentle: return 2.5
        case .lateNight: return 4.0
        }
    }

    public var makeupDb: Float {
        switch self {
        case .off: return 0
        case .gentle: return 3.0
        case .lateNight: return 5.5
        }
    }

    public var attackMs: Float {
        switch self {
        case .off: return 10
        case .gentle: return 10
        case .lateNight: return 8
        }
    }

    public var releaseMs: Float {
        switch self {
        case .off: return 180
        case .gentle: return 220
        case .lateNight: return 180
        }
    }
}

/// Real-time-safe (zero-allocation) soft-knee dynamic range compressor + `-0.5 dBFS` peak limiter.
public struct NightModeDynamics: Sendable {
    public static let ceilingLinear: Float = 0.94406087 // -0.5 dBFS
    private static let kneeWidthDb: Float = 6.0

    public private(set) var drcEnvelope: Float = 0
    public private(set) var limiterEnvelope: Float = 0

    public init() {}

    public mutating func reset() {
        drcEnvelope = 0
        limiterEnvelope = 0
    }

    public mutating func process(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>?,
        frames: Int,
        preset: NightModePreset,
        sampleRate: Double
    ) {
        guard frames > 0, preset != .off else { return }
        let safeRate = Float(sampleRate > 0 ? sampleRate : 48_000)
        let attackCoeff = expf(-1.0 / max(1.0, safeRate * (preset.attackMs / 1000.0)))
        let releaseCoeff = expf(-1.0 / max(1.0, safeRate * (preset.releaseMs / 1000.0)))
        let limAttackCoeff = expf(-1.0 / max(1.0, safeRate * 0.0005)) // 0.5 ms
        let limReleaseCoeff = expf(-1.0 / max(1.0, safeRate * 0.060)) // 60 ms

        let thresholdDb = preset.thresholdDb
        let slope = 1.0 - (1.0 / max(1.0, preset.ratio))
        let makeupLinear = powf(10.0, preset.makeupDb / 20.0)
        let halfKnee = Self.kneeWidthDb * 0.5
        let ceiling = Self.ceilingLinear

        for i in 0..<frames {
            let l = left[i]
            let r = right?[i] ?? l
            let peak = max(abs(l), abs(r))

            if peak > drcEnvelope {
                drcEnvelope = attackCoeff * drcEnvelope + (1.0 - attackCoeff) * peak
            } else {
                drcEnvelope = releaseCoeff * drcEnvelope + (1.0 - releaseCoeff) * peak
            }

            let envDb = 20.0 * log10f(max(drcEnvelope, 1e-6))
            let over = envDb - thresholdDb
            let reductionDb: Float
            if over <= -halfKnee {
                reductionDb = 0
            } else if over < halfKnee {
                let x = over + halfKnee
                reductionDb = -slope * (x * x) / (2.0 * Self.kneeWidthDb)
            } else {
                reductionDb = -slope * over
            }

            let drcGain = powf(10.0, reductionDb / 20.0) * makeupLinear
            let compL = l * drcGain
            let compR = r * drcGain
            let postPeak = max(abs(compL), abs(compR))

            if postPeak > limiterEnvelope {
                limiterEnvelope = limAttackCoeff * limiterEnvelope + (1.0 - limAttackCoeff) * postPeak
            } else {
                limiterEnvelope = limReleaseCoeff * limiterEnvelope + (1.0 - limReleaseCoeff) * postPeak
            }

            let limGain: Float = limiterEnvelope > ceiling ? (ceiling / limiterEnvelope) : 1.0
            left[i] = min(max(compL * limGain, -ceiling), ceiling)
            if let right {
                right[i] = min(max(compR * limGain, -ceiling), ceiling)
            }
        }
    }
}

public struct AudioDSPSettings: Codable, Equatable, Sendable {
    public static let bandFrequencies: [Double] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    public static let bandLabels: [String] = ["32", "64", "125", "250", "500", "1K", "2K", "4K", "8K", "16K"]

    public var isEQEnabled: Bool = false
    public var preset: EQPreset = .flat
    public var bandGains: [Double] = Array(repeating: 0.0, count: 10)
    public var vibrantBass: Double = 0.0 // 0...10
    public var autoHeadroomComp: Bool = true
    public var isSpatialEnabled: Bool = false
    public var spatialPreset: SpatialPreset = .studio
    public var nightMode: NightModePreset = .off
    public var customIRPath: String?
    /// Karaoke. Left out of `CodingKeys` on purpose, so no song ever starts without its singer.
    public var reducesVocals: Bool = false
    /// Karaoke: how many semitones the song is moved. Not saved either.
    public var keyShift: Int = 0
    /// Keeps the last seconds of sound for the visualizer, the turntable and the like. Not saved: what
    /// needs it asks for it.
    public var keepsSound: Bool = false
    public static let maxKeyShift = PitchShifter.maxSemitones
    /// The name of a `HeadphoneCorrection`.
    public var headphones: String?

    private enum CodingKeys: String, CodingKey {
        case isEQEnabled, preset, bandGains, vibrantBass, autoHeadroomComp
        case isSpatialEnabled, spatialPreset, nightMode, customIRPath, headphones
    }

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEQEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEQEnabled) ?? false
        preset = try container.decodeIfPresent(EQPreset.self, forKey: .preset) ?? .flat
        bandGains = try container.decodeIfPresent([Double].self, forKey: .bandGains) ?? Array(repeating: 0.0, count: 10)
        vibrantBass = try container.decodeIfPresent(Double.self, forKey: .vibrantBass) ?? 0.0
        autoHeadroomComp = try container.decodeIfPresent(Bool.self, forKey: .autoHeadroomComp) ?? true
        isSpatialEnabled = try container.decodeIfPresent(Bool.self, forKey: .isSpatialEnabled) ?? false
        spatialPreset = try container.decodeIfPresent(SpatialPreset.self, forKey: .spatialPreset) ?? .studio
        nightMode = try container.decodeIfPresent(NightModePreset.self, forKey: .nightMode) ?? .off
        customIRPath = try container.decodeIfPresent(String.self, forKey: .customIRPath)
        headphones = try container.decodeIfPresent(String.self, forKey: .headphones)
    }

    public var isAnyProcessingActive: Bool {
        let eqActive = isEQEnabled && (bandGains.contains { abs($0) > 0.05 } || vibrantBass > 0.05)
        let spatialActive = isSpatialEnabled && spatialPreset != .off
        return eqActive || spatialActive || nightMode != .off || reducesVocals || keyShift != 0 || headphones != nil
    }

    /// Whether the sound has to pass through the processor at all, which streams in pieces cannot do.
    public var needsTap: Bool { isAnyProcessingActive || keepsSound }

    /// A correction for headphones always makes room for itself, since its boosts are not chosen by ear.
    private var makesHeadroom: Bool { autoHeadroomComp || headphones != nil }

    /// Computes Cider-inspired `intelliGainComp` pre-gain attenuation in dB (<= 0 dB)
    /// by sweeping the combined biquad magnitude response across 20 Hz..20 kHz.
    public func computedHeadroomAttenuationDb(sampleRate: Double = 48_000) -> Double {
        guard makesHeadroom, isAnyProcessingActive else { return 0.0 }
        let safeRate = sampleRate > 0 ? sampleRate : 48_000
        let coeffs = AudioDSPProcessor.buildBiquadCoefficients(settings: self, sampleRate: safeRate)
        return Self.headroomAttenuationDb(settings: self, coeffs: coeffs, sampleRate: safeRate)
    }

    static func headroomAttenuationDb(
        settings: AudioDSPSettings,
        coeffs: [BiquadSection],
        sampleRate: Double
    ) -> Double {
        guard settings.makesHeadroom, settings.isAnyProcessingActive else { return 0.0 }
        let safeRate = sampleRate > 0 ? sampleRate : 48_000
        var peakLinear: Double = 1.0

        if !coeffs.isEmpty {
            let steps = 256
            let minFreq = 20.0
            let maxFreq = max(minFreq, min(20_000.0, safeRate * 0.48))
            let freqRatio = pow(maxFreq / minFreq, 1.0 / Double(steps - 1))
            let omegaFactor = 2.0 * Double.pi / safeRate
            var freq = minFreq
            var peakMag2 = 1.0

            for _ in 0..<steps {
                let omega = freq * omegaFactor
                let cosW = cos(omega)
                let sinW = sin(omega)
                let cos2W = 2.0 * cosW * cosW - 1.0
                let sin2W = 2.0 * sinW * cosW

                var mag2 = 1.0
                for c in coeffs {
                    // H(e^jw) = (b0 + b1 e^-jw + b2 e^-j2w) / (1 + a1 e^-jw + a2 e^-j2w)
                    let numRe = c.b0 + c.b1 * cosW + c.b2 * cos2W
                    let numIm = -c.b1 * sinW - c.b2 * sin2W
                    let denRe = 1.0 + c.a1 * cosW + c.a2 * cos2W
                    let denIm = -c.a1 * sinW - c.a2 * sin2W
                    let numMag2 = numRe * numRe + numIm * numIm
                    let denMag2 = max(1e-12, denRe * denRe + denIm * denIm)
                    mag2 *= numMag2 / denMag2
                }
                if mag2 > peakMag2 {
                    peakMag2 = mag2
                }
                freq *= freqRatio
            }
            peakLinear = sqrt(peakMag2)
        }

        if settings.isSpatialEnabled && settings.spatialPreset != .off {
            peakLinear *= settings.spatialPreset.gainCompensationFactor
        }

        guard peakLinear > 1.0 else { return 0.0 }
        let db = -20.0 * log10(peakLinear)
        return max(-18.0, min(0.0, db))
    }

    public static func load() -> AudioDSPSettings {
        guard let data = UserDefaults.standard.data(forKey: "rush.audioDSPSettings"),
              var decoded = try? JSONDecoder().decode(AudioDSPSettings.self, from: data) else {
            return AudioDSPSettings()
        }
        if decoded.bandGains.count != 10 {
            decoded.bandGains = Array(repeating: 0.0, count: 10)
        }
        return decoded
    }

    public func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "rush.audioDSPSettings")
        }
    }
}

public struct BiquadSection: Sendable {
    public let b0: Double
    public let b1: Double
    public let b2: Double
    public let a1: Double
    public let a2: Double
}

/// Real-time audio DSP processor using `MTAudioProcessingTap` + `Accelerate` (`vDSP`)
/// biquad EQ cascade, `intelliGainComp` pre-gain attenuation, algorithmic soundstage,
/// and optional user-loaded `.wav` impulse response convolution.
public final class AudioDSPProcessor: @unchecked Sendable {
    public static let shared = AudioDSPProcessor()

    private static let maxBiquadSections = 22 // 10 ISO bands + 2 Vibrant Bass filters + 10 for headphones
    private static let maxIRTaps = 1024

    private final class WeakTap: @unchecked Sendable {
        weak var tap: TapContext?
        init(_ tap: TapContext) { self.tap = tap }
    }

    private struct SharedState: Sendable {
        var settings: AudioDSPSettings = AudioDSPSettings.load()
        var customIRLeft: [Float] = []
        var customIRRight: [Float] = []
        var version: UInt64 = 1
        var irVersion: UInt64 = 0
        var activeTaps: [WeakTap] = []
    }

    private struct ConfigSnapshot: Sendable {
        let settings: AudioDSPSettings
        let customIRLeft: [Float]
        let customIRRight: [Float]
        let version: UInt64
        let irVersion: UInt64
    }

    private let stateLock = OSAllocatedUnfairLock(initialState: SharedState())
    private let configQueue = DispatchQueue(label: "com.rush.audiodsp.config", qos: .userInitiated)

    private init() {
        let initialPath = stateLock.withLock { $0.settings.customIRPath }
        if let path = initialPath {
            configQueue.async { [weak self] in
                self?.loadCustomIRInternal(fromPath: path, expectedPath: path)
            }
        }
    }

    public func updateSettings(_ newSettings: AudioDSPSettings) {
        let transition = stateLock.withLock { state -> (changed: Bool, version: UInt64, previousPath: String?) in
            guard state.settings != newSettings else {
                return (false, state.version, state.settings.customIRPath)
            }
            let oldPath = state.settings.customIRPath
            state.settings = newSettings
            state.version &+= 1
            if newSettings.customIRPath == nil && oldPath != nil {
                state.customIRLeft = []
                state.customIRRight = []
                state.irVersion &+= 1
            }
            return (true, state.version, oldPath)
        }
        guard transition.changed else { return }

        let targetVersion = transition.version
        let pathChanged = newSettings.customIRPath != transition.previousPath
        let newPath = newSettings.customIRPath

        configQueue.async { [weak self] in
            guard let self else { return }
            // Coalesce disk persistence: only write if no newer settings arrived while queued.
            let latestVersion = self.stateLock.withLock { $0.version }
            if latestVersion == targetVersion {
                newSettings.save()
            }
            if pathChanged, let path = newPath {
                self.loadCustomIRInternal(fromPath: path, expectedPath: path)
            } else {
                self.compileAndPublishToActiveTaps()
            }
        }
    }

    /// The kept sound of every deck. Two of them play during a crossfade.
    public func soundRings() -> [SoundRing] {
        stateLock.withLock { $0.activeTaps.compactMap(\.tap) }.compactMap(\.ring)
    }

    public func currentSettings() -> AudioDSPSettings {
        stateLock.withLock { $0.settings }
    }

    private func loadCustomIRInternal(fromPath path: String, expectedPath: String?) {
        let url = URL(fileURLWithPath: path)
        guard let file = try? AVAudioFile(forReading: url), file.length > 0 else { return }
        let maxFrames = AVAudioFrameCount(min(file.length, 16_384)) // cap ~340ms at 48kHz for real-time safety
        let channelCount = max(1, min(file.fileFormat.channelCount, 2))
        guard maxFrames > 0,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: file.fileFormat.sampleRate, channels: channelCount, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: maxFrames) else { return }

        do {
            try file.read(into: buffer, frameCount: maxFrames)
        } catch {
            return
        }

        let count = Int(buffer.frameLength)
        guard count > 0, let channelData = buffer.floatChannelData else { return }
        var left = Array(UnsafeBufferPointer(start: channelData[0], count: count))
        var right = format.channelCount > 1
            ? Array(UnsafeBufferPointer(start: channelData[1], count: count))
            : left

        // Normalize IR energy across both channels so arbitrary .wav files preserve stereo balance without clipping
        var sumSqL: Float = 0
        var sumSqR: Float = 0
        vDSP_svesq(left, 1, &sumSqL, vDSP_Length(count))
        vDSP_svesq(right, 1, &sumSqR, vDSP_Length(count))
        let rms = sqrt(max(max(sumSqL, sumSqR), 1e-6))
        var scale = min(1.0, 0.85 / rms)
        vDSP_vsmul(left, 1, &scale, &left, 1, vDSP_Length(count))
        vDSP_vsmul(right, 1, &scale, &right, 1, vDSP_Length(count))

        let finalLeft = left
        let finalRight = right
        let applied = stateLock.withLock { state -> Bool in
            if let expectedPath, state.settings.customIRPath != expectedPath {
                return false
            }
            state.customIRLeft = finalLeft
            state.customIRRight = finalRight
            state.irVersion &+= 1
            state.version &+= 1
            return true
        }
        if applied {
            compileAndPublishToActiveTaps()
        }
    }

    private func registerTapAndSnapshot(_ tap: TapContext) -> ConfigSnapshot {
        stateLock.withLock { state in
            state.activeTaps.removeAll { $0.tap == nil || $0.tap === tap }
            state.activeTaps.append(WeakTap(tap))
            return ConfigSnapshot(
                settings: state.settings,
                customIRLeft: state.customIRLeft,
                customIRRight: state.customIRRight,
                version: state.version,
                irVersion: state.irVersion
            )
        }
    }

    private func unregisterTap(_ tap: TapContext) {
        stateLock.withLock { state in
            state.activeTaps.removeAll { $0.tap == nil || $0.tap === tap }
        }
    }

    private func compileAndPublishToActiveTaps() {
        let (snapshot, taps) = stateLock.withLock { state -> (ConfigSnapshot, [TapContext]) in
            state.activeTaps.removeAll { $0.tap == nil }
            let live = state.activeTaps.compactMap(\.tap)
            let snap = ConfigSnapshot(
                settings: state.settings,
                customIRLeft: state.customIRLeft,
                customIRRight: state.customIRRight,
                version: state.version,
                irVersion: state.irVersion
            )
            return (snap, live)
        }
        guard !taps.isEmpty else { return }
        for tap in taps {
            let sr = tap.configuredSampleRate
            let compiled = Self.compileConfig(snapshot: snapshot, sampleRate: sr, tap: tap)
            tap.publishConfig(compiled)
        }
    }

    private static func compileConfig(snapshot: ConfigSnapshot, sampleRate: Double, tap: TapContext) -> CompiledTapConfig {
        let settings = snapshot.settings
        let safeRate = sampleRate > 0 ? sampleRate : 48_000
        let (sections, sectionMask) = buildBiquadCoefficientsWithMask(
            settings: settings,
            sampleRate: safeRate
        )

        var setup: vDSP_biquad_Setup?
        if !sections.isEmpty {
            var packed: [Double] = []
            packed.reserveCapacity(sections.count * 5)
            for s in sections {
                packed.append(s.b0)
                packed.append(s.b1)
                packed.append(s.b2)
                packed.append(s.a1)
                packed.append(s.a2)
            }
            setup = vDSP_biquad_CreateSetup(packed, vDSP_Length(sections.count))
        }

        let headroomDb = AudioDSPSettings.headroomAttenuationDb(
            settings: settings,
            coeffs: sections,
            sampleRate: safeRate
        )
        let targetGainLinear = Float(pow(10.0, headroomDb / 20.0))

        let irCount = min(snapshot.customIRLeft.count, min(snapshot.customIRRight.count, maxIRTaps))
        let irLBuf: UnsafeMutableBufferPointer<Float>
        let irRBuf: UnsafeMutableBufferPointer<Float>
        if irCount > 0 {
            irLBuf = UnsafeMutableBufferPointer<Float>.allocate(capacity: irCount)
            irRBuf = UnsafeMutableBufferPointer<Float>.allocate(capacity: irCount)
            snapshot.customIRLeft.withUnsafeBufferPointer { src in
                if let srcBase = src.baseAddress, let dstBase = irLBuf.baseAddress {
                    dstBase.initialize(from: srcBase, count: irCount)
                }
            }
            snapshot.customIRRight.withUnsafeBufferPointer { src in
                if let srcBase = src.baseAddress, let dstBase = irRBuf.baseAddress {
                    dstBase.initialize(from: srcBase, count: irCount)
                }
            }
        } else {
            irLBuf = UnsafeMutableBufferPointer(start: nil, count: 0)
            irRBuf = UnsafeMutableBufferPointer(start: nil, count: 0)
        }

        let tools = tap.tools(for: settings, sampleRate: safeRate)
        return CompiledTapConfig(
            version: snapshot.version,
            irVersion: snapshot.irVersion,
            isAnyProcessingActive: settings.isAnyProcessingActive,
            isSpatialEnabled: settings.isSpatialEnabled,
            nightMode: settings.nightMode,
            reducesVocals: settings.reducesVocals,
            keyShift: settings.keyShift,
            shifter: tools.shifter,
            ring: tools.ring,
            spatialPreset: settings.spatialPreset,
            targetGainLinear: targetGainLinear,
            biquadSetup: setup,
            sectionMask: sectionMask,
            customIRL: irLBuf,
            customIRR: irRBuf
        )
    }

    // MARK: - Biquad Coefficient Design (Audio EQ Cookbook)

    public static func buildBiquadCoefficients(
        settings: AudioDSPSettings,
        sampleRate: Double
    ) -> [BiquadSection] {
        buildBiquadCoefficientsWithMask(settings: settings, sampleRate: sampleRate).sections
    }

    private static func buildBiquadCoefficientsWithMask(
        settings: AudioDSPSettings,
        sampleRate: Double
    ) -> (sections: [BiquadSection], mask: UInt32) {
        guard sampleRate > 0 else { return ([], 0) }
        var sections: [BiquadSection] = []
        sections.reserveCapacity(maxBiquadSections)
        var mask: UInt32 = 0

        // 10 ISO peaking bands
        if settings.isEQEnabled {
            for (idx, freq) in AudioDSPSettings.bandFrequencies.enumerated() {
                let gainDb = idx < settings.bandGains.count ? settings.bandGains[idx] : 0.0
                guard abs(gainDb) > 0.05, freq < sampleRate * 0.45 else { continue }
                sections.append(peakingEQ(frequency: freq, q: 1.414, gainDb: gainDb, sampleRate: sampleRate))
                mask |= (1 << idx)
            }

            // Cider-inspired Vibrant Bass (warm sub + punchy mid-bass shaping)
            if settings.vibrantBass > 0.05 {
                let factor = settings.vibrantBass / 10.0
                sections.append(lowShelfEQ(frequency: 58.0, q: 0.72, gainDb: 5.5 * factor, sampleRate: sampleRate))
                sections.append(peakingEQ(frequency: 112.0, q: 1.25, gainDb: 2.8 * factor, sampleRate: sampleRate))
                mask |= (1 << 10) | (1 << 11)
            }
        }

        if let correction = HeadphoneCorrection.named(settings.headphones) {
            for (idx, freq) in HeadphoneCorrection.frequencies.enumerated() where freq < sampleRate * 0.45 {
                sections.append(peakingEQ(frequency: freq, q: HeadphoneCorrection.q, gainDb: correction.gains[idx], sampleRate: sampleRate))
                mask |= 1 << (12 + idx)
            }
        }

        return (sections, mask)
    }

    private static func peakingEQ(frequency: Double, q: Double, gainDb: Double, sampleRate: Double) -> BiquadSection {
        let a = pow(10.0, gainDb / 40.0)
        let w0 = 2.0 * Double.pi * frequency / sampleRate
        let cosW0 = cos(w0)
        let alpha = sin(w0) / (2.0 * q)

        let b0 = 1.0 + alpha * a
        let b1 = -2.0 * cosW0
        let b2 = 1.0 - alpha * a
        let a0 = 1.0 + alpha / a
        let a1 = -2.0 * cosW0
        let a2 = 1.0 - alpha / a
        return BiquadSection(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }

    private static func lowShelfEQ(frequency: Double, q: Double, gainDb: Double, sampleRate: Double) -> BiquadSection {
        let a = pow(10.0, gainDb / 40.0)
        let w0 = 2.0 * Double.pi * frequency / sampleRate
        let cosW0 = cos(w0)
        let sinW0 = sin(w0)
        let alpha = sinW0 / (2.0 * q)
        let twoSqrtAAlpha = 2.0 * sqrt(a) * alpha

        let b0 = a * ((a + 1.0) - (a - 1.0) * cosW0 + twoSqrtAAlpha)
        let b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cosW0)
        let b2 = a * ((a + 1.0) - (a - 1.0) * cosW0 - twoSqrtAAlpha)
        let a0 = (a + 1.0) + (a - 1.0) * cosW0 + twoSqrtAAlpha
        let a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cosW0)
        let a2 = (a + 1.0) + (a - 1.0) * cosW0 - twoSqrtAAlpha
        return BiquadSection(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }

    // MARK: - MTAudioProcessingTap Construction

    public func makeAudioMix(for asset: AVAsset) async -> AVAudioMix? {
        guard let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first else {
            return nil
        }

        let context = TapContext(processor: self)
        let retainedContext = Unmanaged.passRetained(context).toOpaque()

        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: retainedContext,
            init: { _, clientInfo, tapStorageOut in
                tapStorageOut.pointee = clientInfo
            },
            finalize: { tap in
                let storage = MTAudioProcessingTapGetStorage(tap)
                Unmanaged<TapContext>.fromOpaque(storage).release()
            },
            prepare: { tap, maxFrames, processingFormat in
                let ctx = Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                ctx.prepare(format: processingFormat.pointee, maxFrames: Int(maxFrames))
            },
            unprepare: { tap in
                let ctx = Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                ctx.unprepare()
            },
            process: { tap, numberFrames, _, bufferListInOut, numberFramesOut, flagsOut in
                var time = CMTimeRange.invalid
                let status = MTAudioProcessingTapGetSourceAudio(tap, numberFrames, bufferListInOut, flagsOut, &time, numberFramesOut)
                guard status == noErr else { return }
                let ctx = Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                ctx.process(bufferList: bufferListInOut, frameCount: Int(numberFramesOut.pointee), time: time)
            }
        )

        var tap: MTAudioProcessingTap?
        let status = MTAudioProcessingTapCreate(
            kCFAllocatorDefault,
            &callbacks,
            kMTAudioProcessingTapCreationFlag_PostEffects,
            &tap
        )
        guard status == noErr, let createdTap = tap else {
            Unmanaged<TapContext>.fromOpaque(retainedContext).release()
            return nil
        }

        let params = AVMutableAudioMixInputParameters(track: audioTrack)
        params.audioTapProcessor = createdTap

        let mix = AVMutableAudioMix()
        mix.inputParameters = [params]
        return mix
    }

    // MARK: - Precompiled Immutable DSP Config (Built Off-RT, Destroyed Off-RT)

    private final class CompiledTapConfig: @unchecked Sendable {
        let version: UInt64
        let irVersion: UInt64
        let isAnyProcessingActive: Bool
        let isSpatialEnabled: Bool
        let nightMode: NightModePreset
        let reducesVocals: Bool
        let keyShift: Int
        /// Shared by every config of one tap, so that a change of setting does not interrupt them.
        let shifter: PitchShifter?
        let ring: SoundRing?
        let spatialPreset: SpatialPreset
        let targetGainLinear: Float
        let biquadSetup: vDSP_biquad_Setup?
        let sectionMask: UInt32
        let customIRL: UnsafeMutableBufferPointer<Float>
        let customIRR: UnsafeMutableBufferPointer<Float>

        init(
            version: UInt64,
            irVersion: UInt64,
            isAnyProcessingActive: Bool,
            isSpatialEnabled: Bool,
            nightMode: NightModePreset,
            reducesVocals: Bool,
            keyShift: Int,
            shifter: PitchShifter?,
            ring: SoundRing?,
            spatialPreset: SpatialPreset,
            targetGainLinear: Float,
            biquadSetup: vDSP_biquad_Setup?,
            sectionMask: UInt32,
            customIRL: UnsafeMutableBufferPointer<Float>,
            customIRR: UnsafeMutableBufferPointer<Float>
        ) {
            self.version = version
            self.irVersion = irVersion
            self.isAnyProcessingActive = isAnyProcessingActive
            self.isSpatialEnabled = isSpatialEnabled
            self.nightMode = nightMode
            self.reducesVocals = reducesVocals
            self.keyShift = keyShift
            self.shifter = shifter
            self.ring = ring
            self.spatialPreset = spatialPreset
            self.targetGainLinear = targetGainLinear
            self.biquadSetup = biquadSetup
            self.sectionMask = sectionMask
            self.customIRL = customIRL
            self.customIRR = customIRR
        }

        deinit {
            if let setup = biquadSetup {
                vDSP_biquad_DestroySetup(setup)
            }
            if customIRL.baseAddress != nil {
                customIRL.deinitialize()
                customIRL.deallocate()
            }
            if customIRR.baseAddress != nil {
                customIRR.deinitialize()
                customIRR.deallocate()
            }
        }
    }

    // MARK: - Per-Tap Real-Time DSP Context (Zero-Allocation, Non-Blocking RT Callback)

    private final class TapContext: @unchecked Sendable {
        private static let delayStride = 2 * AudioDSPProcessor.maxBiquadSections + 2

        private struct Mailbox: Sendable {
            var pending: CompiledTapConfig?
            var retired: CompiledTapConfig?
            var sampleRate: Double = 48_000
        }

        let processor: AudioDSPProcessor
        private let mailbox = OSAllocatedUnfairLock(initialState: Mailbox())

        // RT-thread-owned state (only touched in prepare/process/unprepare, serialized by MediaToolbox)
        private var sampleRate: Double = 48_000
        private var channels: Int = 2
        private var isSupportedFormat: Bool = true
        private var activeConfig: CompiledTapConfig?
        private var activeSectionMask: UInt32 = 0
        private var activeIRVersion: UInt64 = 0
        private var currentGainLinear: Float = 1.0
        private var vocalReducer = VocalReducer(sampleRate: 48_000)
        private var nightModeDynamics = NightModeDynamics()

        // Pre-allocated contiguous biquad delay memory (channels * delayStride)
        private var delayMem = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)

        // Pre-allocated circular delay lines for algorithmic Spatial early reflections
        private var reverbDelayL = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
        private var reverbDelayR = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
        private var reverbWriteIdx: Int = 0

        // Pre-allocated overlap-save scratch buffers for zero-allocation custom IR convolution
        private var scratchFrameCapacity: Int = 0
        private var firScratchL = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
        private var firScratchR = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
        private var firOutL = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
        private var firOutR = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)

        /// What takes memory, made only for a setting that needs it and never on the audio thread.
        private struct Tools: Sendable {
            var shifter: PitchShifter?
            var ring: SoundRing?
            var sampleRate = 0.0
        }

        private static let ringSeconds = 10.0
        private let toolbox = OSAllocatedUnfairLock(initialState: Tools())

        func tools(for settings: AudioDSPSettings, sampleRate: Double) -> (shifter: PitchShifter?, ring: SoundRing?) {
            toolbox.withLock { tools in
                if tools.sampleRate != sampleRate { tools = Tools(sampleRate: sampleRate) }
                if settings.keyShift != 0, tools.shifter == nil { tools.shifter = PitchShifter(sampleRate: sampleRate) }
                if settings.keepsSound {
                    if tools.ring == nil {
                        tools.ring = SoundRing(capacity: Int(sampleRate * Self.ringSeconds), sampleRate: sampleRate)
                    }
                } else {
                    tools.ring = nil
                }
                return (tools.shifter, tools.ring)
            }
        }

        var ring: SoundRing? { toolbox.withLock { $0.ring } }

        var configuredSampleRate: Double {
            mailbox.withLock { $0.sampleRate }
        }

        init(processor: AudioDSPProcessor) {
            self.processor = processor
        }

        deinit {
            unprepare()
        }

        /// Called from non-RT `configQueue` to deliver a precompiled config and dispose any retired config off-RT.
        func publishConfig(_ config: CompiledTapConfig) {
            let garbage = mailbox.withLock { box -> (CompiledTapConfig?, CompiledTapConfig?) in
                let oldPending = box.pending
                let oldRetired = box.retired
                box.pending = config
                box.retired = nil
                return (oldPending, oldRetired)
            }
            // Explicit release of old configs happens here on configQueue, never on the RT audio thread.
            _ = garbage
        }

        func prepare(format: AudioStreamBasicDescription, maxFrames: Int) {
            releaseBuffers()

            let resolvedRate = format.mSampleRate > 0 ? format.mSampleRate : 48_000
            let resolvedChannels = max(1, Int(format.mChannelsPerFrame))
            let isLinearPCM = format.mFormatID == kAudioFormatLinearPCM
            let isFloat32 = (format.mFormatFlags & kAudioFormatFlagIsFloat) != 0 && format.mBitsPerChannel == 32
            let isNonInterleaved = (format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0

            self.sampleRate = resolvedRate
            self.vocalReducer = VocalReducer(sampleRate: resolvedRate)
            self.nightModeDynamics.reset()
            self.channels = resolvedChannels
            self.isSupportedFormat = isLinearPCM && isFloat32 && (isNonInterleaved || resolvedChannels == 1)
            mailbox.withLock { $0.sampleRate = resolvedRate }

            // Allocate all RT buffers once on the non-RT prepare thread
            let delayCount = resolvedChannels * Self.delayStride
            delayMem = Self.allocateZeroed(count: delayCount)

            let reverbCap = max(1, Int(resolvedRate * 0.08)) // 80ms stereo early-reflection buffer
            reverbDelayL = Self.allocateZeroed(count: reverbCap)
            reverbDelayR = Self.allocateZeroed(count: reverbCap)
            reverbWriteIdx = 0

            let frameCap = max(maxFrames, 4096)
            scratchFrameCapacity = frameCap
            let firScratchCap = (AudioDSPProcessor.maxIRTaps - 1) + frameCap
            firScratchL = Self.allocateZeroed(count: firScratchCap)
            firScratchR = Self.allocateZeroed(count: firScratchCap)
            firOutL = Self.allocateZeroed(count: frameCap)
            firOutR = Self.allocateZeroed(count: frameCap)

            // Register with processor and synchronously compile initial config on this non-RT thread
            let snapshot = processor.registerTapAndSnapshot(self)
            let initialConfig = AudioDSPProcessor.compileConfig(snapshot: snapshot, sampleRate: resolvedRate, tap: self)

            let chosen = mailbox.withLock { box -> CompiledTapConfig in
                if let pending = box.pending, pending.version >= initialConfig.version {
                    box.pending = nil
                    return pending
                }
                box.pending = nil
                box.retired = nil
                return initialConfig
            }
            self.activeConfig = chosen
            self.activeSectionMask = chosen.sectionMask
            self.activeIRVersion = chosen.irVersion
            self.currentGainLinear = chosen.targetGainLinear
        }

        func unprepare() {
            processor.unregisterTap(self)
            activeConfig = nil
            let drained = mailbox.withLock { box -> (CompiledTapConfig?, CompiledTapConfig?) in
                let p = box.pending
                let r = box.retired
                box.pending = nil
                box.retired = nil
                return (p, r)
            }
            _ = drained
            releaseBuffers()
        }

        private func releaseBuffers() {
            Self.deallocate(&delayMem)
            Self.deallocate(&reverbDelayL)
            Self.deallocate(&reverbDelayR)
            Self.deallocate(&firScratchL)
            Self.deallocate(&firScratchR)
            Self.deallocate(&firOutL)
            Self.deallocate(&firOutR)
            scratchFrameCapacity = 0
        }

        private static func allocateZeroed(count: Int) -> UnsafeMutableBufferPointer<Float> {
            guard count > 0 else { return UnsafeMutableBufferPointer(start: nil, count: 0) }
            let buf = UnsafeMutableBufferPointer<Float>.allocate(capacity: count)
            buf.initialize(repeating: 0.0)
            return buf
        }

        private static func deallocate(_ buf: inout UnsafeMutableBufferPointer<Float>) {
            if buf.baseAddress != nil {
                buf.deinitialize()
                buf.deallocate()
            }
            buf = UnsafeMutableBufferPointer(start: nil, count: 0)
        }

        private func zeroBuffer(_ buf: UnsafeMutableBufferPointer<Float>) {
            guard let base = buf.baseAddress, buf.count > 0 else { return }
            _ = memset(base, 0, buf.count * MemoryLayout<Float>.stride)
        }

        private func pollPendingConfigNonBlocking() {
            let currentActive = self.activeConfig
            let swapped: CompiledTapConfig? = mailbox.withLockIfAvailable { box -> CompiledTapConfig? in
                guard let next = box.pending, box.retired == nil else { return nil }
                box.retired = currentActive
                box.pending = nil
                return next
            } ?? nil

            guard let next = swapped else { return }
            self.activeConfig = next

            // Preserve biquad delay lines when dragging active EQ bands (same sectionMask) for click-free sweeps;
            // reset only when the filter topology changes.
            if next.sectionMask != activeSectionMask {
                zeroBuffer(delayMem)
                activeSectionMask = next.sectionMask
            }

            // Reset custom IR overlap history only when the loaded IR itself changes.
            if next.irVersion != activeIRVersion {
                zeroBuffer(firScratchL)
                zeroBuffer(firScratchR)
                activeIRVersion = next.irVersion
            }
        }

        func process(bufferList: UnsafeMutablePointer<AudioBufferList>, frameCount: Int, time: CMTimeRange) {
            guard frameCount > 0, isSupportedFormat else { return }
            pollPendingConfigNonBlocking()
            guard let config = activeConfig else { return }
            if let ring = config.ring { keep(bufferList, frameCount: frameCount, time: time, in: ring) }

            let isActive = config.isAnyProcessingActive
            let targetGain: Float = isActive ? config.targetGainLinear : 1.0
            let needsGainRamp = abs(currentGainLinear - targetGain) > 0.0005
            let needsStaticGain = abs(currentGainLinear - 1.0) > 0.0005

            // Fast zero-CPU bypass once disabled and gain has smoothly ramped back to unity.
            guard isActive || needsGainRamp || needsStaticGain || vocalReducer.isFading else { return }

            let abl = UnsafeMutableAudioBufferListPointer(bufferList)
            guard !abl.isEmpty else { return }

            // Sample-rate-invariant ~35ms exponential ramp with sample-accurate vDSP_vrampmul
            let rampAlpha = Float(1.0 - exp(-Double(frameCount) / (sampleRate * 0.035)))
            var endGain = currentGainLinear + (targetGain - currentGainLinear) * rampAlpha
            if abs(endGain - targetGain) < 0.0005 {
                endGain = targetGain
            }
            let gainStep = (endGain - currentGainLinear) / Float(frameCount)
            let useRamp = abs(gainStep) > 1e-7

            let floatStride = MemoryLayout<Float>.stride
            let delayBase = delayMem.baseAddress
            let biquadSetup = isActive ? config.biquadSetup : nil

            if abl.count >= 2,
               let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
               let right = abl[1].mData?.assumingMemoryBound(to: Float.self) {
                let frames = min(frameCount, Int(min(abl[0].mDataByteSize, abl[1].mDataByteSize)) / floatStride)
                vocalReducer.process(left: left, right: right, frames: frames, isEnabled: config.reducesVocals)
                config.shifter?.process(left: left, right: right, frames: frames, semitones: config.keyShift)
            }

            // 1. Pre-gain (`intelliGainComp`) + Biquad EQ cascade per non-interleaved channel
            for ch in 0..<abl.count {
                guard let mData = abl[ch].mData else { continue }
                let safeFrames = min(frameCount, Int(abl[ch].mDataByteSize) / floatStride)
                guard safeFrames > 0 else { continue }
                let samples = mData.assumingMemoryBound(to: Float.self)

                if useRamp {
                    var startG = currentGainLinear
                    var stepG = gainStep
                    vDSP_vrampmul(samples, 1, &startG, &stepG, samples, 1, vDSP_Length(safeFrames))
                } else if abs(endGain - 1.0) > 0.0005 {
                    var g = endGain
                    vDSP_vsmul(samples, 1, &g, samples, 1, vDSP_Length(safeFrames))
                }

                if let setup = biquadSetup, let delayBase, ch < channels {
                    let chDelay = delayBase.advanced(by: ch * Self.delayStride)
                    vDSP_biquad(setup, chDelay, samples, 1, samples, 1, vDSP_Length(safeFrames))
                }
            }
            currentGainLinear = endGain

            // 2. Spatial Audio (Stereo Mid/Side width + Early Reflections or Custom IR)
            if isActive,
               config.isSpatialEnabled,
               config.spatialPreset != .off,
               abl.count >= 2,
               let lData = abl[0].mData,
               let rData = abl[1].mData {
                let stereoFrames = min(
                    frameCount,
                    min(Int(abl[0].mDataByteSize), Int(abl[1].mDataByteSize)) / floatStride
                )
                if stereoFrames > 0 {
                    let lPtr = lData.assumingMemoryBound(to: Float.self)
                    let rPtr = rData.assumingMemoryBound(to: Float.self)

                    switch config.spatialPreset {
                    case .off:
                        break
                    case .studio:
                        applyAlgorithmicSpatial(left: lPtr, right: rPtr, frames: stereoFrames, width: 1.15, wetMix: 0.12, tapMs1: 11, tapMs2: 23)
                    case .wideStage:
                        applyAlgorithmicSpatial(left: lPtr, right: rPtr, frames: stereoFrames, width: 1.38, wetMix: 0.18, tapMs1: 16, tapMs2: 34)
                    case .concertHall:
                        applyAlgorithmicSpatial(left: lPtr, right: rPtr, frames: stereoFrames, width: 1.28, wetMix: 0.28, tapMs1: 24, tapMs2: 53)
                    case .customIR:
                        if !config.customIRL.isEmpty && config.customIRL.count == config.customIRR.count {
                            applyCustomIR(left: lPtr, right: rPtr, frames: stereoFrames, irL: config.customIRL, irR: config.customIRR)
                        } else {
                            applyAlgorithmicSpatial(left: lPtr, right: rPtr, frames: stereoFrames, width: 1.2, wetMix: 0.15, tapMs1: 14, tapMs2: 29)
                        }
                    }
                }
            }

            // 3. Late-Night Mode (Soft-Knee DRC + -0.5 dBFS Brickwall Peak Limiter)
            if isActive, config.nightMode != .off, let lData = abl[0].mData {
                let lPtr = lData.assumingMemoryBound(to: Float.self)
                if abl.count >= 2, let rData = abl[1].mData {
                    let stereoFrames = min(
                        frameCount,
                        min(Int(abl[0].mDataByteSize), Int(abl[1].mDataByteSize)) / floatStride
                    )
                    if stereoFrames > 0 {
                        let rPtr = rData.assumingMemoryBound(to: Float.self)
                        nightModeDynamics.process(
                            left: lPtr,
                            right: rPtr,
                            frames: stereoFrames,
                            preset: config.nightMode,
                            sampleRate: sampleRate
                        )
                    }
                } else {
                    let monoFrames = min(frameCount, Int(abl[0].mDataByteSize) / floatStride)
                    if monoFrames > 0 {
                        nightModeDynamics.process(
                            left: lPtr,
                            right: nil,
                            frames: monoFrames,
                            preset: config.nightMode,
                            sampleRate: sampleRate
                        )
                    }
                }
            }
        }

        /// As it comes from the song, before any effect.
        private func keep(_ list: UnsafeMutablePointer<AudioBufferList>, frameCount: Int, time: CMTimeRange, in ring: SoundRing) {
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard time.isValid, let first = buffers.first,
                  let left = first.mData?.assumingMemoryBound(to: Float.self) else { return }
            let second = buffers.count > 1 ? buffers[1] : first
            let right = second.mData?.assumingMemoryBound(to: Float.self) ?? left
            let frames = min(frameCount, Int(min(first.mDataByteSize, second.mDataByteSize)) / MemoryLayout<Float>.stride)
            ring.write(left: left, right: right, frames: frames, start: time.start.seconds, duration: time.duration.seconds)
        }

        private func applyAlgorithmicSpatial(
            left: UnsafeMutablePointer<Float>,
            right: UnsafeMutablePointer<Float>,
            frames: Int,
            width: Float,
            wetMix: Float,
            tapMs1: Double,
            tapMs2: Double
        ) {
            let cap = reverbDelayL.count
            guard cap > 0,
                  let delL = reverbDelayL.baseAddress,
                  let delR = reverbDelayR.baseAddress else { return }
            let d1 = max(1, min(cap - 1, Int(sampleRate * tapMs1 / 1000.0)))
            let d2 = max(1, min(cap - 1, Int(sampleRate * tapMs2 / 1000.0)))
            let dryMix: Float = 1.0 - wetMix * 0.35
            var wIdx = reverbWriteIdx

            for i in 0..<frames {
                let lIn = left[i]
                let rIn = right[i]

                // Mid-Side stereo widening
                let mid = 0.5 * (lIn + rIn)
                let side = 0.5 * (lIn - rIn) * width
                let lWide = mid + side
                let rWide = mid - side

                // Cross-coupled early reflections (branchless ring-buffer indexing, no modulo division)
                var idx1 = wIdx - d1
                if idx1 < 0 { idx1 += cap }
                var idx2 = wIdx - d2
                if idx2 < 0 { idx2 += cap }

                let reflL = 0.62 * delR[idx1] + 0.38 * delL[idx2]
                let reflR = 0.62 * delL[idx1] + 0.38 * delR[idx2]

                // Flush subnormal feedback values to zero to prevent FPU denormal stalls during silence
                let nextL = lWide + reflL * 0.22
                let nextR = rWide + reflR * 0.22
                delL[wIdx] = abs(nextL) < 1e-20 ? 0.0 : nextL
                delR[wIdx] = abs(nextR) < 1e-20 ? 0.0 : nextR

                wIdx += 1
                if wIdx >= cap { wIdx = 0 }

                // Soft-clip safety limiter
                left[i] = max(-0.99, min(0.99, lWide * dryMix + reflL * wetMix))
                right[i] = max(-0.99, min(0.99, rWide * dryMix + reflR * wetMix))
            }
            reverbWriteIdx = wIdx
        }

        private func applyCustomIR(
            left: UnsafeMutablePointer<Float>,
            right: UnsafeMutablePointer<Float>,
            frames: Int,
            irL: UnsafeMutableBufferPointer<Float>,
            irR: UnsafeMutableBufferPointer<Float>
        ) {
            let irLen = irL.count
            guard irLen > 0,
                  scratchFrameCapacity > 0,
                  let irLBase = irL.baseAddress,
                  let irRBase = irR.baseAddress,
                  let scratchL = firScratchL.baseAddress,
                  let scratchR = firScratchR.baseAddress,
                  let outL = firOutL.baseAddress,
                  let outR = firOutR.baseAddress else { return }

            let histLen = irLen - 1
            let floatStride = MemoryLayout<Float>.stride
            var dryVar: Float = 0.72
            var wetVar: Float = 0.45
            var lowClip: Float = -0.99
            var highClip: Float = 0.99

            // Zero-allocation chunked overlap-save convolution with exact causal alignment (history = irLen - 1)
            var offset = 0
            while offset < frames {
                let n = min(frames - offset, scratchFrameCapacity)
                let srcL = left.advanced(by: offset)
                let srcR = right.advanced(by: offset)

                _ = memcpy(scratchL.advanced(by: histLen), srcL, n * floatStride)
                _ = memcpy(scratchR.advanced(by: histLen), srcR, n * floatStride)

                vDSP_conv(scratchL, 1, irLBase.advanced(by: irLen - 1), -1, outL, 1, vDSP_Length(n), vDSP_Length(irLen))
                vDSP_conv(scratchR, 1, irRBase.advanced(by: irLen - 1), -1, outR, 1, vDSP_Length(n), vDSP_Length(irLen))

                if histLen > 0 {
                    _ = memmove(scratchL, scratchL.advanced(by: n), histLen * floatStride)
                    _ = memmove(scratchR, scratchR.advanced(by: n), histLen * floatStride)
                }

                vDSP_vsmsma(srcL, 1, &dryVar, outL, 1, &wetVar, srcL, 1, vDSP_Length(n))
                vDSP_vclip(srcL, 1, &lowClip, &highClip, srcL, 1, vDSP_Length(n))
                vDSP_vsmsma(srcR, 1, &dryVar, outR, 1, &wetVar, srcR, 1, vDSP_Length(n))
                vDSP_vclip(srcR, 1, &lowClip, &highClip, srcR, 1, vDSP_Length(n))

                offset += n
            }
        }
    }
}
