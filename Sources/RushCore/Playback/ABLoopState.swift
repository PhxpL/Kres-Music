import Foundation

public struct ABLoopBookmark: Codable, Equatable, Sendable {
    public let startSeconds: Double
    public let endSeconds: Double
    public var updatedAt: Date

    public init(startSeconds: Double, endSeconds: Double, updatedAt: Date = Date()) {
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
        self.updatedAt = updatedAt
    }
}

/// Pure, testable state machine for A–B practice looping and progressive tempo ramping.
public struct ABLoopConfig: Equatable, Sendable {
    public static let minimumSpanSeconds: Double = 0.4
    public static let supportedStepPercents: [Int] = [0, 5, 10]

    public var startSeconds: Double?
    public var endSeconds: Double?
    public var isEnabled: Bool = false
    /// Percentage to bump playback rate after every `loopsPerStep` loop completions (0 = off).
    public var stepUpPercent: Int = 0
    public var loopsPerStep: Int = 2
    public var targetRate: Float = 1.0
    public private(set) var completedLoops: Int = 0

    public init(
        startSeconds: Double? = nil,
        endSeconds: Double? = nil,
        isEnabled: Bool = false,
        stepUpPercent: Int = 0,
        loopsPerStep: Int = 2,
        targetRate: Float = 1.0,
        completedLoops: Int = 0
    ) {
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
        self.isEnabled = isEnabled
        self.stepUpPercent = stepUpPercent
        self.loopsPerStep = max(1, loopsPerStep)
        self.targetRate = min(max(targetRate, 0.5), 2.0)
        self.completedLoops = max(0, completedLoops)
    }

    public var validRange: ClosedRange<Double>? {
        guard let start = startSeconds, let end = endSeconds,
              start.isFinite, end.isFinite, start >= 0,
              end - start >= Self.minimumSpanSeconds else {
            return nil
        }
        return start...end
    }

    public var isActive: Bool {
        isEnabled && validRange != nil
    }

    public mutating func setStart(_ seconds: Double) {
        guard seconds.isFinite else { return }
        let clamped = max(0, seconds)
        startSeconds = clamped
        if let end = endSeconds, end - clamped < Self.minimumSpanSeconds {
            endSeconds = nil
            isEnabled = false
        }
        completedLoops = 0
    }

    @discardableResult
    public mutating func setEnd(_ seconds: Double) -> Bool {
        guard seconds.isFinite, seconds > 0 else { return false }
        let start = startSeconds ?? 0
        guard seconds - start >= Self.minimumSpanSeconds else { return false }
        if startSeconds == nil {
            startSeconds = 0
        }
        endSeconds = seconds
        isEnabled = true
        completedLoops = 0
        return true
    }

    @discardableResult
    public mutating func setRange(start: Double, end: Double) -> Bool {
        guard start.isFinite, end.isFinite, start >= 0, end - start >= Self.minimumSpanSeconds else {
            return false
        }
        startSeconds = start
        endSeconds = end
        isEnabled = true
        completedLoops = 0
        return true
    }

    public mutating func clear() {
        startSeconds = nil
        endSeconds = nil
        isEnabled = false
        completedLoops = 0
    }

    /// Records one completed A–B pass and returns a stepped-up playback rate if a ramp step was reached.
    public mutating func recordLoopCompletion(currentRate: Float) -> Float? {
        guard isActive else { return nil }
        completedLoops += 1
        guard stepUpPercent > 0 else { return nil }
        let interval = max(1, loopsPerStep)
        guard completedLoops % interval == 0 else { return nil }
        let clampedCurrent = min(max(currentRate, 0.5), 2.0)
        guard clampedCurrent < targetRate - 0.001 else { return nil }
        let delta = Float(stepUpPercent) / 100.0
        let next = min(targetRate, ((clampedCurrent + delta) * 100).rounded() / 100)
        return next > clampedCurrent + 0.001 ? next : nil
    }

    // MARK: - Synced Lyric Anchoring

