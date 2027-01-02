import Accelerate
import AVFoundation
import CoreMedia
import Foundation
import os

/// Real-time audio DSP processor using `MTAudioProcessingTap` + `Accelerate` (`vDSP`)
/// biquad EQ cascade, `intelliGainComp` pre-gain attenuation, algorithmic soundstage,
/// and optional user-loaded `.wav` impulse response convolution.
public final class AudioDSPProcessor: @unchecked Sendable {
    public static let shared = AudioDSPProcessor()

    static let maxBiquadSections = 22 // 10 ISO bands + 2 Vibrant Bass filters + 10 for headphones
    static let maxIRTaps = 1024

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

        func snapshot() -> DSPConfigSnapshot {
            DSPConfigSnapshot(
                settings: settings,
                customIRLeft: customIRLeft,
                customIRRight: customIRRight,
                version: version,
                irVersion: irVersion
            )
        }
    }

    private struct SettingsTransition: Sendable {
        let changed: Bool
        let version: UInt64
        let previousPath: String?
    }

    private let stateLock: OSAllocatedUnfairLock<SharedState>
    private let configQueue = DispatchQueue(label: "com.rush.audiodsp.config", qos: .userInitiated)

    private init() {
        let state = SharedState()
        self.stateLock = OSAllocatedUnfairLock(initialState: state)
        if let path = state.settings.customIRPath {
            configQueue.async { [weak self] in
                self?.loadCustomIRInternal(fromPath: path, expectedPath: path)
            }
        }
    }

    init(initialSettings: AudioDSPSettings) {
        self.stateLock = OSAllocatedUnfairLock(initialState: SharedState(settings: initialSettings))
    }

    public func updateSettings(_ newSettings: AudioDSPSettings) {
        let transition = stateLock.withLock { state -> SettingsTransition in
            guard state.settings != newSettings else {
                return SettingsTransition(changed: false, version: state.version, previousPath: state.settings.customIRPath)
            }
            let oldPath = state.settings.customIRPath
            state.settings = newSettings
            state.version &+= 1
            if newSettings.customIRPath == nil && oldPath != nil {
                state.customIRLeft = []
                state.customIRRight = []
                state.irVersion &+= 1
            }
            return SettingsTransition(changed: true, version: state.version, previousPath: oldPath)
        }
        guard transition.changed else { return }

        let targetVersion = transition.version
        let pathChanged = newSettings.customIRPath != transition.previousPath
        let newPath = newSettings.customIRPath

        configQueue.async { [weak self] in
            guard let self else { return }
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

    func customIRBuffersForTesting() -> (left: [Float], right: [Float]) {
        stateLock.withLock { ($0.customIRLeft, $0.customIRRight) }
    }

    func loadCustomIRInternal(fromPath path: String, expectedPath: String?) {
        guard let normalized = Self.loadAndNormalizeIR(fromPath: path) else { return }

        let applied = stateLock.withLock { state -> Bool in
            if let expectedPath, state.settings.customIRPath != expectedPath { return false }
            state.customIRLeft = normalized.left
            state.customIRRight = normalized.right
            state.irVersion &+= 1
            state.version &+= 1
            return true
        }
        if applied { compileAndPublishToActiveTaps() }
    }

    fileprivate func registerTapAndSnapshot(_ tap: TapContext) -> DSPConfigSnapshot {
        stateLock.withLock { state in
            state.activeTaps.removeAll { $0.tap == nil || $0.tap === tap }
            state.activeTaps.append(WeakTap(tap))
            return state.snapshot()
        }
    }

    fileprivate func unregisterTap(_ tap: TapContext) {
        stateLock.withLock { state in
            state.activeTaps.removeAll { $0.tap == nil || $0.tap === tap }
        }
    }

    private func compileAndPublishToActiveTaps() {
        let (snapshot, taps) = stateLock.withLock { state -> (DSPConfigSnapshot, [TapContext]) in
            state.activeTaps.removeAll { $0.tap == nil }
            return (state.snapshot(), state.activeTaps.compactMap(\.tap))
        }
        for tap in taps {
            let sampleRate = tap.configuredSampleRate
            let tools = tap.tools(for: snapshot.settings, sampleRate: sampleRate > 0 ? sampleRate : 48_000)
            tap.publishConfig(Self.compileConfig(snapshot: snapshot, sampleRate: sampleRate, tools: tools))
        }
    }

    // MARK: - MTAudioProcessingTap Construction

    public func makeAudioMix(for asset: AVAsset) async -> AVAudioMix? {
        guard let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first else { return nil }
        return makeAudioMix(for: audioTrack)
    }

    public func makeAudioMix(for audioTrack: AVAssetTrack) -> AVAudioMix? {
        let context = TapContext(processor: self)
        let retainedContext = Unmanaged.passRetained(context).toOpaque()
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: retainedContext,
            init: { _, clientInfo, tapStorageOut in tapStorageOut.pointee = clientInfo },
            finalize: { tap in Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release() },
            prepare: { tap, maxFrames, processingFormat in
                Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap))
                    .takeUnretainedValue().prepare(format: processingFormat.pointee, maxFrames: Int(maxFrames))
            },
            unprepare: { tap in
                Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue().unprepare()
            },
            process: { tap, numberFrames, _, bufferListInOut, numberFramesOut, flagsOut in
                var time = CMTimeRange.invalid
                let status = MTAudioProcessingTapGetSourceAudio(tap, numberFrames, bufferListInOut, flagsOut, &time, numberFramesOut)
                guard status == noErr else { return }
                Unmanaged<TapContext>.fromOpaque(MTAudioProcessingTapGetStorage(tap))
                    .takeUnretainedValue().process(bufferList: bufferListInOut, frameCount: Int(numberFramesOut.pointee), time: time)
            }
        )

        var tap: MTAudioProcessingTap?
        let status = MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap)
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
}

