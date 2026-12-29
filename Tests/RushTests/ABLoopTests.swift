import Foundation
import Testing
@testable import RushCore

@Suite("Lyric-anchored A-B practice loop")
struct ABLoopTests {
    @Test("ABLoopConfig enforces minimum span and clean start/end transitions")
    func loopBoundsValidation() {
        var loop = ABLoopConfig()
        #expect(!loop.isActive)
        #expect(loop.validRange == nil)

        loop.setStart(12.0)
        #expect(loop.startSeconds == 12.0)
        let rejectedShort = loop.setEnd(12.2) // < 0.4s minimum span
        #expect(!rejectedShort)
        #expect(!loop.isActive)

        let acceptedEnd = loop.setEnd(16.5)
        #expect(acceptedEnd)
        #expect(loop.isActive)
        #expect(loop.validRange == 12.0...16.5)

        // Moving start past end clears invalid end rather than leaving inverted range.
        loop.setStart(16.4)
        #expect(loop.endSeconds == nil)
        #expect(!loop.isActive)
    }

    @Test("Progressive tempo ramp bumps speed every N loops up to targetRate")
    func progressiveTempoRamp() {
        var loop = ABLoopConfig(
            startSeconds: 10,
            endSeconds: 20,
            isEnabled: true,
            stepUpPercent: 5,
            loopsPerStep: 2,
            targetRate: 1.0
        )

        #expect(loop.recordLoopCompletion(currentRate: 0.85) == nil) // #1
        #expect(loop.recordLoopCompletion(currentRate: 0.85) == 0.90) // #2 -> +5%
        #expect(loop.recordLoopCompletion(currentRate: 0.90) == nil) // #3
        #expect(loop.recordLoopCompletion(currentRate: 0.90) == 0.95) // #4 -> +5%
        #expect(loop.recordLoopCompletion(currentRate: 0.95) == nil) // #5
        #expect(loop.recordLoopCompletion(currentRate: 0.95) == 1.00) // #6 -> clamped at targetRate
        #expect(loop.recordLoopCompletion(currentRate: 1.00) == nil) // #7
        #expect(loop.recordLoopCompletion(currentRate: 1.00) == nil) // #8 -> already at target
    }

    @Test("Lyric-line anchoring computes exact line and multi-line ranges with offset")
    func lyricRangeAnchoring() throws {
        let doc = LyricDocument(
            source: .lrclib,
            lines: [
                LyricLine(id: 0, startMs: 10_000, endMs: 14_000, text: "First line"),
                LyricLine(id: 1, startMs: 14_500, endMs: 0, text: "Second line without end"),
                LyricLine(id: 2, startMs: 19_000, endMs: 23_000, text: "Third line")
            ],
            isSynced: true
        )

        let first = try #require(ABLoopConfig.lyricLineRange(at: 0, in: doc, offsetSeconds: 0, trackDuration: 180))
        #expect(abs(first.start - 10.0) < 0.001)
        #expect(abs(first.end - 14.0) < 0.001)

        // Line 1 lacks endMs so it infers from next line's startMs - 40ms.
        let second = try #require(ABLoopConfig.lyricLineRange(at: 1, in: doc, offsetSeconds: 0, trackDuration: 180))
        #expect(abs(second.start - 14.5) < 0.001)
        #expect(abs(second.end - 18.96) < 0.01)

        let span = try #require(ABLoopConfig.lyricSpanRange(from: 0, to: 2, in: doc, offsetSeconds: 0, trackDuration: 180))
        #expect(abs(span.start - 10.0) < 0.001)
        #expect(abs(span.end - 23.0) < 0.001)

        var cfg = ABLoopConfig()
        let setOk = cfg.setRange(start: first.start, end: first.end)
        #expect(setOk)
        #expect(cfg.containsLine(doc.lines[0]))
        #expect(!cfg.containsLine(doc.lines[2]))
    }

    @Test("ABLoopBookmarkStore persists and evicts cleanly")
    func bookmarkStoreRoundTrip() throws {
        let suite = "ABLoopTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = ABLoopBookmarkStore(store: defaults)
        store.save(ABLoopBookmark(startSeconds: 30.5, endSeconds: 45.2), for: "track-1")
        let loaded = try #require(store.bookmark(for: "track-1"))
        #expect(loaded.startSeconds == 30.5)
        #expect(loaded.endSeconds == 45.2)

        store.remove(for: "track-1")
        #expect(store.bookmark(for: "track-1") == nil)
    }
}
