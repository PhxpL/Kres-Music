import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import RushCore

@Suite("Lyric cards and clips")
struct LyricSharingTests {
    private func document(synced: Bool = true) -> LyricDocument {
        LyricDocument(source: .lrclib, lines: (0..<8).map { n in
            LyricLine(id: n, startMs: 1000 + n * 4000, endMs: 5000 + n * 4000, text: n == 5 ? "" : "line \(n)",
                      alignment: n == 5 ? .instrumental : .leading)
        }, isSynced: synced)
    }

    @Test("The next or previous line joins the choice, up to four")
    func testGrowing() throws {
        let doc = document()
        var choice = try #require(LyricSnippet(line: 1, in: doc))
        for line in [2, 3, 0] { choice = choice.toggling(line, in: doc) }
        #expect(choice.lines == 0..<4)
        choice = choice.toggling(4, in: doc)
        #expect(choice.lines == 1..<5)
    }

    @Test("A line at the edge leaves, and one elsewhere starts over")
    func testShrinking() throws {
        let doc = document()
        let choice = try #require(LyricSnippet(line: 1, in: doc)).toggling(2, in: doc).toggling(3, in: doc)
        #expect(choice.toggling(1, in: doc).lines == 2..<4)
        #expect(choice.toggling(3, in: doc).lines == 1..<3)
        #expect(choice.toggling(2, in: doc).lines == 2..<3)
        #expect(choice.toggling(7, in: doc).lines == 7..<8)
    }

    @Test("Instrumental breaks cannot be picked")
    func testInstrumental() throws {
        let doc = document()
        #expect(LyricSnippet(line: 5, in: doc) == nil)
        #expect(LyricSnippet(line: 99, in: doc) == nil)
        let choice = try #require(LyricSnippet(line: 4, in: doc))
        #expect(choice.toggling(5, in: doc) == choice)
    }

    @Test("A clip covers the chosen lines, with a moment on each side")
    func testClipTime() throws {
        let doc = document()
        let choice = try #require(LyricSnippet(line: 1, in: doc)).toggling(2, in: doc)
        let clip = try #require(choice.clip(in: doc))
        #expect(clip.lowerBound == 4.6)
        #expect(clip.upperBound == 13.6)
        #expect(try #require(LyricSnippet(line: 0, in: doc)?.clip(in: doc)).lowerBound == 0.6)
    }

    @Test("Untimed lyrics make no clip, and a line held for minutes is cut")
    func testClipLimits() throws {
        #expect(LyricSnippet(line: 1, in: document(synced: false))?.clip(in: document(synced: false)) == nil)
        let long = LyricDocument(source: .lrclib, lines: [LyricLine(id: 0, startMs: 0, endMs: 200_000, text: "ah")])
        let clip = try #require(LyricSnippet(line: 0, in: long)?.clip(in: long))
        #expect(clip.upperBound - clip.lowerBound == LyricSnippet.longestClip)
    }

    @Test("The clip is an upright, silent video of the right size and length")
    @MainActor
    func testVideo() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let size = CGSize(width: 180, height: 320)
        let writer = try SilentVideoWriter(url: url, size: size, framesPerSecond: 10)
        for _ in 0..<15 {
            try await writer.append { context in
                context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
                context.fill(CGRect(origin: .zero, size: size))
                context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
                context.fill(CGRect(x: 0, y: 160, width: 180, height: 160)) // CoreGraphics' upper half
            }
        }
        try await writer.finish()

        let asset = AVURLAsset(url: url)
        #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(try await track.load(.naturalSize) == size)
        #expect(abs(try await asset.load(.duration).seconds - 1.5) < 0.05)

        let frame = try await AVAssetImageGenerator(asset: asset).image(at: .zero).image
        let top = try #require(frame.cropping(to: CGRect(x: 80, y: 20, width: 1, height: 1)))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(top, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(pixel[0] > 180 && pixel[2] < 90)
    }
}