// MARK: - Per-Tap Real-Time DSP Context (Zero-Allocation, Non-Blocking RT Callback)

private final class TapContext: @unchecked Sendable {
    private static let delayStride = 2 * AudioDSPProcessor.maxBiquadSections + 2
    private static let ringSeconds = 10.0

    private struct Mailbox: Sendable {
        var pending: CompiledTapConfig?
        var retired: CompiledTapConfig?
        var sampleRate: Double = 48_000
    }

    /// What takes memory, made only for a setting that needs it and never on the audio thread.
    private struct Tools: Sendable {
        var shifter: PitchShifter?
        var ring: SoundRing?
        var sampleRate = 0.0
    }

    struct SpatialSpec { let width, wetMix: Float; let tapMs1, tapMs2: Double }

    let processor: AudioDSPProcessor
    private let mailbox = OSAllocatedUnfairLock(initialState: Mailbox())
    private let toolbox = OSAllocatedUnfairLock(initialState: Tools())

    private var sampleRate: Double = 48_000
    private var channels: Int = 2
    private var isSupportedFormat = true
    private var activeConfig: CompiledTapConfig?
    private var activeSectionMask: UInt32 = 0
    private var activeIRVersion: UInt64 = 0
    private var currentGainLinear: Float = 1.0
    private var vocalReducer = VocalReducer(sampleRate: 48_000)
    private var crossfeedFilter = BS2BCrossfeedFilter()
    private var nightModeDynamics = NightModeDynamics()

