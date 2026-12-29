#if os(macOS)
import AppKit
import RushCore
import WebKit

struct PartyStageQueueItemSnapshot: Equatable, Sendable {
    let id: String
    let title: String
    let artist: String
    let artworkURL: String
    let isCurrent: Bool
    let addedBy: String?
}

struct PartyStageKaraokeBroadcastState: Equatable, Sendable {
    let keyShift: Int
    let reducesVocals: Bool
    let scoreEnabled: Bool
    let twoSingers: Bool
    let singerLabel: String
}

struct PartyStageSyncSnapshot: Equatable, Sendable {
    let title: String
    let artist: String
    let artworkURL: String
    let isPlaying: Bool
    let position: Double
    let duration: Double
    let karaokeState: PartyStageKaraokeBroadcastState
    let lyrics: LyricDocument?
    let queue: [PartyStageQueueItemSnapshot]
    let guestCount: Int
    let partyLink: String?
}

struct PartyStageQRCache {
    private var cachedLink: String?
    private var cachedDataURL: String = ""

    mutating func dataURL(for link: String?, pngProvider: (String) -> Data?) -> String {
        guard let link, !link.isEmpty else {
            cachedLink = nil
            cachedDataURL = ""
            return ""
        }
        if cachedLink == link {
            return cachedDataURL
        }
        cachedLink = link
        guard let png = pngProvider(link) else {
            cachedDataURL = ""
            return ""
        }
        cachedDataURL = "data:image/png;base64,\(png.base64EncodedString())"
        return cachedDataURL
    }

    mutating func reset() {
        cachedLink = nil
        cachedDataURL = ""
    }
}

