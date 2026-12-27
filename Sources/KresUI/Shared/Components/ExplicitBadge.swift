import SwiftUI

/// Compact "E" badge for explicit tracks, controlled globally by Settings › Appearance › Show Explicit Badges.
struct ExplicitBadge: View {
    enum Style {
        case compact
        case regular
    }

    var style: Style = .regular
    @Environment(AppState.self) private var appState

    var body: some View {
        if appState.customization.showExplicitBadges {
            Text("E")
                .font(.kres(style == .compact ? 9 : 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.86))
                .padding(.horizontal, style == .compact ? 3.5 : 4.5)
                .padding(.vertical, style == .compact ? 1 : 2)
                .background(
                    Color.white.opacity(0.16),
                    in: RoundedRectangle(cornerRadius: style == .compact ? 3 : 4, style: .continuous)
                )
                .accessibilityLabel("Explicit")
        }
    }
}
