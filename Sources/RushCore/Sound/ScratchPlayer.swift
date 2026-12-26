import AVFoundation
import Synchronization

/// Plays a `ScratchVoice` while a hand is on the record.
@MainActor
final class ScratchPlayer {
    /// Shared with the audio thread: the hand writes, the sound reads.
    private final class Hand: @unchecked Sendable {
        let target: Atomic<UInt64>
        /// Used by the audio thread only.
        var voice: ScratchVoice

        init(voice: ScratchVoice, target: TimeInterval) {
            self.voice = voice
            self.target = Atomic(target.bitPattern)
        }
    }

    private let engine = AVAudioEngine()
    private let hand: Hand

    init?(clip: SoundClip, at time: TimeInterval, sampleRate: Double, volume: Float) {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return nil }
        hand = Hand(voice: ScratchVoice(clip: clip, at: time, sampleRate: sampleRate), target: time)
        let node = Self.makeNode(hand: hand, format: format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = volume
        do {
            try engine.start()
        } catch {
            return nil
        }
    }

    func move(to time: TimeInterval) {
        hand.target.store(time.bitPattern, ordering: .relaxed)
    }

    func stop() { engine.stop() }

    /// Outside the main actor, since the block runs on the audio thread.
    private nonisolated static func makeNode(hand: Hand, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frameCount, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard buffers.count >= 2,
                  let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let target = Double(bitPattern: hand.target.load(ordering: .relaxed))
            hand.voice.render(left: left, right: right, frames: Int(frameCount), target: target)
            return noErr
        }
    }
}
