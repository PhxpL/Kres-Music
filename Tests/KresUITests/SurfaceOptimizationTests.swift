import Foundation
import JavaScriptCore
import RushCore
import Testing
@testable import KresUI

@Suite("Mac surfaces, PartyStage, and WebRemote optimizations")
struct SurfaceOptimizationTests {
    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // KresUITests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    @Test("PartyStageSyncSnapshot detects idle ticks vs state changes")
    func partyStageSnapshotDirtyChecking() {
        let karaoke = PartyStageKaraokeBroadcastState(
            keyShift: 0,
            reducesVocals: true,
            scoreEnabled: false,
            twoSingers: false,
            singerLabel: ""
        )
        let queueItem = PartyStageQueueItemSnapshot(
            id: "track-1",
            title: "Song A",
            artist: "Artist A",
            artworkURL: "https://example.com/art.jpg",
            isCurrent: true,
            addedBy: "Alex"
        )
        let lyrics = LyricDocument(
            source: .lrclib,
            lines: [LyricLine(id: 0, startMs: 1000, endMs: 4000, text: "Hello world")],
            isSynced: true
        )

        let baseline = PartyStageSyncSnapshot(
            title: "Song A",
            artist: "Artist A",
            artworkURL: "https://example.com/art.jpg",
            isPlaying: false,
            position: 12.5,
            duration: 180.0,
            karaokeState: karaoke,
            lyrics: lyrics,
            queue: [queueItem],
            guestCount: 2,
            partyLink: "http://192.168.1.10:26369/#party=1234"
        )

        let identicalIdleTick = baseline
        #expect(baseline == identicalIdleTick)

        let movedPosition = PartyStageSyncSnapshot(
            title: baseline.title,
            artist: baseline.artist,
            artworkURL: baseline.artworkURL,
            isPlaying: true,
            position: 13.0,
            duration: baseline.duration,
            karaokeState: baseline.karaokeState,
            lyrics: baseline.lyrics,
            queue: baseline.queue,
            guestCount: baseline.guestCount,
            partyLink: baseline.partyLink
        )
        #expect(baseline != movedPosition)
        #expect(baseline.karaokeState == movedPosition.karaokeState)
    }

    @Test("PartyStageKaraokeBroadcastState ignores playback position and detects karaoke control changes")
    func partyStageKaraokeBroadcastStateEquality() {
        let base = PartyStageKaraokeBroadcastState(
            keyShift: 0,
            reducesVocals: true,
            scoreEnabled: false,
            twoSingers: false,
            singerLabel: ""
        )
        let same = PartyStageKaraokeBroadcastState(
            keyShift: 0,
            reducesVocals: true,
            scoreEnabled: false,
            twoSingers: false,
            singerLabel: ""
        )
        let shiftedKey = PartyStageKaraokeBroadcastState(
            keyShift: 2,
            reducesVocals: true,
            scoreEnabled: false,
            twoSingers: false,
            singerLabel: ""
        )
        #expect(base == same)
        #expect(base != shiftedKey)
    }

    @Test("PartyStageQRCache encodes once per unique link and resets cleanly")
    func partyStageQRCacheHitsAndInvalidation() {
        var cache = PartyStageQRCache()
        var encodeCount = 0
        let provider: (String) -> Data? = { link in
            encodeCount += 1
            return Data(link.utf8)
        }

        #expect(cache.dataURL(for: nil, pngProvider: provider) == "")
        #expect(cache.dataURL(for: "", pngProvider: provider) == "")
        #expect(encodeCount == 0)

        let linkA = "http://192.168.1.10:26369/#party=ABCD"
        let first = cache.dataURL(for: linkA, pngProvider: provider)
        let second = cache.dataURL(for: linkA, pngProvider: provider)
        let third = cache.dataURL(for: linkA, pngProvider: provider)

        #expect(first == "data:image/png;base64,\(Data(linkA.utf8).base64EncodedString())")
        #expect(second == first)
        #expect(third == first)
        #expect(encodeCount == 1)

        let linkB = "http://192.168.1.10:26369/#party=WXYZ"
        let updated = cache.dataURL(for: linkB, pngProvider: provider)
        #expect(updated != first)
        #expect(encodeCount == 2)

        cache.reset()
        _ = cache.dataURL(for: linkB, pngProvider: provider)
        #expect(encodeCount == 3)
    }

