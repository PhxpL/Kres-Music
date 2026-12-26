#if os(macOS)
import AppKit
import RushCore
import WebKit

/// Holds the big screen of a party, rendering the exact same unified `WebRemote/tv.html` stage used on Smart TVs.
@MainActor
final class PartyStageWindow: NSObject, NSWindowDelegate, WKScriptMessageHandler {
    static let shared = PartyStageWindow()

    private var window: NSWindow?
    private var webView: WKWebView?
    private var syncTimer: Timer?
    private var lastCheerId: UUID?
    private weak var appState: AppState?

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
        window.backgroundColor = NSColor(red: 0.07, green: 0.06, blue: 0.05, alpha: 1.0)
        window.delegate = self

        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "kresHost")
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.setValue(false, forKey: "drawsBackground")
        wv.autoresizingMask = [.width, .height]
        window.contentView = wv

        if let data = RemotePage.loadTV(), let html = String(data: data, encoding: .utf8) {
            wv.loadHTMLString(html, baseURL: nil)
        }

        self.webView = wv
        self.window = window
        window.makeKeyAndOrderFront(nil)
        if other != nil { window.toggleFullScreen(nil) }

        startSyncLoop()
    }

    private func startSyncLoop() {
        syncTimer?.invalidate()
        syncTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pushState()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.pushState()
        }
    }

    private func pushState() {
        guard let appState, let webView else { return }
        let engine = appState.engine
        let track = engine.currentTrack
        let singerLabel: String = {
            if let track, let owner = appState.partyOwner(of: track) { return owner }
            if appState.pro.karaokeDuet { return "Singer 1" }
            return ""
        }()

        let qrDataURL: String = {
            guard let link = appState.partyLink, let png = QRCodeView.pngData(for: link) else { return "" }
            return "data:image/png;base64,\(png.base64EncodedString())"
        }()

        let lyricsObj: [String: Any] = {
            guard let doc = appState.currentLyrics else {
                return ["isSynced": false, "lines": []]
            }
            return [
                "isSynced": doc.isSynced,
                "lines": doc.lines.map { ["time": Double($0.startMs) / 1000.0, "text": $0.text] }
            ]
        }()

        let queueArray: [[String: Any]] = engine.queue.enumerated().map { idx, t in
            var row: [String: Any] = [
                "id": t.id,
                "title": t.title,
                "artist": t.artistDisplay,
                "artworkURL": t.mediumArtworkURL?.absoluteString ?? "",
                "isCurrent": idx == engine.currentIndex
            ]
            if idx >= engine.currentIndex, let owner = appState.partyOwner(of: t) {
                row["addedBy"] = owner
            }
            return row
        }

        let payload: [String: Any] = [
            "state": [
                "title": track?.title ?? "",
                "artist": track?.artistDisplay ?? "",
                "artworkURL": track?.mediumArtworkURL?.absoluteString ?? "",
                "isPlaying": engine.isPlaying,
                "position": engine.position,
                "duration": engine.duration,
                "keyShift": engine.dspSettings.keyShift,
                "reducesVocals": engine.dspSettings.reducesVocals,
                "scoreEnabled": appState.singing.isScoring,
                "twoSingers": appState.pro.karaokeDuet,
                "singerLabel": singerLabel
            ],
            "lyrics": lyricsObj,
            "queue": queueArray,
            "partyInfo": [
                "guestCount": appState.partyGuests.count,
                "qrDataURL": qrDataURL,
                "hasQR": !qrDataURL.isEmpty,
                "joinLink": appState.partyLink ?? ""
            ]
        ]

        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let json = String(data: data, encoding: .utf8) {
            webView.evaluateJavaScript("window.kresHostUpdate && window.kresHostUpdate(\(json));")
        }

        // Push latest cheer if new
        if let latest = appState.partyCheers.last, latest.id != lastCheerId {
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

        // Also keep any Smart TV browsers in sync with karaoke controls
        Task {
            await RemoteControlServer.shared.broadcastPartyTVKaraokeState(
                keyShift: engine.dspSettings.keyShift,
                reducesVocals: engine.dspSettings.reducesVocals,
                scoreEnabled: appState.singing.isScoring,
                twoSingers: appState.pro.karaokeDuet,
                singerLabel: singerLabel
            )
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let appState,
              let body = message.body as? [String: Any],
              let action = body["action"] as? String else { return }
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
        case "keyDown":
            engine.dspSettings.keyShift = max(engine.dspSettings.keyShift - 1, -AudioDSPSettings.maxKeyShift)
        case "keyUp":
            engine.dspSettings.keyShift = min(engine.dspSettings.keyShift + 1, AudioDSPSettings.maxKeyShift)
        case "toggleVocals":
            engine.dspSettings.reducesVocals.toggle()
        case "toggleScore":
            let next = !appState.singing.isScoring
            appState.pro.karaokeScoring = next
            if next {
                Task { await appState.singing.startMicrophone() }
            } else {
                appState.singing.stopMicrophone()
            }
        case "toggleTwoSingers":
            appState.pro.karaokeDuet.toggle()
        default:
            break
        }
        pushState()
    }

    private func close() {
        syncTimer?.invalidate()
        syncTimer = nil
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

    private var leaving: NSWindow?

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
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "kresHost")
        webView = nil
        window?.contentView = nil
        window = nil
        appState?.closePartyStage()
    }
}
#endif
