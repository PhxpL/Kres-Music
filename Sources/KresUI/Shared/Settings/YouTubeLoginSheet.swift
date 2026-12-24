import RushCore
import SwiftUI
import WebKit

struct YouTubeLoginSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    enum LoginMode: String, CaseIterable, Identifiable {
        case web = "Google Sign-In"
        case manualCookie = "Paste Cookie"
        var id: String { rawValue }
    }

    let onSignedIn: ((YouTubeAccountInfo) -> Void)?

    @State private var mode: LoginMode = .web
    @State private var statusText = String(localized: "Sign in to sync your library and brand channels.")
    @State private var errorMessage: String?
    @State private var isVerifying = false
    @State private var canManualCapture = false
    @State private var reloadTrigger = UUID()
    @State private var captureTrigger = 0

    // Manual cookie import state
    @State private var pastedCookie = ""
    @State private var manualAuthUser = ""
    @FocusState private var isTypingCookie: Bool
    @FocusState private var isTypingAuthUser: Bool

    // Optional channel picker when the account has multiple channels (Personal + Brand)
    @State private var pendingAccount: YouTubeAccountInfo?
    @State private var attempt = SignInAttempt()

    /// Outlives the sheet, so a sign-in that finishes after it closed can still be undone.
    @MainActor
    private final class SignInAttempt {
        var isClosed = false
        var undo: YouTubeAuthManager.Checkpoint?
    }

    init(onSignedIn: ((YouTubeAccountInfo) -> Void)? = nil) {
        self.onSignedIn = onSignedIn
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()
                .overlay(Color.white.opacity(0.12))

            if let account = pendingAccount {
                channelSelectionView(for: account)
            } else {
                contentBody
            }
        }
        .background(Color(red: 11 / 255, green: 11 / 255, blue: 13 / 255))
        .sheetSize(minWidth: 540, minHeight: 640)
        .onDisappear {
            attempt.isClosed = true
            // Closed at "Choose Channel": the account is already stored, so take it out again.
            guard let undo = attempt.undo else { return }
            attempt.undo = nil
            Task { await YouTubeAuthManager.shared.restore(undo) }
        }
    }

    private var headerBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pendingAccount == nil ? "Sign in to YouTube Music" : "Choose Channel")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                if isVerifying {
                    ProgressView()
                        .controlSize(.small)
                }

                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.rush)
            }

            if pendingAccount == nil {
                HStack(spacing: 8) {
                    Picker("Sign-In Method", selection: $mode) {
                        ForEach(LoginMode.allCases) { item in
                            Text(LocalizedStringKey(item.rawValue)).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 280)

                    Spacer()

                    if mode == .web {
                        if canManualCapture && !isVerifying {
                            Button("Complete Sign-In") {
                                captureTrigger += 1
                            }
                            .buttonStyle(.rushProminent)
                            .controlSize(.small)
                        }

                        Button {
                            errorMessage = nil
                            reloadTrigger = UUID()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.rushIcon)
                        .controlSize(.small)
                        .help("Refresh")
                    }
                }
            }

            if let errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.18), in: .rect(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.red.opacity(0.35), lineWidth: 0.5)
                )
            }
        }
        .padding(16)
        .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255))
    }

    @ViewBuilder
    private var contentBody: some View {
        // Keep the web view mounted so switching to "Paste Cookie" and back doesn't reload Google Sign-In.
        ZStack {
            YouTubeLoginWebView(
                reloadToken: reloadTrigger,
                captureTrigger: captureTrigger,
                onPageReadyChanged: { ready in
                    canManualCapture = ready
                    if ready && !isVerifying {
                        statusText = String(localized: "Finishing sign-in…")
                    }
                },
                onCapture: { capture in
                    Task {
                        await handleCapturedWebSession(capture)
                    }
                },
                onCaptureError: { message in
                    errorMessage = message
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(mode == .web ? 1 : 0)
            .allowsHitTesting(mode == .web)
            .accessibilityHidden(mode != .web)

            if mode == .manualCookie {
                // The keyboard takes half of a phone, so there the form scrolls under the header.
                if SystemDevice.isTouch {
                    ScrollView { manualCookieImportView }
                        .scrollDismissesKeyboard(.interactively)
                        .background(Color(red: 11 / 255, green: 11 / 255, blue: 13 / 255))
                } else {
                    manualCookieImportView
                        .background(Color(red: 11 / 255, green: 11 / 255, blue: 13 / 255))
                }
            }
        }
    }

    private var manualCookieImportView: some View {
        let trimmed = pastedCookie.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasSigningCookie = YouTubeAuthManager.signingSecret(from: trimmed) != nil

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Sign In with a Cookie")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                // A phone or tablet browser has no developer tools.
                Text(SystemDevice.isTouch
                    ? "On a computer, open music.youtube.com while signed in, copy the Cookie header from the developer tools, then paste it below."
                    : "Open music.youtube.com in your browser while signed in, copy the Cookie header from the developer tools and paste it below.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Cookie Header")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !trimmed.isEmpty {
                        Label(
                            hasSigningCookie ? "Signing cookie detected" : "Missing SAPISID / __Secure-3PAPISID",
                            systemImage: hasSigningCookie ? "checkmark.circle.fill" : "xmark.circle.fill"
                        )
                        .font(.caption2)
                        .foregroundStyle(hasSigningCookie ? .green : .orange)
                    }
                    // Return starts a new line here, so the keyboard needs its own way out.
                    if SystemDevice.isTouch && isTypingCookie {
                        Button("Done") { isTypingCookie = false }
                            .buttonStyle(.rush)
                            .controlSize(.small)
                    }
                    Button("Paste") {
                        if let clip = Clipboard.text {
                            pastedCookie = clip
                            errorMessage = nil
                        }
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                }

                TextEditor(text: $pastedCookie)
                    .focused($isTypingCookie)
                    .typed(.plain)
                    .accessibilityLabel("Cookie Header")
                    .font(.system(.caption, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: 170, maxHeight: 240)
                    .background(Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255), in: .rect(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
                    )
            }

            HStack(spacing: 12) {
                Text("AuthUser index (optional):")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("0", text: $manualAuthUser)
                    .focused($isTypingAuthUser)
                    .typed(.number)
                    .accessibilityLabel("AuthUser index (optional):")
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 72)
                if SystemDevice.isTouch && isTypingAuthUser {
                    Button("Done") { isTypingAuthUser = false }
                        .buttonStyle(.rush)
                        .controlSize(.small)
                }
                Spacer()
            }

            Spacer()

            HStack {
                Button("Back to Google Sign-In") {
                    mode = .web
                    errorMessage = nil
                }
                .buttonStyle(.rush)

                Spacer()

                Button("Sign In with a Cookie") {
                    Task {
                        await handleManualCookieImport()
                    }
                }
                .buttonStyle(.rushProminent)
                .disabled(trimmed.isEmpty || isVerifying)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func channelSelectionView(for account: YouTubeAccountInfo) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Signed in as \(account.name). Choose the channel to use:")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(account.channels) { channel in
                        let isSelected = channel.id == account.activeChannelId
                        Button {
                            Task {
                                await selectChannelAndFinish(channel: channel, account: account)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                channelAvatar(url: channel.avatarURL, name: channel.name)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(channel.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.white)
                                        if channel.isBrandAccount {
                                            Text("Brand")
                                                .font(.caption2.weight(.semibold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.white.opacity(0.12), in: .capsule)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Text(channel.handle ?? (channel.isBrandAccount ? String(localized: "Brand Channel") : String(localized: "Personal Account")))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.white)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                Color(red: 22 / 255, green: 22 / 255, blue: 25 / 255),
                                in: .rect(cornerRadius: 10)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.white.opacity(isSelected ? 0.35 : 0.12), lineWidth: 0.5)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(isVerifying)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Continue with Current") {
                    finishLogin(with: account)
                }
                .buttonStyle(.rushProminent)
                .disabled(isVerifying)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func channelAvatar(url: URL?, name: String) -> some View {
        if let url {
            ArtworkImage(url: url, cornerRadius: 20, targetSize: 40)
            .frame(width: 40, height: 40)
            .clipShape(.circle)
        } else {
            fallbackAvatar(name: name)
                .frame(width: 40, height: 40)
        }
    }

    private func fallbackAvatar(name: String) -> some View {
        Circle()
            .fill(Color.white.opacity(0.12))
            .overlay {
                Text(String(name.prefix(1)).uppercased())
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
    }

    // MARK: - Sign-In Completion

    private func handleCapturedWebSession(_ capture: WebSessionCapture) async {
        guard !isVerifying else { return }
        isVerifying = true
        errorMessage = nil
        statusText = String(localized: "Finishing sign-in…")
        defer { isVerifying = false }

        do {
            let before = await YouTubeAuthManager.shared.checkpoint()
            let account = try await YouTubeAuthManager.shared.signIn(
                cookie: capture.cookieHeader,
                authUser: capture.authUser,
                pageId: capture.pageId,
                dataSyncId: capture.dataSyncId
            )
            await accept(account, undo: before)
        } catch {
            errorMessage = error.localizedDescription
            statusText = String(localized: "Sign-in failed. You can retry or paste a cookie manually.")
        }
    }

    private func handleManualCookieImport() async {
        guard !isVerifying else { return }
        isVerifying = true
        errorMessage = nil
        statusText = String(localized: "Finishing sign-in…")
        defer { isVerifying = false }

        let authUserInput = manualAuthUser.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let before = await YouTubeAuthManager.shared.checkpoint()
            let account = try await YouTubeAuthManager.shared.signIn(
                cookie: pastedCookie,
                authUser: authUserInput.isEmpty ? nil : authUserInput
            )
            await accept(account, undo: before)
        } catch {
            errorMessage = error.localizedDescription
            statusText = String(localized: "Cookie validation failed.")
        }
    }

    private func selectChannelAndFinish(channel: YouTubeChannel, account: YouTubeAccountInfo) async {
        guard !isVerifying else { return }
        isVerifying = true
        defer { isVerifying = false }

        do {
            let updated = try await YouTubeAuthManager.shared.switchChannel(
                channelId: channel.id,
                accountId: account.id
            )
            guard !attempt.isClosed else { return }
            finishLogin(with: updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func accept(_ account: YouTubeAccountInfo, undo: YouTubeAuthManager.Checkpoint) async {
        if attempt.isClosed {
            await YouTubeAuthManager.shared.restore(undo)
        } else if account.channels.count > 1 {
            attempt.undo = undo
            pendingAccount = account
            statusText = String(localized: "Multiple channels available for \(account.name)")
        } else {
            finishLogin(with: account)
        }
    }

    private func finishLogin(with account: YouTubeAccountInfo) {
        attempt.undo = nil
        if let onSignedIn {
            onSignedIn(account)
            dismiss()
            return
        }
        Task {
            if let session = await YouTubeAuthManager.shared.currentSession {
                appState.completeLogin(session: session)
            }
            dismiss()
        }
    }
}

// MARK: - WebKit Capture Model & View

private struct WebSessionCapture: Sendable {
    let cookieHeader: String
    let authUser: String?
    let pageId: String?
    let dataSyncId: String?
}

@MainActor
private struct YouTubeLoginWebView {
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