    @Test("WebRemote index.html implements O(1) lyric highlighting, aria-pressed sync, and live regions")
    func webRemoteIndexOptimizationsAndA11y() throws {
        let indexURL = Self.repoRoot.appendingPathComponent("WebRemote/index.html")
        let html = try String(contentsOf: indexURL, encoding: .utf8)

        // O(1) lyric active class tracking
        #expect(html.contains("let lastActiveLyricIdx = -1;"))
        #expect(html.contains("if (activeIdx === lastActiveLyricIdx) return;"))
        #expect(html.contains("lastActiveLyricIdx = activeIdx;"))

        // Toggle button aria-pressed synchronization in markup & renderState
        #expect(html.contains("id=\"likeBtn\" title=\"Like\" aria-label=\"Like\" aria-pressed=\"false\""))
        #expect(html.contains("id=\"shuffleBtn\" title=\"Shuffle\" aria-label=\"Shuffle\" aria-pressed=\"false\""))
        #expect(html.contains("id=\"repeatBtn\" title=\"Repeat\" aria-label=\"Repeat\" aria-pressed=\"false\""))
        #expect(html.contains("$('likeBtn').setAttribute('aria-pressed', String(isLiked))"))
        #expect(html.contains("$('shuffleBtn').setAttribute('aria-pressed', String(isShuffle))"))
        #expect(html.contains("$('repeatBtn').setAttribute('aria-pressed', String(isRepeat))"))

        // Live-region semantics on statusText & pairHint
        #expect(html.contains("id=\"statusText\" role=\"status\" aria-live=\"polite\""))
        #expect(html.contains("id=\"pairHint\" role=\"status\" aria-live=\"polite\""))

        // Security: URL cleanup for party/pair tokens remains intact
        #expect(html.contains("history.replaceState(null, '', location.pathname)"))
    }

    @Test("WebRemote tv.html guards lyrics DOM rebuilds and host QR src reassignment")
    func webRemoteTVOptimizations() throws {
        let tvURL = Self.repoRoot.appendingPathComponent("WebRemote/tv.html")
        let html = try String(contentsOf: tvURL, encoding: .utf8)

        // Host QR branch avoids reassigning identical data URLs every tick
        #expect(html.contains("if (info.qrDataURL !== lastQRVersion)"))
        #expect(html.contains("lastQRVersion = info.qrDataURL;"))

        // Lyrics window skips redundant DOM rebuilds when track & active index are unchanged
        #expect(html.contains("renderLyricsWindow(false);"))
        #expect(html.contains("let lastRenderedLyricsKey = \"\";"))
        #expect(html.contains("if (activeIdx === lastActiveIndex && lyricsKey === lastRenderedLyricsKey && !force) return;"))
        #expect(html.contains("if (!sameLyrics)"))

        // Security: TV token storage remains intact
        #expect(html.contains("sessionStorage.setItem(\"kresmusic_tv_token\""))
    }

    @Test("WebRemote tv.html updates lyrics DOM when middle lines change despite matching title, count, and first/last lines")
    func webRemoteTVUpdatesMiddleLyricChanges() throws {
        let tvURL = Self.repoRoot.appendingPathComponent("WebRemote/tv.html")
        let html = try String(contentsOf: tvURL, encoding: .utf8)
        let startRange = try #require(html.range(of: "<script>", options: .backwards))
        let endRange = try #require(html.range(of: "</script>", options: .backwards))
        let script = String(html[startRange.upperBound..<endRange.lowerBound])

        let context = try #require(JSContext())
        var jsError: String?
        context.exceptionHandler = { _, exception in
            jsError = exception?.toString()
        }

        context.evaluateScript(Self.tvDOMHarnessScript)
        #expect(jsError == nil)
        context.evaluateScript(script)
        #expect(jsError == nil)

        let probe = """
        window.kresHostUpdate({
          state: { title: "Same Title", artist: "Artist 1", artworkURL: "", isPlaying: false, position: 0, duration: 120 },
          lyrics: {
            isSynced: false,
            lines: [
              { time: 0, text: "Intro" },
              { time: 0, text: "Original Middle Line" },
              { time: 0, text: "Outro" }
            ]
          },
          queue: [],
          partyInfo: { guestCount: 0, qrDataURL: "", hasQR: false, joinLink: "" }
        });
        window.kresHostUpdate({
          state: { title: "Same Title", artist: "Artist 2", artworkURL: "", isPlaying: false, position: 0, duration: 120 },
          lyrics: {
            isSynced: false,
            lines: [
              { time: 0, text: "Intro" },
              { time: 0, text: "Updated Middle Line" },
              { time: 0, text: "Outro" }
            ]
          },
          queue: [],
          partyInfo: { guestCount: 0, qrDataURL: "", hasQR: false, joinLink: "" }
        });
        document.getElementById("lyricsWindow").children.map(c => c.textContent);
        """
        let lines = context.evaluateScript(probe)?.toArray() as? [String] ?? []
        #expect(jsError == nil)
        #expect(lines == ["Intro", "Updated Middle Line", "Outro"])
    }

