import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Monochrome split welcome card shown over the dimmed Home screen until dismissed.
struct WelcomeOverlay: View {
    static let storageKey = "rush.hasSeenWelcome"

    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    let onStartListening: () -> Void

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        ZStack {
            Color.black.opacity(reduceTransparency ? 0.78 : 0.62)
                .ignoresSafeArea()
                .onTapGesture(perform: onStartListening)

            card
                .transition(reduceMotion ? .opacity : .scale(scale: 0.97).combined(with: .opacity))
        }
    }

    private var card: some View {
        HStack(spacing: 0) {
            brandSidebar
                .frame(width: 232)
                .frame(maxHeight: .infinity)
                .background(sidebarBackground)

            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(width: 1)

            setupPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(white: reduceTransparency ? 0.08 : 0.075))
        }
        .frame(width: 632, height: 348)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.65), radius: 40, y: 20)
        .preferredColorScheme(.dark)
    }

    private var sidebarBackground: some View {
        ZStack {
            Color(white: 0.03)
            if !reduceTransparency {
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.10),
                        Color.white.opacity(0.02),
                        Color.black
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }

    private var brandSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            logo
                .padding(.bottom, 20)

            Text("KresMusic")
                .font(.kres(26, weight: .bold))
                .foregroundStyle(.white)
                .tracking(-0.4)

            Text("Your music library in crisp monochrome Liquid Glass.")
                .font(.kres(12.5))
                .foregroundStyle(Color.white.opacity(0.60))
                .lineSpacing(2)
                .padding(.top, 8)

            Spacer()

            Button {
                openURL(SupportLinks.githubRepoURL)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "star")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Open Source on GitHub")
                        .font(.kres(11.5, weight: .medium))
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Color.white.opacity(0.68))
            }
            .buttonStyle(.plain)
        }
        .padding(26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var setupPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Get started")
                .font(.kres(17, weight: .semibold))
                .foregroundStyle(.white)

            Text("Connect an account now, or start listening right away.")
                .font(.kres(12))
                .foregroundStyle(Color.white.opacity(0.55))
                .padding(.top, 3)
                .padding(.bottom, 18)

            VStack(spacing: 10) {
                sourceRow(
                    symbol: "play.circle.fill",
                    title: "YouTube Music",
                    subtitle: appState.isSignedIn ? "Connected for playback & library" : "Primary playback & library",
                    buttonTitle: appState.isSignedIn ? "Connected" : "Connect",
                    isConnected: appState.isSignedIn
                ) {
                    if !appState.isSignedIn {
                        appState.showLoginSheet = true
                    }
                }

                sourceRow(
                    symbol: "music.note.list",
                    title: "Spotify",
                    subtitle: appState.isSpotifyConnected ? "Playlists & Liked Songs ready" : "Load playlists & Liked Songs",
                    buttonTitle: appState.isSpotifyConnected ? "Connected" : "Connect",
                    isConnected: appState.isSpotifyConnected
                ) {
                    if !appState.isSpotifyConnected {
                        appState.showSpotifyLoginSheet = true
                    }
                }

                sourceRow(
                    symbol: "doc.text",
                    title: "Apple Music / File",
                    subtitle: "XML, CSV, M3U, PLS, XSPF",
                    buttonTitle: "Import",
                    isConnected: false
                ) {
                    appState.showImportSheet = true
                }
            }

            Spacer(minLength: 16)

            Rectangle()
                .fill(Color.white.opacity(0.09))
                .frame(height: 1)
                .padding(.bottom, 16)

            HStack {
                Text("Change anytime in Settings")
                    .font(.kres(11.5))
                    .foregroundStyle(Color.white.opacity(0.45))

                Spacer()

                Button(action: onStartListening) {
                    HStack(spacing: 6) {
                        Text("Start Listening")
                            .font(.kres(13, weight: .semibold))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .background(Color.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func sourceRow(
        symbol: String,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        buttonTitle: LocalizedStringKey,
        isConnected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isConnected ? .black : .white)
                .frame(width: 34, height: 34)
                .background(
                    isConnected ? Color.white : Color.white.opacity(0.09),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.kres(13.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.kres(11.5))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button(action: action) {
                HStack(spacing: 4) {
                    if isConnected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                    }
                    Text(buttonTitle)
                        .font(.kres(12, weight: .semibold))
                }
                .foregroundStyle(isConnected ? Color.white.opacity(0.78) : .white)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(
                    isConnected ? Color.white.opacity(0.14) : Color.white.opacity(0.08),
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .stroke(Color.white.opacity(isConnected ? 0.24 : 0.14), lineWidth: 0.75)
                }
            }
            .buttonStyle(.plain)
            .disabled(isConnected)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
        }
    }

    @ViewBuilder
    private var logo: some View {
        #if os(macOS)
        if let icon = NSApp?.applicationIconImage {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 56, height: 56)
                .saturation(0)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.16), lineWidth: 0.75)
                }
                .accessibilityHidden(true)
        } else {
            fallbackLogo
        }
        #else
        fallbackLogo
        #endif
    }

    private var fallbackLogo: some View {
        Image(systemName: "waveform")
            .font(.system(size: 32, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 56, height: 56)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityHidden(true)
    }
}
