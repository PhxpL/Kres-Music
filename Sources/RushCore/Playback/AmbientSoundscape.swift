import AVFoundation
import Foundation
import Observation
import os

public enum AmbientSoundMode: String, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case brownNoise = "Brown"
    case pinkNoise = "Pink"
    case rain = "Rain"
    case vinyl = "Vinyl"

    public var id: String { rawValue }
}

/// Lock-free, zero-allocation procedural DSP sample generator for ambient layers.
public struct AmbientDSPGenerator: Sendable {
    private var seed: UInt64 = 0x9E3779B97F4A7C15
    private var brownState: Float = 0
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0
    private var rainLP: Float = 0
    private var vinylHP: Float = 0
    private var vinylPrev: Float = 0

    public init(seed: UInt64 = 0x9E3779B97F4A7C15) {
        self.seed = seed == 0 ? 1 : seed
    }

    @inline(__always)
    private mutating func nextWhite() -> Float {
        seed ^= seed << 13
        seed ^= seed >> 7
        seed ^= seed << 17
        let unit = Float(seed >> 40) / Float(1 << 24)
        return unit * 2.0 - 1.0
    }

    public mutating func nextSample(mode: AmbientSoundMode) -> Float {
        let w = nextWhite()
        let out: Float
        switch mode {
        case .off:
            return 0
        case .brownNoise:
            brownState = (brownState + 0.02 * w) / 1.02
            out = brownState * 3.2
        case .pinkNoise:
            b0 = 0.99765 * b0 + w * 0.0990460
            b1 = 0.96300 * b1 + w * 0.2965164
            b2 = 0.57000 * b2 + w * 1.0526913
            out = (b0 + b1 + b2 + w * 0.1848) * 0.18
        case .rain:
            b0 = 0.99765 * b0 + w * 0.0990460
            let pink = b0 + w * 0.18
            rainLP += 0.16 * (pink - rainLP)
            out = rainLP * 0.95
        case .vinyl:
            let crackle: Float = abs(w) > 0.997 ? w * 0.65 : 0
            brownState = (brownState + 0.015 * w) / 1.015
            let hiss = w * 0.02
            vinylHP = 0.96 * (vinylHP + hiss - vinylPrev)
            vinylPrev = hiss
            out = brownState * 0.55 + vinylHP + crackle
        }
        return min(max(out, -1.0), 1.0)
    }
}

/// Real-time procedural ambient soundscape player (zero bundled audio assets).
@MainActor
@Observable
public final class AmbientSoundscapeEngine {
    public static let shared = AmbientSoundscapeEngine()

    public var mode: AmbientSoundMode = .off {
        didSet { syncState() }
    }
    public var volume: Float = 0.25 {
        didSet {
            let clamped = min(max(volume, 0), 1)
            if clamped != volume { volume = clamped; return }
            syncState()
        }
    }
    /// Extra output gain applied during the sleep-timer fade-out; keeps `volume` untouched.
    public var sleepFadeGain: Float = 1.0 {
        didSet {
            let clamped = sleepFadeGain.isFinite ? min(max(sleepFadeGain, 0), 1) : 1.0
            if clamped != sleepFadeGain { sleepFadeGain = clamped; return }
            syncState()
        }
    }

    private struct ControlState: Sendable {
        var mode: AmbientSoundMode = .off
        var volume: Float = 0.25
        var sleepFadeGain: Float = 1.0
    }

    private final class RenderScratch: @unchecked Sendable {
        var mode: AmbientSoundMode = .off
        var volume: Float = 0.25
        var sleepFadeGain: Float = 1.0
        var left = AmbientDSPGenerator(seed: 0xA5A5_1234_5678_9ABC)
        var right = AmbientDSPGenerator(seed: 0x5A5A_9876_5432_1DEF)
    }

    @ObservationIgnored private let controlLock = OSAllocatedUnfairLock(initialState: ControlState())
    @ObservationIgnored private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var sourceNode: AVAudioSourceNode?

    public init() {}

    public func stop() {
        sleepFadeGain = 1.0
        mode = .off
    }

    private func syncState() {
        let currentMode = mode
        let currentVolume = volume
        let currentFade = sleepFadeGain
        controlLock.withLock {
            $0.mode = currentMode
            $0.volume = currentVolume
            $0.sleepFadeGain = currentFade
        }
        if currentMode == .off {
            audioEngine?.pause()
        } else {
            ensureRunning()
        }
    }

    private func ensureRunning() {
        if audioEngine == nil {
            let engine = AVAudioEngine()
            let format = engine.outputNode.inputFormat(forBus: 0)
            let sampleRate = format.sampleRate > 0 ? format.sampleRate : 44_100
            guard let monoOrStereo = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
            let lock = controlLock
            let scratch = RenderScratch()
            let node = AVAudioSourceNode(format: monoOrStereo) { _, _, frameCount, audioBufferList -> OSStatus in
                let bufferList = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard bufferList.count >= 2,
                      let leftChannel = bufferList[0].mData?.assumingMemoryBound(to: Float.self),
                      let rightChannel = bufferList[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }
                if let latest = lock.withLockIfAvailable({ $0 }) {
                    scratch.mode = latest.mode
                    scratch.volume = latest.volume
                    scratch.sleepFadeGain = latest.sleepFadeGain
                }
                let mode = scratch.mode
                let gain = scratch.volume * scratch.sleepFadeGain * 0.25
                for i in 0..<Int(frameCount) {
                    leftChannel[i] = scratch.left.nextSample(mode: mode) * gain
                    rightChannel[i] = scratch.right.nextSample(mode: mode) * gain
                }
                return noErr
            }
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: monoOrStereo)
            audioEngine = engine
            sourceNode = node
        }
        guard let engine = audioEngine, !engine.isRunning else { return }
        try? engine.start()
    }
}