    private static let tvDOMHarnessScript = """
    const registry = {};
    function makeEl(id) {
      const classes = new Set();
      const attrs = {};
      const children = [];
      let _src = "";
      let _text = "";
      return {
        id, style: {}, children,
        get childElementCount() { return children.length; },
        get firstElementChild() { return children[0] || null; },
        get textContent() { return children.length ? children.map(c => c.textContent).join("") : _text; },
        set textContent(v) { _text = String(v); children.length = 0; },
        get src() { return _src; },
        set src(v) { _src = String(v); },
        setAttribute(k, v) { attrs[k] = String(v); },
        getAttribute(k) { return attrs[k] ?? null; },
        removeAttribute(k) { delete attrs[k]; },
        addEventListener() {},
        appendChild(c) { children.push(c); return c; },
        removeChild(c) { const i = children.indexOf(c); if (i >= 0) children.splice(i, 1); },
        remove() {},
        replaceChildren(...nodes) {
          children.length = 0;
          for (const n of nodes) {
            if (n && n._frag) n.children.forEach(c => children.push(c));
            else if (n) children.push(n);
          }
        },
        classList: {
          add(c) { classes.add(c); },
          remove(c) { classes.delete(c); },
          contains(c) { return classes.has(c); },
          toggle(c, f) {
            const on = f === undefined ? !classes.has(c) : f;
            if (on) { classes.add(c); return true; }
            classes.delete(c); return false;
          }
        }
      };
    }
    class MockURLSearchParams {
      constructor(raw) {
        this._m = {};
        for (const p of String(raw || "").replace(/^[?#]/, "").split("&").filter(Boolean)) {
          const i = p.indexOf("=");
          const k = decodeURIComponent(i >= 0 ? p.slice(0, i) : p);
          const v = decodeURIComponent(i >= 0 ? p.slice(i + 1) : "");
          this._m[k] = v;
        }
      }
      get(k) { return Object.prototype.hasOwnProperty.call(this._m, k) ? this._m[k] : null; }
    }
    class MockURL {
      constructor(raw) {
        const m = String(raw).match(/^(https?:)\\/\\/([^/?#]+)/i);
        if (!m) throw new Error("bad");
        this.protocol = m[1].toLowerCase();
        this.host = m[2];
        this.href = String(raw);
      }
    }
    var URL = MockURL;
    var URLSearchParams = MockURLSearchParams;
    var window = {
      webkit: { messageHandlers: { kresHost: { postMessage() {} } } },
      location: { protocol: "http:", host: "127.0.0.1", search: "", hash: "" },
      URL, URLSearchParams, setTimeout() { return 1; }, clearTimeout() {}, setInterval() { return 1; }
    };
    var location = window.location;
    var localStorage = { getItem() { return null; }, setItem() {} };
    var sessionStorage = { getItem() { return null; }, setItem() {} };
    var document = {
      getElementById(id) { return registry[id] || (registry[id] = makeEl(id)); },
      createElement(tag) { const e = makeEl(""); e.tagName = tag; return e; },
      createElementNS(ns, tag) { return this.createElement(tag); },
      createDocumentFragment() {
        return { _frag: true, children: [], appendChild(c) { this.children.push(c); } };
      },
      addEventListener() {}
    };
    var setTimeout = window.setTimeout;
    var clearTimeout = window.clearTimeout;
    var setInterval = window.setInterval;
    """
}
