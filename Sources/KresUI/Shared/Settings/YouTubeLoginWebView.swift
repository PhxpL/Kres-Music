import RushCore
import SwiftUI
import WebKit

// MARK: - WebKit Capture Model & View

struct WebSessionCapture: Sendable {
    let cookieHeader: String
    let authUser: String?
    let pageId: String?
    let dataSyncId: String?
}

@MainActor
struct YouTubeLoginWebView {
    let reloadToken: UUID
    let captureTrigger: Int
    let onPageReadyChanged: (Bool) -> Void
    let onCapture: (WebSessionCapture) -> Void
    let onCaptureError: (String) -> Void

    private static let loginURL = URL(
        string: "https://accounts.google.com/ServiceLogin?ltmpl=music&service=youtube&passive=true&continue=https%3A%2F%2Fmusic.youtube.com%2F"
    )!

    private static let safariMacUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onPageReadyChanged: onPageReadyChanged,
            onCapture: onCapture,
            onCaptureError: onCaptureError
        )
    }

    func makeWebView(coordinator: Coordinator) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Non-persistent data store isolates each sign-in so adding/re-authenticating
        // an account never logs out or overwrites previously stored Google sessions.
        config.websiteDataStore = .nonPersistent()
        config.websiteDataStore.proxyConfigurations = AppNetwork.shared.proxyConfigurations
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = Self.safariMacUserAgent
        webView.navigationDelegate = coordinator
        webView.uiDelegate = coordinator

        coordinator.attach(to: webView, initialReloadToken: reloadToken)
        webView.load(URLRequest(url: Self.loginURL))
        return webView
    }

    func update(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.onPageReadyChanged = onPageReadyChanged
        coordinator.onCapture = onCapture
        coordinator.onCaptureError = onCaptureError

        if coordinator.lastReloadToken != reloadToken {
            coordinator.lastReloadToken = reloadToken
            coordinator.resetCaptureState()
            webView.load(URLRequest(url: Self.loginURL))
        }

        if coordinator.lastCaptureTrigger != captureTrigger {
            coordinator.lastCaptureTrigger = captureTrigger
            coordinator.attemptCapture(from: webView, userInitiated: true)
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKHTTPCookieStoreObserver {
        var onPageReadyChanged: (Bool) -> Void
        var onCapture: (WebSessionCapture) -> Void
        var onCaptureError: (String) -> Void

        var lastReloadToken = UUID()
        var lastCaptureTrigger = 0

        private weak var webView: WKWebView?
        private var urlObservation: NSKeyValueObservation?
        private var hasCaptured = false
        private var isProbing = false

        private static let ytcfgProbeJS = """
        (function () {
          try {
            if (!window.ytcfg || !window.ytcfg.get) return null;
            var get = function (key) {
              var value = window.ytcfg.get(key);
              return (value === undefined || value === null || value === '') ? null : String(value);
            };
            return {
              loggedIn: Boolean(window.ytcfg.get('LOGGED_IN')),
              pageId: get('DELEGATED_SESSION_ID'),
              dataSyncId: get('DATASYNC_ID'),
              authUser: get('SESSION_INDEX')
            };
          } catch (e) {
            return null;
          }
        })()
        """

        init(
            onPageReadyChanged: @escaping (Bool) -> Void,
            onCapture: @escaping (WebSessionCapture) -> Void,
            onCaptureError: @escaping (String) -> Void
        ) {
            self.onPageReadyChanged = onPageReadyChanged
            self.onCapture = onCapture
            self.onCaptureError = onCaptureError
        }

        func attach(to webView: WKWebView, initialReloadToken: UUID) {
            self.webView = webView
            self.lastReloadToken = initialReloadToken
            webView.configuration.websiteDataStore.httpCookieStore.add(self)
            urlObservation = webView.observe(\.url, options: [.new]) { [weak self] view, _ in
                Task { @MainActor [weak self] in
                    self?.handleURLOrCookieChange(in: view)
                }
            }
        }

        func detach(from webView: WKWebView) {
            urlObservation?.invalidate()
            urlObservation = nil
            webView.configuration.websiteDataStore.httpCookieStore.remove(self)
            webView.navigationDelegate = nil
            webView.uiDelegate = nil
            self.webView = nil
        }

        func resetCaptureState() {
            hasCaptured = false
            isProbing = false
            onPageReadyChanged(false)
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            handleURLOrCookieChange(in: webView)
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            handleURLOrCookieChange(in: webView)
        }

        // MARK: - WKUIDelegate

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }

        // MARK: - WKHTTPCookieStoreObserver

        nonisolated func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
            Task { @MainActor [weak self] in
                guard let self, let webView = self.webView else { return }
                self.handleURLOrCookieChange(in: webView)
            }
        }

        // MARK: - Capture Logic

        private func handleURLOrCookieChange(in webView: WKWebView) {
            let isMusicHost = isYouTubeMusicHost(webView.url)
            onPageReadyChanged(isMusicHost)
            guard isMusicHost else { return }
            attemptCapture(from: webView, userInitiated: false)
        }

        func attemptCapture(from webView: WKWebView, userInitiated: Bool) {
            guard !hasCaptured || userInitiated else { return }
            guard !isProbing else { return }
            guard isYouTubeMusicHost(webView.url) else {
                if userInitiated {
                    onCaptureError(String(localized: "Finish signing in first, then try again."))
                }
                return
            }

            isProbing = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.isProbing = false }

                let cookieStore = webView.configuration.websiteDataStore.httpCookieStore
                let cookies = await cookieStore.allCookies()
                let cookieHeader = YouTubeAuthManager.buildCookieHeader(from: cookies)
                guard YouTubeAuthManager.signingSecret(from: cookieHeader) != nil else {
                    if userInitiated {
                        self.onCaptureError(String(localized: "Finish signing in first, then try again."))
                    }
                    return
                }

                let cookieAuthUser = YouTubeAuthManager.extractAuthUser(from: cookies)
                let queryAuthUser = URLComponents(
                    url: webView.url ?? URL(string: YouTubeAuthManager.musicOrigin)!,
                    resolvingAgainstBaseURL: false
                )?.queryItems?.first(where: { $0.name.lowercased() == "authuser" })?.value

                let result = try? await webView.evaluateJavaScript(Self.ytcfgProbeJS)
                let dict = result as? [String: Any]
                let loggedIn = (dict?["loggedIn"] as? Bool) ?? false

                guard loggedIn || userInitiated else {
                    return
                }

                let pageId = dict?["pageId"] as? String
                let dataSyncId = dict?["dataSyncId"] as? String
                let ytcfgAuthUser = dict?["authUser"] as? String
                let resolvedAuthUser = ytcfgAuthUser ?? queryAuthUser ?? cookieAuthUser

                self.hasCaptured = true
                self.onCapture(
                    WebSessionCapture(
                        cookieHeader: cookieHeader,
                        authUser: resolvedAuthUser,
                        pageId: pageId,
                        dataSyncId: dataSyncId
                    )
                )
            }
        }

        private func isYouTubeMusicHost(_ url: URL?) -> Bool {
            guard let host = url?.host?.lowercased() else { return false }
            return host == "music.youtube.com" || host.hasSuffix(".music.youtube.com")
        }
    }
}

#if os(macOS)
extension YouTubeLoginWebView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView {
        makeWebView(coordinator: context.coordinator)
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        update(nsView, coordinator: context.coordinator)
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        coordinator.detach(from: nsView)
    }
}
#else
extension YouTubeLoginWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        makeWebView(coordinator: context.coordinator)
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        update(uiView, coordinator: context.coordinator)
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.detach(from: uiView)
    }
}
#endif