    private var delayMem = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
    private var reverbDelayL = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
    private var reverbDelayR = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
    private var reverbWriteIdx = 0
    private var scratchFrameCapacity = 0
    private var firScratchL = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
    private var firScratchR = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
    private var firOutL = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)
    private var firOutR = UnsafeMutableBufferPointer<Float>(start: nil, count: 0)

    var ring: SoundRing? { toolbox.withLock { $0.ring } }
    var configuredSampleRate: Double { mailbox.withLock { $0.sampleRate } }

    init(processor: AudioDSPProcessor) { self.processor = processor }
    deinit { unprepare() }

    func tools(for settings: AudioDSPSettings, sampleRate: Double) -> (shifter: PitchShifter?, ring: SoundRing?) {
        toolbox.withLock { tools in
            if tools.sampleRate != sampleRate { tools = Tools(sampleRate: sampleRate) }
            if settings.keyShift != 0, tools.shifter == nil { tools.shifter = PitchShifter(sampleRate: sampleRate) }
            if settings.keepsSound, tools.ring == nil {
                tools.ring = SoundRing(capacity: Int(sampleRate * Self.ringSeconds), sampleRate: sampleRate)
            } else if !settings.keepsSound {
                tools.ring = nil
            }
            return (tools.shifter, tools.ring)
        }
    }

    /// Called from non-RT `configQueue` to deliver a precompiled config and dispose any retired config off-RT.
    func publishConfig(_ config: CompiledTapConfig) {
        let garbage = mailbox.withLock { box -> (CompiledTapConfig?, CompiledTapConfig?) in
            let drained = (box.pending, box.retired)
            box.pending = config; box.retired = nil
            return drained
        }
        _ = garbage
    }

    func prepare(format: AudioStreamBasicDescription, maxFrames: Int) {
        releaseBuffers()
        let resolvedRate = format.mSampleRate > 0 ? format.mSampleRate : 48_000
        let resolvedChannels = max(1, Int(format.mChannelsPerFrame))
        let isLinearPCM = format.mFormatID == kAudioFormatLinearPCM
        let isFloat32 = (format.mFormatFlags & kAudioFormatFlagIsFloat) != 0 && format.mBitsPerChannel == 32
        let isNonInterleaved = (format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0

        sampleRate = resolvedRate
        vocalReducer = VocalReducer(sampleRate: resolvedRate)
        nightModeDynamics.reset()
        channels = resolvedChannels
        isSupportedFormat = isLinearPCM && isFloat32 && (isNonInterleaved || resolvedChannels == 1)
        mailbox.withLock { $0.sampleRate = resolvedRate }

        delayMem = Self.allocateZeroed(count: resolvedChannels * Self.delayStride)
        let reverbCap = max(1, Int(resolvedRate * 0.08))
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

        let snapshot = processor.registerTapAndSnapshot(self)
        let initialTools = tools(for: snapshot.settings, sampleRate: resolvedRate)
        let initialConfig = AudioDSPProcessor.compileConfig(snapshot: snapshot, sampleRate: resolvedRate, tools: initialTools)
        let chosen = mailbox.withLock { box -> CompiledTapConfig in
            if let pending = box.pending, pending.version >= initialConfig.version {
                box.pending = nil
                return pending
            }
            box.pending = nil
            box.retired = nil
            return initialConfig
        }
        activeConfig = chosen
        activeSectionMask = chosen.sectionMask
        activeIRVersion = chosen.irVersion
        currentGainLinear = chosen.targetGainLinear
        crossfeedFilter.configure(preset: chosen.crossfeed, sampleRate: resolvedRate)
    }

    func unprepare() {
        processor.unregisterTap(self)
        activeConfig = nil
        let drained = mailbox.withLock { box -> (CompiledTapConfig?, CompiledTapConfig?) in
            let items = (box.pending, box.retired)
            box.pending = nil; box.retired = nil
            return items
        }
        _ = drained
        releaseBuffers()
    }

    private func releaseBuffers() {
        Self.deallocate(&delayMem); Self.deallocate(&reverbDelayL); Self.deallocate(&reverbDelayR)
        Self.deallocate(&firScratchL); Self.deallocate(&firScratchR)
        Self.deallocate(&firOutL); Self.deallocate(&firOutR)
        scratchFrameCapacity = 0
    }

    private static func allocateZeroed(count: Int) -> UnsafeMutableBufferPointer<Float> {
        guard count > 0 else { return UnsafeMutableBufferPointer(start: nil, count: 0) }
        let buf = UnsafeMutableBufferPointer<Float>.allocate(capacity: count)
        buf.initialize(repeating: 0.0)
        return buf
    }

    private static func deallocate(_ buf: inout UnsafeMutableBufferPointer<Float>) {
        if buf.baseAddress != nil { buf.deinitialize(); buf.deallocate() }
        buf = UnsafeMutableBufferPointer(start: nil, count: 0)
    }

    private func zeroBuffer(_ buf: UnsafeMutableBufferPointer<Float>) {
        guard let base = buf.baseAddress, buf.count > 0 else { return }
        _ = memset(base, 0, buf.count * MemoryLayout<Float>.stride)
    }

    private func pollPendingConfigNonBlocking() {
        let currentActive = activeConfig
        let swapped: CompiledTapConfig? = mailbox.withLockIfAvailable { box -> CompiledTapConfig? in
            guard let next = box.pending, box.retired == nil else { return nil }
            box.retired = currentActive
            box.pending = nil
            return next
        } ?? nil

        guard let next = swapped else { return }
        activeConfig = next
        if next.crossfeed != crossfeedFilter.preset || abs(sampleRate - crossfeedFilter.sampleRate) > 1.0 {
            crossfeedFilter.configure(preset: next.crossfeed, sampleRate: sampleRate)
        }

        if next.sectionMask != activeSectionMask {
            zeroBuffer(delayMem)
            activeSectionMask = next.sectionMask
        }
        if next.irVersion != activeIRVersion {
            zeroBuffer(firScratchL)
            zeroBuffer(firScratchR)
            activeIRVersion = next.irVersion
        }
    }
}

