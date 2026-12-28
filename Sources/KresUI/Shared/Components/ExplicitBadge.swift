import SwiftUI

/// Compact "E" badge for explicit tracks, reused across player bars, mini player, notch, menu bar, and search.
struct ExplicitBadge: View {
    enum Style {
        case compact
        case regular
    }

    var style: Style = .regular

    var body: some View {
        Text("E")
            .font(.kres(style == .compact ? 9 : 10, weight: .bold))
            .foregroundStyle(.white.opacity(0.84))
            .padding(.horizontal, style == .compact ? 3.5 : 4.5)
            .padding(.vertical, style == .compact ? 1 : 2)
            .background(
                Color.white.opacity(0.16),
                in: RoundedRectangle(cornerRadius: style == .compact ? 3 : 4, style: .continuous)
            )
            .accessibilityLabel("Explicit")
    }
}
