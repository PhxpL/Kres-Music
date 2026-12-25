import Foundation
import RushCore

/// The one place that listens to the song for everything that moves with it. The sound is read at the
/// moment that is heard, since the player works ahead of the speakers.
@MainActor
final class MusicPulse {
    static let shared = MusicPulse()

    private let engine = DualDeckAudioEngine.shared
    private var listeners: Set<UUID> = []
    private var analyzer: SoundAnalyzer?
    private var sampleRate = 0.0
    private var lastPass = Date.distantPast
    private var samples = [Float](repeating: 0, count: SoundAnalyzer.windowSize)

    /// Keeps the song's sound within reach until `stop` with the same id.
    func start(_ id: UUID) {
        listeners.insert(id)
        if !engine.dspSettings.keepsSound { engine.dspSettings.keepsSound = true }
    }

    func stop(_ id: UUID) {
        guard listeners.remove(id) != nil, listeners.isEmpty else { return }
        engine.dspSettings.keepsSound = false
        analyzer = nil
    }

    /// Asked as often as something is drawn; two views in the same frame share one pass.
    func moment(at now: Date = Date()) -> SoundMoment {
        let elapsed = now.timeIntervalSince(lastPass)
        guard elapsed > 0.006 else { return analyzer?.moment ?? .silence }
        lastPass = now
        guard engine.isPlaying, let rate = hear(at: now) else {
            analyzer?.rest(elapsed: elapsed)
            return analyzer?.moment ?? .silence
        }
        if analyzer == nil || sampleRate != rate {
            analyzer = SoundAnalyzer(sampleRate: rate)
            sampleRate = rate
        }
        analyzer?.analyze(samples, elapsed: elapsed)
        return analyzer?.moment ?? .silence
    }

    /// The sample rate, once `samples` holds what is heard now.
    private func hear(at now: Date) -> Double? {
        let position = engine.interpolatedPosition(at: now)
        for ring in AudioDSPProcessor.shared.soundRings() where ring.read(endingAt: position, into: &samples) {
            return ring.sampleRate
        }
        return nil
    }
}
