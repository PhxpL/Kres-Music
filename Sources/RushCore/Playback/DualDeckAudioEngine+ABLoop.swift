import AVFoundation
import Foundation

extension DualDeckAudioEngine {
    // MARK: - Lyric-Anchored A-B Practice Loop

    public func setABLoopStart(_ seconds: Double? = nil) {
        let target = max(0, seconds ?? interpolatedPosition())
        abLoop.setStart(target)
        refreshABLoopObserver()
        saveABLoopBookmarkIfValid()
    }

    @discardableResult
    public func setABLoopEnd(_ seconds: Double? = nil) -> Bool {
        let rawTarget = seconds ?? interpolatedPosition()
        let target = duration > 0 ? min(rawTarget, duration) : rawTarget
        guard abLoop.setEnd(target) else { return false }
        refreshABLoopObserver()
        saveABLoopBookmarkIfValid()
        if let range = abLoop.validRange, position >= range.upperBound || position < range.lowerBound {
            seek(to: range.lowerBound)
        }
        return true
    }

    @discardableResult
    public func setABLoopRange(start: Double, end: Double, seekToStart: Bool = true) -> Bool {
        guard abLoop.setRange(start: start, end: end) else { return false }
        refreshABLoopObserver()
        saveABLoopBookmarkIfValid()
        if seekToStart, let range = abLoop.validRange {
            seek(to: range.lowerBound)
        }
        return true
    }

    public func toggleABLoopEnabled() {
        guard abLoop.validRange != nil else { return }
        abLoop.isEnabled.toggle()
        refreshABLoopObserver()
        if let range = abLoop.validRange, abLoop.isActive,
           position < range.lowerBound || position >= range.upperBound {
            seek(to: range.lowerBound)
        }
    }

    public func clearABLoop(removeSavedBookmark: Bool = false) {
        abLoop.clear()
        removeABLoopObserver()
        if removeSavedBookmark, let id = currentTrack?.id {
            ABLoopBookmarkStore.shared.remove(for: id)
            savedLoopForCurrentTrack = nil
        }
    }

    @discardableResult
    public func restoreSavedABLoop() -> Bool {
        guard let trackId = currentTrack?.id,
              let bookmark = ABLoopBookmarkStore.shared.bookmark(for: trackId) else {
            return false
        }
        let maxBound = duration > 0 ? min(bookmark.endSeconds, duration) : bookmark.endSeconds
        return setABLoopRange(start: bookmark.startSeconds, end: maxBound, seekToStart: true)
    }

    public func setABLoopStepUp(percent: Int, loopsPerStep: Int = 2, targetRate: Float = 1.0) {
        abLoop.stepUpPercent = max(0, min(percent, 25))
        abLoop.loopsPerStep = max(1, loopsPerStep)
        abLoop.targetRate = min(max(targetRate, 0.5), 2.0)
    }

    func saveABLoopBookmarkIfValid() {
        guard let trackId = currentTrack?.id, let range = abLoop.validRange else { return }
        let bookmark = ABLoopBookmark(startSeconds: range.lowerBound, endSeconds: range.upperBound)
        savedLoopForCurrentTrack = bookmark
        ABLoopBookmarkStore.shared.save(bookmark, for: trackId)
    }

    func resetABLoopForTrackChange(to track: Track?) {
        abLoop.clear()
        removeABLoopObserver()
        lastABLoopJumpDate = .distantPast
        savedLoopForCurrentTrack = track.flatMap { ABLoopBookmarkStore.shared.bookmark(for: $0.id) }
    }

    func refreshABLoopObserver() {
        removeABLoopObserver()
        guard abLoop.isActive, let range = abLoop.validRange, activeDeck.currentItem != nil else {
            return
        }
        let boundary = CMTime(seconds: range.upperBound, preferredTimescale: 600)
        abLoopBoundaryObserver = activeDeck.addBoundaryTimeObserver(
            forTimes: [NSValue(time: boundary)],
            queue: .main
        ) { [weak self] in
            MainActor.assumeIsolated {
                self?.triggerABLoopJump()
            }
        }
    }

    func removeABLoopObserver() {
        if let obs = abLoopBoundaryObserver {
            activeDeck.removeTimeObserver(obs)
            abLoopBoundaryObserver = nil
        }
    }

    func enforceABLoopIfNeeded(at seconds: TimeInterval) {
        guard isPlaying, abLoop.isActive, let range = abLoop.validRange else { return }
        if seconds >= range.upperBound {
            triggerABLoopJump()
        }
    }

    func triggerABLoopJump() {
        guard abLoop.isActive, let range = abLoop.validRange else { return }
        let now = Date()
        // Prevent double-firing between the boundary time observer and periodic fallback tick.
        guard now.timeIntervalSince(lastABLoopJumpDate) >= 0.25 else { return }
        lastABLoopJumpDate = now

        if let nextRate = abLoop.recordLoopCompletion(currentRate: playbackRate),
           abs(nextRate - playbackRate) > 0.001 {
            playbackRate = nextRate
        }
        seek(to: range.lowerBound)
        if !isPlaying {
            resume()
        }
    }
}
