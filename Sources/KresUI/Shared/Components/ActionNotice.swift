import Accessibility
import RushCore
import SwiftUI

/// A short message that something happened which the page itself does not show.
struct ActionNotice: Identifiable, Equatable {
    enum Kind {
        case playsNext, addedToQueue, copied, reset
    }

    let id = UUID()
    let kind: Kind
    let songTitle: String

    var symbol: String {
        switch kind {
        case .playsNext: "text.insert"
        case .addedToQueue: "text.append"
        case .copied: "doc.on.doc"
        case .reset: "arrow.counterclockwise"
        }
    }

    var message: String {
        switch kind {
        case .playsNext: String(localized: "Play Next")
        case .addedToQueue: String(localized: "Added")
        case .copied: String(localized: "Copied")
        case .reset: String(localized: "Reset")
        }
    }
}

extension AppState {
    func playNext(_ track: Track) {
        engine.playNext(track)
        show(.playsNext, for: track)
    }

    func addToQueue(_ track: Track) {
        engine.addToQueue(track)
        show(.addedToQueue, for: track)
    }

    func copyTitle(of track: Track) {
        Clipboard.copy("\(track.title) — \(track.artistDisplay)")
        show(.copied, for: track)
    }

    func showResetNotice(_ sectionTitle: String) {
        RushHaptics.alignment()
        let notice = ActionNotice(kind: .reset, songTitle: sectionTitle)
        actionNotice = notice
        AccessibilityNotification.Announcement("\(notice.message), \(sectionTitle)").post()
    }

    private func show(_ kind: ActionNotice.Kind, for track: Track) {
        RushHaptics.alignment()
        let notice = ActionNotice(kind: kind, songTitle: track.title)
        actionNotice = notice
        AccessibilityNotification.Announcement("\(notice.message), \(notice.songTitle)").post()
    }
}

/// Shows the latest notice for two seconds. It takes no clicks, so nothing under it is blocked.
struct ActionNoticeView: View {
    let reduceMotion: Bool
    @Environment(AppState.self) private var appState

    var body: some View {
        ZStack {
            if let notice = appState.actionNotice {
                HStack(spacing: 8) {
                    Image(systemName: notice.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(appState.accent)
                    Text(verbatim: notice.message)
                        .font(.kres(13, weight: .semibold))
                        .foregroundStyle(.white)
                        .fixedSize()
                    Text(verbatim: notice.songTitle)
                        .font(.kres(13))
                        .foregroundStyle(RushTheme.secondaryText)
                }
                .lineLimit(1)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(RushTheme.elevatedSurface, in: Capsule())
                .rushHairlineBorder(Capsule(), color: RushTheme.strongHairline)
                .shadow(color: .black.opacity(0.4), radius: 14, y: 5)
                .frame(maxWidth: 360)
                .transition(.opacity)
                // It was announced when it appeared.
                .accessibilityHidden(true)
            }
        }
        .animation(RushMotion.ui(reduceMotion: reduceMotion), value: appState.actionNotice)
        .allowsHitTesting(false)
        .task(id: appState.actionNotice?.id) {
            guard appState.actionNotice != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { appState.actionNotice = nil }
        }
    }
}

/// Interactive banner shown when Data Saver turns on automatically (e.g. Personal Hotspot).
struct DataSaverBannerView: View {
    let reduceMotion: Bool
    let onOpenSettings: () -> Void
    @Environment(AppState.self) private var appState

    var body: some View {
        ZStack {
            if let notice = appState.dataSaverNotice {
                HStack(spacing: 10) {
                    Image(systemName: notice.isHotspot ? "personalhotspot" : "antenna.radiowaves.left.and.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(appState.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: notice.title)
                            .font(.kres(13, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(verbatim: notice.subtitle)
                            .font(.kres(11.5))
                            .foregroundStyle(RushTheme.secondaryText)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 6)
                    Button("Settings") {
                        appState.dataSaverNotice = nil
                        onOpenSettings()
                    }
                    .buttonStyle(.rushProminent)
                    .controlSize(.small)
                    Button {
                        appState.dataSaverNotice = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(RushTheme.secondaryText)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
                }
                .padding(.leading, 14)
                .padding(.trailing, 10)
                .padding(.vertical, 10)
                .background(RushTheme.elevatedSurface, in: Capsule())
                .rushHairlineBorder(Capsule(), color: RushTheme.strongHairline)
                .shadow(color: .black.opacity(0.45), radius: 16, y: 6)
                .frame(maxWidth: 480)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(RushMotion.ui(reduceMotion: reduceMotion), value: appState.dataSaverNotice)
        .task(id: appState.dataSaverNotice?.id) {
            guard appState.dataSaverNotice != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { appState.dataSaverNotice = nil }
        }
    }
}