// MARK: - Real-Time Audio Processing

extension TapContext {
    func process(bufferList: UnsafeMutablePointer<AudioBufferList>, frameCount: Int, time: CMTimeRange) {
        guard frameCount > 0, isSupportedFormat else { return }
        pollPendingConfigNonBlocking()
        guard let config = activeConfig else { return }
        if let ring = config.ring { keep(bufferList, frameCount: frameCount, time: time, in: ring) }

        let isActive = config.isAnyProcessingActive
        let targetGain: Float = isActive ? config.targetGainLinear : 1.0
        let needsGainRamp = abs(currentGainLinear - targetGain) > 0.0005
        let needsStaticGain = abs(currentGainLinear - 1.0) > 0.0005
        guard isActive || needsGainRamp || needsStaticGain || vocalReducer.isFading else { return }

        let abl = UnsafeMutableAudioBufferListPointer(bufferList)
        guard !abl.isEmpty else { return }

        applyStereoPreEffects(abl: abl, frameCount: frameCount, config: config)
        applyChannelGainAndEQ(
            abl: abl,
            frameCount: frameCount,
            targetGain: targetGain,
            biquadSetup: isActive ? config.biquadSetup : nil
        )
        if isActive {
            if config.crossfeed != .off, abl.count >= 2, let lData = abl[0].mData, let rData = abl[1].mData {
                let stereoFrames = min(frameCount, min(Int(abl[0].mDataByteSize), Int(abl[1].mDataByteSize)) / MemoryLayout<Float>.stride)
                crossfeedFilter.process(left: lData.assumingMemoryBound(to: Float.self), right: rData.assumingMemoryBound(to: Float.self), frames: stereoFrames)
            }
            applySpatialIfNeeded(abl: abl, frameCount: frameCount, config: config)
            applyNightModeIfNeeded(abl: abl, frameCount: frameCount, preset: config.nightMode)
        }
    }

    private func applyStereoPreEffects(abl: UnsafeMutableAudioBufferListPointer, frameCount: Int, config: CompiledTapConfig) {
        let floatStride = MemoryLayout<Float>.stride
        guard abl.count >= 2,
              let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
              let right = abl[1].mData?.assumingMemoryBound(to: Float.self) else { return }
        let frames = min(frameCount, Int(min(abl[0].mDataByteSize, abl[1].mDataByteSize)) / floatStride)
        guard frames > 0 else { return }
        vocalReducer.process(left: left, right: right, frames: frames, isEnabled: config.reducesVocals)
        config.shifter?.process(left: left, right: right, frames: frames, semitones: config.keyShift)
    }

