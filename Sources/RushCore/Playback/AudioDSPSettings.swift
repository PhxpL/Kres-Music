import Accelerate
import AVFoundation
import Foundation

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

        for idx in 0..<frames {
            let leftSample = left[idx]
            let rightSample = right?[idx] ?? leftSample
            let peak = max(abs(leftSample), abs(rightSample))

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
            let compL = leftSample * drcGain
            let compR = rightSample * drcGain
            let postPeak = max(abs(compL), abs(compR))

            if postPeak > limiterEnvelope {
                limiterEnvelope = limAttackCoeff * limiterEnvelope + (1.0 - limAttackCoeff) * postPeak
            } else {
                limiterEnvelope = limReleaseCoeff * limiterEnvelope + (1.0 - limReleaseCoeff) * postPeak
            }

            let limGain: Float = limiterEnvelope > ceiling ? (ceiling / limiterEnvelope) : 1.0
            left[idx] = min(max(compL * limGain, -ceiling), ceiling)
            if let right {
                right[idx] = min(max(compR * limGain, -ceiling), ceiling)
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
    /// Headphone crossfeed (BS2B).
    public var crossfeed: CrossfeedPreset = .off
    /// The name of a `HeadphoneCorrection`.
    public var headphones: String?

    private enum CodingKeys: String, CodingKey {
        case isEQEnabled, preset, bandGains, vibrantBass, autoHeadroomComp
        case isSpatialEnabled, spatialPreset, nightMode, customIRPath, crossfeed, headphones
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
        crossfeed = try container.decodeIfPresent(CrossfeedPreset.self, forKey: .crossfeed) ?? .off
        headphones = try container.decodeIfPresent(String.self, forKey: .headphones)
    }

    public var isAnyProcessingActive: Bool {
        let eqActive = isEQEnabled && (bandGains.contains { abs($0) > 0.05 } || vibrantBass > 0.05)
        let spatialActive = isSpatialEnabled && spatialPreset != .off
        return eqActive || spatialActive || nightMode != .off || crossfeed != .off || reducesVocals || keyShift != 0 || headphones != nil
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
        let hasSpatial = settings.isSpatialEnabled && settings.spatialPreset != .off
        if !hasSpatial && !hasAnyPositiveEQGain(settings) {
            return 0.0
        }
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
                for section in coeffs {
                    // H(e^jw) = (b0 + b1 e^-jw + b2 e^-j2w) / (1 + a1 e^-jw + a2 e^-j2w)
                    let numRe = section.b0 + section.b1 * cosW + section.b2 * cos2W
                    let numIm = -section.b1 * sinW - section.b2 * sin2W
                    let denRe = 1.0 + section.a1 * cosW + section.a2 * cos2W
                    let denIm = -section.a1 * sinW - section.a2 * sin2W
                    let numMag2 = numRe * numRe + numIm * numIm
                    let denMag2 = max(1e-12, denRe * denRe + denIm * denIm)
                    mag2 *= numMag2 / denMag2
                }
                if mag2 > peakMag2 { peakMag2 = mag2 }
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

    private static func hasAnyPositiveEQGain(_ settings: AudioDSPSettings) -> Bool {
        if settings.isEQEnabled {
            if settings.vibrantBass > 0.05 || settings.bandGains.contains(where: { $0 > 0.05 }) {
                return true
            }
        }
        if let correction = HeadphoneCorrection.named(settings.headphones),
           correction.gains.contains(where: { $0 > 0.05 }) {
            return true
        }
        return false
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

// MARK: - Precompiled Immutable DSP Config (Built Off-RT, Destroyed Off-RT)

final class CompiledTapConfig: @unchecked Sendable {
    struct Spec: @unchecked Sendable {
        let version: UInt64
        let irVersion: UInt64
        let settings: AudioDSPSettings
        let targetGainLinear: Float
        let biquadSetup: vDSP_biquad_Setup?
        let sectionMask: UInt32
    }

    let version: UInt64
    let irVersion: UInt64
    let isAnyProcessingActive: Bool
    let isSpatialEnabled: Bool
    let crossfeed: CrossfeedPreset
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
        spec: Spec,
        shifter: PitchShifter?,
        ring: SoundRing?,
        customIRL: UnsafeMutableBufferPointer<Float>,
        customIRR: UnsafeMutableBufferPointer<Float>
    ) {
        self.version = spec.version
        self.irVersion = spec.irVersion
        self.isAnyProcessingActive = spec.settings.isAnyProcessingActive
        self.isSpatialEnabled = spec.settings.isSpatialEnabled
        self.crossfeed = spec.settings.crossfeed
        self.nightMode = spec.settings.nightMode
        self.reducesVocals = spec.settings.reducesVocals
        self.keyShift = spec.settings.keyShift
        self.spatialPreset = spec.settings.spatialPreset
        self.targetGainLinear = spec.targetGainLinear
        self.biquadSetup = spec.biquadSetup
        self.sectionMask = spec.sectionMask
        self.shifter = shifter
        self.ring = ring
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

// MARK: - Biquad & IR Compilation Helpers

struct DSPConfigSnapshot: Sendable {
    let settings: AudioDSPSettings
    let customIRLeft: [Float]
    let customIRRight: [Float]
    let version: UInt64
    let irVersion: UInt64
}

extension AudioDSPProcessor {
    public static func buildBiquadCoefficients(
        settings: AudioDSPSettings,
        sampleRate: Double
    ) -> [BiquadSection] {
        buildBiquadCoefficientsWithMask(settings: settings, sampleRate: sampleRate).sections
    }

    /// Caps stereo impulse response channels to `maxTaps` before RMS normalization so gain matches `compileConfig`.
    static func normalizeIR(
        left: [Float],
        right: [Float],
        maxTaps: Int = maxIRTaps
    ) -> (left: [Float], right: [Float]) {
        let count = min(left.count, min(right.count, maxTaps))
        guard count > 0 else { return ([], []) }

        var cappedLeft = Array(left.prefix(count))
        var cappedRight = Array(right.prefix(count))
        var sumSqL: Float = 0
        var sumSqR: Float = 0
        vDSP_svesq(cappedLeft, 1, &sumSqL, vDSP_Length(count))
        vDSP_svesq(cappedRight, 1, &sumSqR, vDSP_Length(count))
        let rms = sqrt(max(max(sumSqL, sumSqR), 1e-6))
        var scale = min(1.0, 0.85 / rms)
        vDSP_vsmul(cappedLeft, 1, &scale, &cappedLeft, 1, vDSP_Length(count))
        vDSP_vsmul(cappedRight, 1, &scale, &cappedRight, 1, vDSP_Length(count))
        return (cappedLeft, cappedRight)
    }

    static let maxIRFileBytes = 16 * 1024 * 1024

    static func loadAndNormalizeIR(fromPath path: String) -> (left: [Float], right: [Float])? {
        let url = URL(fileURLWithPath: path)
        if let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]) {
            if values.isRegularFile == false { return nil }
            if let fileSize = values.fileSize, fileSize > maxIRFileBytes { return nil }
        }
        guard let file = try? AVAudioFile(forReading: url), file.length > 0 else { return nil }
        let maxFrames = AVAudioFrameCount(min(file.length, Int64(Self.maxIRTaps)))
        let channels = max(1, min(file.fileFormat.channelCount, 2))
        guard maxFrames > 0,
              let format = AVAudioFormat(
                  commonFormat: .pcmFormatFloat32, sampleRate: file.fileFormat.sampleRate,
                  channels: channels, interleaved: false
              ),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: maxFrames),
              (try? file.read(into: buffer, frameCount: maxFrames)) != nil else { return nil }

        let count = min(Int(buffer.frameLength), Self.maxIRTaps)
        guard count > 0, let channelData = buffer.floatChannelData else { return nil }
        let rawLeft = Array(UnsafeBufferPointer(start: channelData[0], count: count))
        let rawRight = format.channelCount > 1 ? Array(UnsafeBufferPointer(start: channelData[1], count: count)) : rawLeft
        return normalizeIR(left: rawLeft, right: rawRight, maxTaps: Self.maxIRTaps)
    }

    static func compileConfig(
        snapshot: DSPConfigSnapshot,
        sampleRate: Double,
        tools: (shifter: PitchShifter?, ring: SoundRing?)
    ) -> CompiledTapConfig {
        let settings = snapshot.settings
        let safeRate = sampleRate > 0 ? sampleRate : 48_000
        let (sections, sectionMask) = buildBiquadCoefficientsWithMask(settings: settings, sampleRate: safeRate)
        let setup = createBiquadSetup(from: sections)
        let headroomDb = AudioDSPSettings.headroomAttenuationDb(settings: settings, coeffs: sections, sampleRate: safeRate)
        let targetGainLinear = Float(pow(10.0, headroomDb / 20.0))

        let irCount = min(snapshot.customIRLeft.count, min(snapshot.customIRRight.count, maxIRTaps))
        let irLBuf = copyIRBuffer(snapshot.customIRLeft, count: irCount)
        let irRBuf = copyIRBuffer(snapshot.customIRRight, count: irCount)

        return CompiledTapConfig(
            spec: CompiledTapConfig.Spec(
                version: snapshot.version,
                irVersion: snapshot.irVersion,
                settings: settings,
                targetGainLinear: targetGainLinear,
                biquadSetup: setup,
                sectionMask: sectionMask
            ),
            shifter: tools.shifter,
            ring: tools.ring,
            customIRL: irLBuf,
            customIRR: irRBuf
        )
    }

    private static func createBiquadSetup(from sections: [BiquadSection]) -> vDSP_biquad_Setup? {
        guard !sections.isEmpty else { return nil }
        var packed: [Double] = []
        packed.reserveCapacity(sections.count * 5)
        for section in sections {
            packed.append(section.b0)
            packed.append(section.b1)
            packed.append(section.b2)
            packed.append(section.a1)
            packed.append(section.a2)
        }
        return vDSP_biquad_CreateSetup(packed, vDSP_Length(sections.count))
    }

    private static func copyIRBuffer(_ source: [Float], count: Int) -> UnsafeMutableBufferPointer<Float> {
        guard count > 0 else { return UnsafeMutableBufferPointer(start: nil, count: 0) }
        let buf = UnsafeMutableBufferPointer<Float>.allocate(capacity: count)
        source.withUnsafeBufferPointer { src in
            if let srcBase = src.baseAddress, let dstBase = buf.baseAddress {
                dstBase.initialize(from: srcBase, count: count)
            }
        }
        return buf
    }

    static func buildBiquadCoefficientsWithMask(
        settings: AudioDSPSettings,
        sampleRate: Double
    ) -> (sections: [BiquadSection], mask: UInt32) {
        guard sampleRate > 0 else { return ([], 0) }
        var sections: [BiquadSection] = []
        sections.reserveCapacity(maxBiquadSections)
        var mask: UInt32 = 0

        if settings.isEQEnabled {
            for (idx, freq) in AudioDSPSettings.bandFrequencies.enumerated() {
                let gainDb = idx < settings.bandGains.count ? settings.bandGains[idx] : 0.0
                guard abs(gainDb) > 0.05, freq < sampleRate * 0.45 else { continue }
                sections.append(peakingEQ(frequency: freq, qFactor: 1.414, gainDb: gainDb, sampleRate: sampleRate))
                mask |= (1 << idx)
            }

            if settings.vibrantBass > 0.05 {
                let factor = settings.vibrantBass / 10.0
                sections.append(lowShelfEQ(frequency: 58.0, qFactor: 0.72, gainDb: 5.5 * factor, sampleRate: sampleRate))
                sections.append(peakingEQ(frequency: 112.0, qFactor: 1.25, gainDb: 2.8 * factor, sampleRate: sampleRate))
                mask |= (1 << 10) | (1 << 11)
            }
        }

        if let correction = HeadphoneCorrection.named(settings.headphones) {
            for (idx, freq) in HeadphoneCorrection.frequencies.enumerated() where freq < sampleRate * 0.45 {
                sections.append(
                    peakingEQ(frequency: freq, qFactor: HeadphoneCorrection.q, gainDb: correction.gains[idx], sampleRate: sampleRate)
                )
                mask |= 1 << (12 + idx)
            }
        }

        return (sections, mask)
    }

    private static func peakingEQ(frequency: Double, qFactor: Double, gainDb: Double, sampleRate: Double) -> BiquadSection {
        let amp = pow(10.0, gainDb / 40.0)
        let w0 = 2.0 * Double.pi * frequency / sampleRate
        let cosW0 = cos(w0)
        let alpha = sin(w0) / (2.0 * qFactor)

        let b0 = 1.0 + alpha * amp
        let b1 = -2.0 * cosW0
        let b2 = 1.0 - alpha * amp
        let a0 = 1.0 + alpha / amp
        let a1 = -2.0 * cosW0
        let a2 = 1.0 - alpha / amp
        return BiquadSection(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }

    private static func lowShelfEQ(frequency: Double, qFactor: Double, gainDb: Double, sampleRate: Double) -> BiquadSection {
        let amp = pow(10.0, gainDb / 40.0)
        let w0 = 2.0 * Double.pi * frequency / sampleRate
        let cosW0 = cos(w0)
        let sinW0 = sin(w0)
        let alpha = sinW0 / (2.0 * qFactor)
        let twoSqrtAAlpha = 2.0 * sqrt(amp) * alpha

        let b0 = amp * ((amp + 1.0) - (amp - 1.0) * cosW0 + twoSqrtAAlpha)
        let b1 = 2.0 * amp * ((amp - 1.0) - (amp + 1.0) * cosW0)
        let b2 = amp * ((amp + 1.0) - (amp - 1.0) * cosW0 - twoSqrtAAlpha)
        let a0 = (amp + 1.0) + (amp - 1.0) * cosW0 + twoSqrtAAlpha
        let a1 = -2.0 * ((amp - 1.0) + (amp + 1.0) * cosW0)
        let a2 = (amp + 1.0) + (amp - 1.0) * cosW0 - twoSqrtAAlpha
        return BiquadSection(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }
}