    /// Computes `[start, end]` seconds for a single synced lyric line.
    public static func lyricLineRange(
        at index: Int,
        in doc: LyricDocument,
        offsetSeconds: Double = 0,
        trackDuration: TimeInterval = 0
    ) -> (start: Double, end: Double)? {
        lyricSpanRange(from: index, to: index, in: doc, offsetSeconds: offsetSeconds, trackDuration: trackDuration)
    }

    /// Computes `[start, end]` seconds spanning from `startIndex` through `endIndex` in synced lyrics.
    public static func lyricSpanRange(
        from startIndex: Int,
        to endIndex: Int,
        in doc: LyricDocument,
        offsetSeconds: Double = 0,
        trackDuration: TimeInterval = 0
    ) -> (start: Double, end: Double)? {
        guard doc.isSynced,
              doc.lines.indices.contains(startIndex),
              doc.lines.indices.contains(endIndex),
              startIndex <= endIndex else {
            return nil
        }
        let first = doc.lines[startIndex]
        let last = doc.lines[endIndex]
        let start = max(0, Double(first.startMs) / 1000.0 - offsetSeconds)
        let rawEndMs: Int
        if last.endMs > last.startMs {
            rawEndMs = last.endMs
        } else if doc.lines.indices.contains(endIndex + 1) {
            rawEndMs = max(last.startMs + 500, doc.lines[endIndex + 1].startMs - 40)
        } else if trackDuration > start + minimumSpanSeconds {
            return (start, min(trackDuration, start + 10.0))
        } else {
            rawEndMs = last.startMs + 4000
        }
        var end = max(0, Double(rawEndMs) / 1000.0 - offsetSeconds)
        if trackDuration > 0 {
            end = min(end, trackDuration)
        }
        guard end - start >= minimumSpanSeconds else { return nil }
        return (start, end)
    }

    /// Returns whether a lyric line overlaps the configured loop range.
    public func containsLine(_ line: LyricLine, offsetSeconds: Double = 0) -> Bool {
        guard let range = validRange else { return false }
        let lineStart = max(0, Double(line.startMs) / 1000.0 - offsetSeconds)
        let lineEnd = line.endMs > line.startMs
            ? max(lineStart + 0.1, Double(line.endMs) / 1000.0 - offsetSeconds)
            : lineStart + 2.0
        return lineEnd > range.lowerBound + 0.05 && lineStart < range.upperBound - 0.05
    }
}

/// Bounded per-track bookmark store so users can restore their A–B loop on returning to a song
/// without hijacking playback automatically.
public final class ABLoopBookmarkStore: @unchecked Sendable {
    public static let shared = ABLoopBookmarkStore()

    private static let defaultsKey = "rush.audio.abLoopBookmarks"
    private static let maxTracks = 64

    private let store: UserDefaults
    private let lock = NSLock()
    private var cache: [String: ABLoopBookmark]

    public init(store: UserDefaults = .standard) {
        self.store = store
        if let data = store.data(forKey: Self.defaultsKey),
           let decoded = try? JSONDecoder().decode([String: ABLoopBookmark].self, from: data) {
            self.cache = decoded
        } else {
            self.cache = [:]
        }
    }

    public func bookmark(for trackId: String) -> ABLoopBookmark? {
        guard !trackId.isEmpty else { return nil }
        return lock.withLock { cache[trackId] }
    }

    public func save(_ bookmark: ABLoopBookmark, for trackId: String) {
        guard !trackId.isEmpty, bookmark.endSeconds - bookmark.startSeconds >= ABLoopConfig.minimumSpanSeconds else { return }
        lock.withLock {
            cache[trackId] = bookmark
            if cache.count > Self.maxTracks {
                let kept = cache.sorted { $0.value.updatedAt > $1.value.updatedAt }.prefix(Self.maxTracks)
                cache = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
            }
            if let data = try? JSONEncoder().encode(cache) {
                store.set(data, forKey: Self.defaultsKey)
            }
        }
    }

    public func remove(for trackId: String) {
        guard !trackId.isEmpty else { return }
        lock.withLock {
            guard cache.removeValue(forKey: trackId) != nil else { return }
            if let data = try? JSONEncoder().encode(cache) {
                store.set(data, forKey: Self.defaultsKey)
            }
        }
    }
}