    private func applyChannelGainAndEQ(
        abl: UnsafeMutableAudioBufferListPointer,
        frameCount: Int,
        targetGain: Float,
        biquadSetup: vDSP_biquad_Setup?
    ) {
        let rampAlpha = Float(1.0 - exp(-Double(frameCount) / (sampleRate * 0.035)))
        var endGain = currentGainLinear + (targetGain - currentGainLinear) * rampAlpha
        if abs(endGain - targetGain) < 0.0005 { endGain = targetGain }
        let gainStep = (endGain - currentGainLinear) / Float(frameCount)
        let useRamp = abs(gainStep) > 1e-7
        let floatStride = MemoryLayout<Float>.stride
        let delayBase = delayMem.baseAddress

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
                var gain = endGain
                vDSP_vsmul(samples, 1, &gain, samples, 1, vDSP_Length(safeFrames))
            }

            if let setup = biquadSetup, let delayBase, ch < channels {
                let chDelay = delayBase.advanced(by: ch * Self.delayStride)
                vDSP_biquad(setup, chDelay, samples, 1, samples, 1, vDSP_Length(safeFrames))
            }
        }
        currentGainLinear = endGain
    }

    private func applySpatialIfNeeded(abl: UnsafeMutableAudioBufferListPointer, frameCount: Int, config: CompiledTapConfig) {
        guard config.isSpatialEnabled, config.spatialPreset != .off,
              abl.count >= 2, let lData = abl[0].mData, let rData = abl[1].mData else { return }
        let stereoFrames = min(frameCount, min(Int(abl[0].mDataByteSize), Int(abl[1].mDataByteSize)) / MemoryLayout<Float>.stride)
        guard stereoFrames > 0 else { return }

        let lPtr = lData.assumingMemoryBound(to: Float.self)
        let rPtr = rData.assumingMemoryBound(to: Float.self)
        if config.spatialPreset == .customIR, !config.customIRL.isEmpty, config.customIRL.count == config.customIRR.count {
            applyCustomIR(left: lPtr, right: rPtr, frames: stereoFrames, irL: config.customIRL, irR: config.customIRR)
            return
        }
        let spec: SpatialSpec? = switch config.spatialPreset {
        case .off: nil
        case .studio: SpatialSpec(width: 1.15, wetMix: 0.12, tapMs1: 11, tapMs2: 23)
        case .wideStage: SpatialSpec(width: 1.38, wetMix: 0.18, tapMs1: 16, tapMs2: 34)
        case .concertHall: SpatialSpec(width: 1.28, wetMix: 0.28, tapMs1: 24, tapMs2: 53)
        case .customIR: SpatialSpec(width: 1.2, wetMix: 0.15, tapMs1: 14, tapMs2: 29)
        }
        if let spec { applyAlgorithmicSpatial(left: lPtr, right: rPtr, frames: stereoFrames, spec: spec) }
    }

    private func applyNightModeIfNeeded(abl: UnsafeMutableAudioBufferListPointer, frameCount: Int, preset: NightModePreset) {
        guard preset != .off, let lData = abl[0].mData else { return }
        let floatStride = MemoryLayout<Float>.stride
        let lPtr = lData.assumingMemoryBound(to: Float.self)
        if abl.count >= 2, let rData = abl[1].mData {
            let stereoFrames = min(frameCount, min(Int(abl[0].mDataByteSize), Int(abl[1].mDataByteSize)) / floatStride)
            guard stereoFrames > 0 else { return }
            nightModeDynamics.process(
                left: lPtr, right: rData.assumingMemoryBound(to: Float.self),
                frames: stereoFrames, preset: preset, sampleRate: sampleRate
            )
        } else {
            let monoFrames = min(frameCount, Int(abl[0].mDataByteSize) / floatStride)
            guard monoFrames > 0 else { return }
            nightModeDynamics.process(left: lPtr, right: nil, frames: monoFrames, preset: preset, sampleRate: sampleRate)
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
        spec: SpatialSpec
    ) {
        let cap = reverbDelayL.count
        guard cap > 0, let delL = reverbDelayL.baseAddress, let delR = reverbDelayR.baseAddress else { return }
        let d1 = max(1, min(cap - 1, Int(sampleRate * spec.tapMs1 / 1000.0)))
        let d2 = max(1, min(cap - 1, Int(sampleRate * spec.tapMs2 / 1000.0)))
        let dryMix: Float = 1.0 - spec.wetMix * 0.35
        var wIdx = reverbWriteIdx

        for idx in 0..<frames {
            let lIn = left[idx]
            let rIn = right[idx]
            let mid = 0.5 * (lIn + rIn)
            let side = 0.5 * (lIn - rIn) * spec.width
            let lWide = mid + side
            let rWide = mid - side

            var idx1 = wIdx - d1
            if idx1 < 0 { idx1 += cap }
            var idx2 = wIdx - d2
            if idx2 < 0 { idx2 += cap }

            let reflL = 0.62 * delR[idx1] + 0.38 * delL[idx2]
            let reflR = 0.62 * delL[idx1] + 0.38 * delR[idx2]
            let nextL = lWide + reflL * 0.22
            let nextR = rWide + reflR * 0.22
            delL[wIdx] = abs(nextL) < 1e-20 ? 0.0 : nextL
            delR[wIdx] = abs(nextR) < 1e-20 ? 0.0 : nextR

            wIdx += 1
            if wIdx >= cap { wIdx = 0 }
            left[idx] = max(-0.99, min(0.99, lWide * dryMix + reflL * spec.wetMix))
            right[idx] = max(-0.99, min(0.99, rWide * dryMix + reflR * spec.wetMix))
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
        guard irLen > 0, scratchFrameCapacity > 0,
              let irLBase = irL.baseAddress, let irRBase = irR.baseAddress,
              let scratchL = firScratchL.baseAddress, let scratchR = firScratchR.baseAddress,
              let outL = firOutL.baseAddress, let outR = firOutR.baseAddress else { return }

        let histLen = irLen - 1
        let floatStride = MemoryLayout<Float>.stride
        var dryVar: Float = 0.72
        var wetVar: Float = 0.45
        var lowClip: Float = -0.99
        var highClip: Float = 0.99

        var offset = 0
        while offset < frames {
            let chunk = min(frames - offset, scratchFrameCapacity)
            let srcL = left.advanced(by: offset)
            let srcR = right.advanced(by: offset)

            _ = memcpy(scratchL.advanced(by: histLen), srcL, chunk * floatStride)
            _ = memcpy(scratchR.advanced(by: histLen), srcR, chunk * floatStride)

            vDSP_conv(scratchL, 1, irLBase.advanced(by: irLen - 1), -1, outL, 1, vDSP_Length(chunk), vDSP_Length(irLen))
            vDSP_conv(scratchR, 1, irRBase.advanced(by: irLen - 1), -1, outR, 1, vDSP_Length(chunk), vDSP_Length(irLen))

            if histLen > 0 {
                _ = memmove(scratchL, scratchL.advanced(by: chunk), histLen * floatStride)
                _ = memmove(scratchR, scratchR.advanced(by: chunk), histLen * floatStride)
            }

            vDSP_vsmsma(srcL, 1, &dryVar, outL, 1, &wetVar, srcL, 1, vDSP_Length(chunk))
            vDSP_vclip(srcL, 1, &lowClip, &highClip, srcL, 1, vDSP_Length(chunk))
            vDSP_vsmsma(srcR, 1, &dryVar, outR, 1, &wetVar, srcR, 1, vDSP_Length(chunk))
            vDSP_vclip(srcR, 1, &lowClip, &highClip, srcR, 1, vDSP_Length(chunk))
            offset += chunk
        }
    }
}
