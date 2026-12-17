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
    public var customIRPath: String? = nil

    public init() {}

    public var isAnyProcessingActive: Bool {
        let eqActive = isEQEnabled && (bandGains.contains { abs($0) > 0.05 } || vibrantBass > 0.05)
        let spatialActive = isSpatialEnabled && spatialPreset != .off
        return eqActive || spatialActive
    }

    /// Computes Cider-inspired `intelliGainComp` pre-gain attenuation in dB (<= 0 dB)
    /// by sweeping the combined biquad magnitude response across 20 Hz..20 kHz.
    public func computedHeadroomAttenuationDb(sampleRate: Double = 48_000) -> Double {
        guard autoHeadroomComp, isAnyProcessingActive else { return 0.0 }
        let coeffs = AudioDSPProcessor.buildBiquadCoefficients(settings: self, sampleRate: sampleRate)
        var peakLinear: Double = 1.0

        if !coeffs.isEmpty {
            let steps = 256
            let minLog = log10(20.0)
            let maxLog = log10(min(20_000.0, sampleRate * 0.48))
            for i in 0..<steps {
                let t = Double(i) / Double(steps - 1)
                let freq = pow(10.0, minLog + t * (maxLog - minLog))
                let omega = 2.0 * Double.pi * freq / sampleRate
                let cosW = cos(omega)
                let sinW = sin(omega)
                let cos2W = cos(2.0 * omega)
                let sin2W = sin(2.0 * omega)

                var mag = 1.0
                for c in coeffs {
                    // H(e^jw) = (b0 + b1 e^-jw + b2 e^-j2w) / (1 + a1 e^-jw + a2 e^-j2w)
                    let numRe = c.b0 + c.b1 * cosW + c.b2 * cos2W
                    let numIm = -c.b1 * sinW - c.b2 * sin2W
                    let denRe = 1.0 + c.a1 * cosW + c.a2 * cos2W
                    let denIm = -c.a1 * sinW - c.a2 * sin2W
                    let numMag2 = numRe * numRe + numIm * numIm
                    let denMag2 = max(1e-12, denRe * denRe + denIm * denIm)
                    mag *= sqrt(numMag2 / denMag2)
                }
                if mag > peakLinear {
                    peakLinear = mag
                }
            }
        }

        if isSpatialEnabled && spatialPreset != .off {
            peakLinear *= spatialPreset.gainCompensationFactor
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

    private struct SharedState {
        var settings: AudioDSPSettings = AudioDSPSettings.load()
        var customIRLeft: [Float] = []
        var customIRRight: [Float] = []
        var version: UInt64 = 1
    }

    private let stateLock = OSAllocatedUnfairLock(initialState: SharedState())

    private init() {
        let initial = stateLock.withLock { $0.settings }
        if let path = initial.customIRPath {
            loadCustomIR(fromPath: path)
        }
    }

    public func updateSettings(_ newSettings: AudioDSPSettings) {
        let previousPath = stateLock.withLock { state -> String? in
            let oldPath = state.settings.customIRPath
            state.settings = newSettings
            state.version &+= 1
            return oldPath
        }
        newSettings.save()
        if newSettings.customIRPath != previousPath {
            if let path = newSettings.customIRPath {
                loadCustomIR(fromPath: path)
            } else {
                stateLock.withLock { state in
                    state.customIRLeft = []
                    state.customIRRight = []
                    state.version &+= 1
                }
            }
        }
    }

    public func currentSettings() -> AudioDSPSettings {
        stateLock.withLock { $0.settings }
    }

    public func loadCustomIR(fromPath path: String) {
        let url = URL(fileURLWithPath: path)
        guard let file = try? AVAudioFile(forReading: url) else { return }
        let maxFrames = min(AVAudioFrameCount(file.length), 16_384) // cap ~340ms at 48kHz for real-time safety
        guard maxFrames > 0,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: file.fileFormat.sampleRate, channels: min(file.fileFormat.channelCount, 2), interleaved: false),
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

        // Normalize IR energy so arbitrary .wav files don't blow out volume
        var sumSq: Float = 0
        vDSP_svesq(left, 1, &sumSq, vDSP_Length(count))
        let rms = sqrt(max(sumSq, 1e-6))
        var scale = min(1.0, 0.85 / rms)
        vDSP_vsmul(left, 1, &scale, &left, 1, vDSP_Length(count))
        vDSP_vsmul(right, 1, &scale, &right, 1, vDSP_Length(count))

        let finalLeft = left
        let finalRight = right
        stateLock.withLock { state in
            state.customIRLeft = finalLeft
            state.customIRRight = finalRight
            state.version &+= 1
        }
    }

    // MARK: - Biquad Coefficient Design (Audio EQ Cookbook)

    public static func buildBiquadCoefficients(settings: AudioDSPSettings, sampleRate: Double) -> [BiquadSection] {
        guard settings.isEQEnabled else { return [] }
        var sections: [BiquadSection] = []

        // 10 ISO peaking bands
        for (idx, freq) in AudioDSPSettings.bandFrequencies.enumerated() {
            let gainDb = idx < settings.bandGains.count ? settings.bandGains[idx] : 0.0
            guard abs(gainDb) > 0.05, freq < sampleRate * 0.45 else { continue }
            sections.append(peakingEQ(frequency: freq, q: 1.414, gainDb: gainDb, sampleRate: sampleRate))
        }

        // Cider-inspired Vibrant Bass (warm sub + punchy mid-bass shaping)
        if settings.vibrantBass > 0.05 {
            let factor = settings.vibrantBass / 10.0
            sections.append(lowShelfEQ(frequency: 58.0, q: 0.72, gainDb: 5.5 * factor, sampleRate: sampleRate))
            sections.append(peakingEQ(frequency: 112.0, q: 1.25, gainDb: 2.8 * factor, sampleRate: sampleRate))
        }

        return sections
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
                ctx.prepare(sampleRate: processingFormat.pointee.mSampleRate, channels: Int(processingFormat.pointee.mChannelsPerFrame), maxFrames: Int(maxFrames))
            },
            unprepare: { tap in
                let ctx = Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                ctx.unprepare()
            },
            process: { tap, numberFrames, _, bufferListInOut, numberFramesOut, flagsOut in
                let status = MTAudioProcessingTapGetSourceAudio(tap, numberFrames, bufferListInOut, flagsOut, nil, numberFramesOut)
                guard status == noErr else { return }
                let ctx = Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                ctx.process(bufferList: bufferListInOut, frameCount: Int(numberFramesOut.pointee))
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

    // MARK: - Per-Tap Real-Time DSP Context

    private final class TapContext {
        let processor: AudioDSPProcessor
        var sampleRate: Double = 48_000
        var channels: Int = 2
        var lastVersion: UInt64 = 0

        var settings = AudioDSPSettings()
        var biquadSetup: vDSP_biquad_Setup?
        var delayBuffers: [[Float]] = []
        var currentGainLinear: Float = 1.0
        var targetGainLinear: Float = 1.0

        // Short circular delay lines for algorithmic Spatial early reflections
        var reverbDelayL: [Float] = []
        var reverbDelayR: [Float] = []
        var reverbWriteIdx: Int = 0

        // Custom IR ring buffer (short time-domain FIR up to 2048 taps for glitch-free real-time tap)
        var customIRL: [Float] = []
        var customIRR: [Float] = []
        var firHistoryL: [Float] = []
        var firHistoryR: [Float] = []

        init(processor: AudioDSPProcessor) {
            self.processor = processor
        }

        deinit {
            if let setup = biquadSetup {
                vDSP_biquad_DestroySetup(setup)
            }
        }

        func prepare(sampleRate: Double, channels: Int, maxFrames: Int) {
            self.sampleRate = sampleRate > 0 ? sampleRate : 48_000
            self.channels = max(1, channels)
            let delayCapacity = Int(self.sampleRate * 0.08) // 80ms stereo early-reflection buffer
            self.reverbDelayL = Array(repeating: 0, count: delayCapacity)
            self.reverbDelayR = Array(repeating: 0, count: delayCapacity)
            self.reverbWriteIdx = 0
            self.lastVersion = 0
            refreshIfNeeded()
        }

        func unprepare() {
            if let setup = biquadSetup {
                vDSP_biquad_DestroySetup(setup)
                biquadSetup = nil
            }
            delayBuffers = []
            reverbDelayL = []
            reverbDelayR = []
            firHistoryL = []
            firHistoryR = []
        }

        private func refreshIfNeeded() {
            let currentVersion = self.lastVersion
            let snapshot = processor.stateLock.withLock { state -> (UInt64, AudioDSPSettings, [Float], [Float])? in
                guard state.version != currentVersion else { return nil }
                return (state.version, state.settings, state.customIRLeft, state.customIRRight)
            }
            guard let (ver, newSettings, irL, irR) = snapshot else { return }
            self.lastVersion = ver
            self.settings = newSettings

            if let old = biquadSetup {
                vDSP_biquad_DestroySetup(old)
                biquadSetup = nil
            }

            let sections = AudioDSPProcessor.buildBiquadCoefficients(settings: newSettings, sampleRate: sampleRate)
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
                biquadSetup = vDSP_biquad_CreateSetup(packed, vDSP_Length(sections.count))
                delayBuffers = (0..<channels).map { _ in Array(repeating: 0.0, count: 2 * sections.count + 2) }
            } else {
                delayBuffers = []
            }

            let headroomDb = newSettings.computedHeadroomAttenuationDb(sampleRate: sampleRate)
            targetGainLinear = Float(pow(10.0, headroomDb / 20.0))

            // Keep up to 1024 taps (~21ms) for fast vDSP_conv in the real-time tap
            let maxTaps = 1024
            customIRL = Array(irL.prefix(maxTaps))
            customIRR = Array(irR.prefix(maxTaps))
            if !customIRL.isEmpty {
                firHistoryL = Array(repeating: 0, count: customIRL.count)
                firHistoryR = Array(repeating: 0, count: customIRR.count)
            } else {
                firHistoryL = []
                firHistoryR = []
            }
        }

        func process(bufferList: UnsafeMutablePointer<AudioBufferList>, frameCount: Int) {
            guard frameCount > 0 else { return }
            refreshIfNeeded()
            guard settings.isAnyProcessingActive else { return }

            let abl = UnsafeMutableAudioBufferListPointer(bufferList)
            guard !abl.isEmpty else { return }

            // Smooth gain ramp to prevent zipper clicks when toggling EQ/headroom
            let alpha: Float = 0.08
            currentGainLinear += (targetGainLinear - currentGainLinear) * alpha

            // 1. Pre-gain (`intelliGainComp`) + Biquad EQ cascade per non-interleaved channel
            for ch in 0..<abl.count {
                guard let mData = abl[ch].mData else { continue }
                let samples = mData.assumingMemoryBound(to: Float.self)

                if abs(currentGainLinear - 1.0) > 0.0005 {
                    var g = currentGainLinear
                    vDSP_vsmul(samples, 1, &g, samples, 1, vDSP_Length(frameCount))
                }

                if let setup = biquadSetup, ch < delayBuffers.count {
                    vDSP_biquad(setup, &delayBuffers[ch], samples, 1, samples, 1, vDSP_Length(frameCount))
                }
            }

            // 2. Spatial Audio (Stereo Mid/Side width + Early Reflections or Custom IR)
            if settings.isSpatialEnabled && settings.spatialPreset != .off && abl.count >= 2,
               let lPtr = abl[0].mData?.assumingMemoryBound(to: Float.self),
               let rPtr = abl[1].mData?.assumingMemoryBound(to: Float.self) {
                switch settings.spatialPreset {
                case .off:
                    break
                case .studio:
                    applyAlgorithmicSpatial(left: lPtr, right: rPtr, frames: frameCount, width: 1.15, wetMix: 0.12, tapMs1: 11, tapMs2: 23)
                case .wideStage:
                    applyAlgorithmicSpatial(left: lPtr, right: rPtr, frames: frameCount, width: 1.38, wetMix: 0.18, tapMs1: 16, tapMs2: 34)
                case .concertHall:
                    applyAlgorithmicSpatial(left: lPtr, right: rPtr, frames: frameCount, width: 1.28, wetMix: 0.28, tapMs1: 24, tapMs2: 53)
                case .customIR:
                    if !customIRL.isEmpty {
                        applyCustomIR(left: lPtr, right: rPtr, frames: frameCount)
                    } else {
                        applyAlgorithmicSpatial(left: lPtr, right: rPtr, frames: frameCount, width: 1.2, wetMix: 0.15, tapMs1: 14, tapMs2: 29)
                    }
                }
            }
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
            guard cap > 0 else { return }
            let d1 = max(1, min(cap - 1, Int(sampleRate * tapMs1 / 1000.0)))
            let d2 = max(1, min(cap - 1, Int(sampleRate * tapMs2 / 1000.0)))
            let dryMix: Float = 1.0 - wetMix * 0.35

            for i in 0..<frames {
                let lIn = left[i]
                let rIn = right[i]

                // Mid-Side stereo widening
                let mid = 0.5 * (lIn + rIn)
                let side = 0.5 * (lIn - rIn) * width
                let lWide = mid + side
                let rWide = mid - side

                // Cross-coupled early reflections
                let idx1 = (reverbWriteIdx - d1 + cap) % cap
                let idx2 = (reverbWriteIdx - d2 + cap) % cap
                let reflL = 0.62 * reverbDelayR[idx1] + 0.38 * reverbDelayL[idx2]
                let reflR = 0.62 * reverbDelayL[idx1] + 0.38 * reverbDelayR[idx2]

                reverbDelayL[reverbWriteIdx] = lWide + reflL * 0.22
                reverbDelayR[reverbWriteIdx] = rWide + reflR * 0.22
                reverbWriteIdx = (reverbWriteIdx + 1) % cap

                // Soft-clip safety limiter
                left[i] = max(-0.99, min(0.99, lWide * dryMix + reflL * wetMix))
                right[i] = max(-0.99, min(0.99, rWide * dryMix + reflR * wetMix))
            }
        }

        private func applyCustomIR(
            left: UnsafeMutablePointer<Float>,
            right: UnsafeMutablePointer<Float>,
            frames: Int
        ) {
            let irLen = customIRL.count
            guard irLen > 0 else { return }
            let wet: Float = 0.45
            let dry: Float = 0.72

            // Overlap-save style block convolution with vDSP_conv
            let paddedL = firHistoryL + Array(UnsafeBufferPointer(start: left, count: frames))
            let paddedR = firHistoryR + Array(UnsafeBufferPointer(start: right, count: frames))
            var outL = Array(repeating: Float(0), count: frames)
            var outR = Array(repeating: Float(0), count: frames)

            customIRL.withUnsafeBufferPointer { irBuf in
                vDSP_conv(paddedL, 1, irBuf.baseAddress! + (irLen - 1), -1, &outL, 1, vDSP_Length(frames), vDSP_Length(irLen))
            }
            customIRR.withUnsafeBufferPointer { irBuf in
                vDSP_conv(paddedR, 1, irBuf.baseAddress! + (irLen - 1), -1, &outR, 1, vDSP_Length(frames), vDSP_Length(irLen))
            }

            firHistoryL = Array(paddedL.suffix(irLen))
            firHistoryR = Array(paddedR.suffix(irLen))

            for i in 0..<frames {
                left[i] = max(-0.99, min(0.99, left[i] * dry + outL[i] * wet))
                right[i] = max(-0.99, min(0.99, right[i] * dry + outR[i] * wet))
            }
        }
    }
}
