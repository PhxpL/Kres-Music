import RushCore
import SwiftUI
import WebKit

/// Liquid Glass sign-in sheet for connecting a Spotify account via WebKit or a pasted `sp_dc` token.
struct SpotifyLoginSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    enum LoginMode: String, CaseIterable, Identifiable {
        case web = "Sign in with Spotify"
        case token = "Use sp_dc token"
        var id: String { rawValue }
    }

    @State private var mode: LoginMode = .web
    @State private var spDcInput = ""
    @State private var isConnecting = false
    @State private var errorMessage: String?
    @State private var reloadTrigger = UUID()

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()
                .overlay(Color.white.opacity(0.12))

            contentBody
        }
        .background(Color(red: 11 / 255, green: 11 / 255, blue: 13 / 255))
        .sheetSize(minWidth: 540, minHeight: 620)
    }

    private var headerBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect Spotify")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Sign in to load your playlists and Liked Songs. Playback uses YouTube Music.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                if isConnecting {
                    ProgressView()
                        .controlSize(.small)
                }

                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.rush)
            }

            HStack(spacing: 8) {
                Picker("Sign-In Method", selection: $mode) {
                    ForEach(LoginMode.allCases) { item in
                        Text(LocalizedStringKey(item.rawValue)).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 320)

                Spacer()

                if mode == .web {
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
        ZStack {
            SpotifyLoginWebView(
                reloadToken: reloadTrigger,
                onCaptureSpDc: { token in
                    Task {
                        await connect(with: token)
                    }
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(mode == .web ? 1 : 0)
            .allowsHitTesting(mode == .web)
            .accessibilityHidden(mode != .web)

            if mode == .token {
                tokenForm
                    .background(Color(red: 11 / 255, green: 11 / 255, blue: 13 / 255))
            }
        }
    }

    private var tokenForm: some View {
        let sanitized = SpotifyAuthManager.sanitizeSpDc(spDcInput)

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Use sp_dc token")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(
                    """
                    Open open.spotify.com in your browser while signed in, copy the value of \
                    the sp_dc cookie from developer tools, and paste it below. \
                    It is stored only on this device with owner-only permissions.
                    """
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("sp_dc Cookie")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !spDcInput.isEmpty {
                        Label(
                            sanitized != nil ? "Valid format" : "Invalid token",
                            systemImage: sanitized != nil ? "checkmark.circle.fill" : "xmark.circle.fill"
                        )
                        .font(.caption2)
                        .foregroundStyle(sanitized != nil ? .green : .orange)
                    }
                    Button("Paste") {
                        if let clip = Clipboard.text {
                            spDcInput = clip
                            errorMessage = nil
                        }
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                }

                SecureField("Paste sp_dc value", text: $spDcInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.caption, design: .monospaced))
                    .onChange(of: spDcInput) { errorMessage = nil }
                    .onSubmit {
                        if sanitized != nil && !isConnecting {
                            Task { await connect(with: spDcInput) }
                        }
                    }
            }

            Spacer()

            HStack {
                Button("Back to Sign-In") {
                    mode = .web
                    errorMessage = nil
                }
                .buttonStyle(.rush)

                Spacer()

                Button(isConnecting ? "Connecting…" : "Connect") {
                    Task { await connect(with: spDcInput) }
                }
                .buttonStyle(.rushProminent)
                .disabled(sanitized == nil || isConnecting)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func connect(with rawToken: String) async {
        guard !isConnecting else { return }
        isConnecting = true
        errorMessage = nil
        defer { isConnecting = false }

        do {
            _ = try await SpotifyAuthManager.shared.connect(spDc: rawToken)
            await appState.syncSpotifySnapshot()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - WebKit Capture View

@MainActor
private struct SpotifyLoginWebView {
    let reloadToken: UUID
    let onCaptureSpDc: (String) -> Void

    private static let loginURL = URL(
        string: "https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F"
    )!

    private static let safariMacUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"

    func makeCoordinator() -> Coordinator {
        Coordinator(onCaptureSpDc: onCaptureSpDc)
    }

    func makeWebView(coordinator: Coordinator) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.websiteDataStore.proxyConfigurations = AppNetwork.shared.proxyConfigurations
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = Self.safariMacUserAgent
        webView.navigationDelegate = coordinator

        coordinator.attach(to: webView, initialReloadToken: reloadToken)
        webView.load(URLRequest(url: Self.loginURL))
        return webView
    }

    func update(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.onCaptureSpDc = onCaptureSpDc

        if coordinator.lastReloadToken != reloadToken {
            coordinator.lastReloadToken = reloadToken
            coordinator.reset()
            webView.load(URLRequest(url: Self.loginURL))
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKHTTPCookieStoreObserver {
        var onCaptureSpDc: (String) -> Void
        var lastReloadToken = UUID()

        private weak var webView: WKWebView?
        private var urlObservation: NSKeyValueObservation?
        private var hasCaptured = false
        private var isChecking = false

        init(onCaptureSpDc: @escaping (String) -> Void) {
            self.onCaptureSpDc = onCaptureSpDc
        }

        func attach(to webView: WKWebView, initialReloadToken: UUID) {
            self.webView = webView
            self.lastReloadToken = initialReloadToken
            webView.configuration.websiteDataStore.httpCookieStore.add(self)
            urlObservation = webView.observe(\.url, options: [.new]) { [weak self] view, _ in
                Task { @MainActor [weak self] in
                    self?.checkCookies(in: view)
                }
            }
        }

        func detach(from webView: WKWebView) {
            urlObservation?.invalidate()
            urlObservation = nil
            webView.configuration.websiteDataStore.httpCookieStore.remove(self)
            webView.navigationDelegate = nil
            self.webView = nil
        }

        func reset() {
            hasCaptured = false
            isChecking = false
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            checkCookies(in: webView)
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            checkCookies(in: webView)
        }

        nonisolated func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
            Task { @MainActor [weak self] in
                guard let self, let webView = self.webView else { return }
                self.checkCookies(in: webView)
            }
        }

        private func checkCookies(in webView: WKWebView) {
            guard !hasCaptured, !isChecking else { return }
            isChecking = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                defer { self.isChecking = false }
                let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
                guard let cookie = cookies.first(where: { cookie in
                    cookie.name == "sp_dc" &&
                        SpotifyAuthManager.isTrustedCookieDomain(cookie.domain) &&
                        SpotifyAuthManager.sanitizeSpDc(cookie.value) != nil
                }) else {
                    return
                }
                self.hasCaptured = true
                self.onCaptureSpDc(cookie.value)
            }
        }
    }
}

#if os(macOS)
extension SpotifyLoginWebView: NSViewRepresentable {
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
extension SpotifyLoginWebView: UIViewRepresentable {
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
