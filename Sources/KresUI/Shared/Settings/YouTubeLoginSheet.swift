import RushCore
import SwiftUI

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