/// Holds the big screen of a party, rendering the exact same unified `WebRemote/tv.html` stage used on Smart TVs.
@MainActor
final class PartyStageWindow: NSObject, NSWindowDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    static let shared = PartyStageWindow()

    private var window: NSWindow?
    private var webView: WKWebView?
    private var syncTimer: Timer?
    private var lastCheerId: UUID?
    private var isWebViewLoaded = false
    private var lastSentSnapshot: PartyStageSyncSnapshot?
    private var lastBroadcastKaraokeState: PartyStageKaraokeBroadcastState?
    private var qrCache = PartyStageQRCache()
    private var cachedLyricsDoc: LyricDocument?
    private var cachedLyricsPayload: [String: Any]?
    private var cachedQueueSnapshot: [PartyStageQueueItemSnapshot]?
    private var cachedQueuePayload: [[String: Any]]?
    private weak var appState: AppState?
    private var leaving: NSWindow?

    func update(appState: AppState) {
        self.appState = appState
        guard appState.isPartyStageOpen else { return close() }
        if let window {
            pushState()
            return window.makeKeyAndOrderFront(nil)
        }

        let home = MainWindow.current?.screen ?? NSScreen.main
        let other = NSScreen.screens.first { $0 != home }
        let place = (other ?? home)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 720)
        let window = NSWindow(
            contentRect: other == nil ? place.insetBy(dx: place.width * 0.08, dy: place.height * 0.08) : place,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.title = String(localized: "Party Karaoke")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.collectionBehavior = [.fullScreenPrimary]
        window.minSize = NSSize(width: 800, height: 450)
        window.backgroundColor = NSColor(RushTheme.baseBackground)
        window.delegate = self

        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "kresHost")
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.setValue(false, forKey: "drawsBackground")
        wv.autoresizingMask = [.width, .height]
        wv.navigationDelegate = self
        window.contentView = wv

        resetSyncCaches()
        isWebViewLoaded = false
        if let data = RemotePage.loadTV(), let html = String(data: data, encoding: .utf8) {
            wv.loadHTMLString(html, baseURL: nil)
        }

        self.webView = wv
        self.window = window
        window.makeKeyAndOrderFront(nil)
        if other != nil { window.toggleFullScreen(nil) }

        startSyncLoop()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        isWebViewLoaded = true
        lastSentSnapshot = nil
        lastBroadcastKaraokeState = nil
        pushState()
    }

    private func startSyncLoop() {
        syncTimer?.invalidate()
        syncTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pushState()
            }
        }
    }

    private func resetSyncCaches() {
        lastSentSnapshot = nil
        lastBroadcastKaraokeState = nil
        lastCheerId = nil
        qrCache.reset()
        cachedLyricsDoc = nil
        cachedLyricsPayload = nil
        cachedQueueSnapshot = nil
        cachedQueuePayload = nil
    }

    private func makeSnapshot(appState: AppState) -> PartyStageSyncSnapshot {
        let engine = appState.engine
        let track = engine.currentTrack
        let singerLabel: String = {
            if let track, let owner = appState.partyOwner(of: track) { return owner }
            if appState.extras.karaokeDuet { return "Singer 1" }
            return ""
        }()

        let queueItems = engine.queue.enumerated().map { idx, item in
            let addedBy = idx >= engine.currentIndex ? appState.partyOwner(of: item) : nil
            return PartyStageQueueItemSnapshot(
                id: item.id,
                title: item.title,
                artist: item.artistDisplay,
                artworkURL: item.mediumArtworkURL?.absoluteString ?? "",
                isCurrent: idx == engine.currentIndex,
                addedBy: addedBy
            )
        }

        let karaoke = PartyStageKaraokeBroadcastState(
            keyShift: engine.dspSettings.keyShift,
            reducesVocals: engine.dspSettings.reducesVocals,
            scoreEnabled: appState.singing.isScoring,
            twoSingers: appState.extras.karaokeDuet,
            singerLabel: singerLabel
        )

        return PartyStageSyncSnapshot(
            title: track?.title ?? "",
            artist: track?.artistDisplay ?? "",
            artworkURL: track?.mediumArtworkURL?.absoluteString ?? "",
            isPlaying: engine.isPlaying,
            position: engine.position,
            duration: engine.duration,
            karaokeState: karaoke,
            lyrics: appState.currentLyrics,
            queue: queueItems,
            guestCount: appState.partyGuests.count,
            partyLink: appState.partyLink
        )
    }

    private func lyricsPayload(for doc: LyricDocument?) -> [String: Any] {
        if let cachedLyricsPayload, cachedLyricsDoc == doc {
            return cachedLyricsPayload
        }
        cachedLyricsDoc = doc
        let payload: [String: Any]
        if let doc {
            payload = [
                "isSynced": doc.isSynced,
                "lines": doc.lines.map { ["time": Double($0.startMs) / 1000.0, "text": $0.text] }
            ]
        } else {
            payload = ["isSynced": false, "lines": []]
        }
        cachedLyricsPayload = payload
        return payload
    }

    private func queuePayload(for items: [PartyStageQueueItemSnapshot]) -> [[String: Any]] {
        if let cachedQueuePayload, cachedQueueSnapshot == items {
            return cachedQueuePayload
        }
        cachedQueueSnapshot = items
        let payload: [[String: Any]] = items.map { item in
            var row: [String: Any] = [
                "id": item.id,
                "title": item.title,
                "artist": item.artist,
                "artworkURL": item.artworkURL,
                "isCurrent": item.isCurrent
            ]
            if let addedBy = item.addedBy {
                row["addedBy"] = addedBy
            }
            return row
        }
        cachedQueuePayload = payload
        return payload
    }

    private func pushState() {
        guard let appState, let webView, isWebViewLoaded else { return }
        let snapshot = makeSnapshot(appState: appState)
        if snapshot != lastSentSnapshot {
            lastSentSnapshot = snapshot
            evaluateHostUpdate(snapshot: snapshot, webView: webView)
            broadcastKaraokeIfNeeded(snapshot.karaokeState)
        }
        pushLatestCheerIfNeeded(appState: appState, webView: webView)
    }

    private func evaluateHostUpdate(snapshot: PartyStageSyncSnapshot, webView: WKWebView) {
        let qrDataURL = qrCache.dataURL(for: snapshot.partyLink) { QRCodeView.pngData(for: $0) }
        let karaoke = snapshot.karaokeState
        let payload: [String: Any] = [
            "state": [
                "title": snapshot.title,
                "artist": snapshot.artist,
                "artworkURL": snapshot.artworkURL,
                "isPlaying": snapshot.isPlaying,
                "position": snapshot.position,
                "duration": snapshot.duration,
                "keyShift": karaoke.keyShift,
                "reducesVocals": karaoke.reducesVocals,
                "scoreEnabled": karaoke.scoreEnabled,
                "twoSingers": karaoke.twoSingers,
                "singerLabel": karaoke.singerLabel
            ],
            "lyrics": lyricsPayload(for: snapshot.lyrics),
            "queue": queuePayload(for: snapshot.queue),
            "partyInfo": [
                "guestCount": snapshot.guestCount,
                "qrDataURL": qrDataURL,
                "hasQR": !qrDataURL.isEmpty,
                "joinLink": snapshot.partyLink ?? ""
            ]
        ]

        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let json = String(data: data, encoding: .utf8) {
            webView.evaluateJavaScript("window.kresHostUpdate && window.kresHostUpdate(\(json));")
        }
    }

    private func broadcastKaraokeIfNeeded(_ karaoke: PartyStageKaraokeBroadcastState) {
        guard karaoke != lastBroadcastKaraokeState else { return }
        lastBroadcastKaraokeState = karaoke
        Task {
            await RemoteControlServer.shared.broadcastPartyTVKaraokeState(
                keyShift: karaoke.keyShift,
                reducesVocals: karaoke.reducesVocals,
                scoreEnabled: karaoke.scoreEnabled,
                twoSingers: karaoke.twoSingers,
                singerLabel: karaoke.singerLabel
            )
        }
    }

    private func pushLatestCheerIfNeeded(appState: AppState, webView: WKWebView) {
        guard let latest = appState.partyCheers.last, latest.id != lastCheerId else { return }
        lastCheerId = latest.id
        let cheerObj: [String: Any] = [
            "cheer": latest.cheer.rawValue,
            "name": latest.name,
            "place": latest.place
        ]
        if let data = try? JSONSerialization.data(withJSONObject: cheerObj),
           let json = String(data: data, encoding: .utf8) {
            webView.evaluateJavaScript("window.kresHostCheer && window.kresHostCheer(\(json));")
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let appState,
              let body = message.body as? [String: Any],
              let action = body["action"] as? String else { return }
        handleHostAction(action, appState: appState)
        pushState()
    }

    private func handleHostAction(_ action: String, appState: AppState) {
        let engine = appState.engine
        switch action {
        case "leave":
            appState.closePartyStage()
        case "playPause":
            engine.togglePlayPause()
        case "next":
            engine.next()
        case "previous":
            engine.previous()
        case "restart":
            engine.seek(to: 0)
        case "keyDown", "keyUp", "toggleVocals":
            handleDSPAction(action, engine: engine)
        case "toggleScore":
            let next = !appState.singing.isScoring
            appState.extras.karaokeScoring = next
            if next {
                Task { await appState.singing.startMicrophone() }
            } else {
                appState.singing.stopMicrophone()
            }
        case "toggleTwoSingers":
            appState.extras.karaokeDuet.toggle()
        default:
            break
        }
    }

    private func handleDSPAction(_ action: String, engine: DualDeckAudioEngine) {
        switch action {
        case "keyDown":
            engine.dspSettings.keyShift = max(engine.dspSettings.keyShift - 1, -AudioDSPSettings.maxKeyShift)
        case "keyUp":
            engine.dspSettings.keyShift = min(engine.dspSettings.keyShift + 1, AudioDSPSettings.maxKeyShift)
        case "toggleVocals":
            engine.dspSettings.reducesVocals.toggle()
        default:
            break
        }
    }

    private func close() {
        syncTimer?.invalidate()
        syncTimer = nil
        isWebViewLoaded = false
        resetSyncCaches()
        webView?.navigationDelegate = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "kresHost")
        webView = nil
        guard let window else { return }
        self.window = nil
        if window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
            leaving = window
        } else {
            window.delegate = nil
            window.contentView = nil
            window.close()
        }
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        guard let leaving, notification.object as? NSWindow === leaving else { return }
        self.leaving = nil
        leaving.delegate = nil
        leaving.contentView = nil
        leaving.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        syncTimer?.invalidate()
        syncTimer = nil
        isWebViewLoaded = false
        resetSyncCaches()
        webView?.navigationDelegate = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "kresHost")
        webView = nil
        window?.contentView = nil
        window = nil
        appState?.closePartyStage()
    }
}
#endif
