import SwiftUI

/// Lightweight GPU-composited placeholder block for skeleton loading pages.
/// Uses a single native CoreAnimation opacity pulse (zero `TimelineView` timers)
/// and pauses automatically when Reduce Motion is enabled or the app is unfocused.
struct SkeletonBlock: View {
    var width: CGFloat? = nil
    var height: CGFloat
    var cornerRadius: CGFloat = 8

    @State private var dimmed = false
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var shouldPulse: Bool {
        AppFocusObserver.shared.isAppActive && !(sysReduceMotion || appState.reduceMotionOverride) && !appState.isBatterySaverActive
    }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(RushTheme.elevatedSurface)
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth)
            }
            .frame(width: width, height: height)
            .opacity(shouldPulse && dimmed ? 0.48 : 0.92)
            .onAppear {
                guard shouldPulse else { return }
                withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                    dimmed = true
                }
            }
            .onChange(of: shouldPulse) { _, active in
                if active {
                    withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                        dimmed = true
                    }
                } else {
                    withAnimation(.easeOut(duration: 0.2)) {
                        dimmed = false
                    }
                }
            }
    }
}

struct PlaylistDetailSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .bottom, spacing: 22) {
                SkeletonBlock(width: 176, height: 176, cornerRadius: 14)

                VStack(alignment: .leading, spacing: 10) {
                    SkeletonBlock(width: 72, height: 12, cornerRadius: 4)
                    SkeletonBlock(width: 260, height: 30, cornerRadius: 8)
                    SkeletonBlock(width: 180, height: 14, cornerRadius: 5)
                    HStack(spacing: 10) {
                        SkeletonBlock(width: 104, height: 36, cornerRadius: 18)
                        SkeletonBlock(width: 96, height: 36, cornerRadius: 18)
                    }
                    .padding(.top, 6)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, RushTheme.pageGutter)
            .padding(.top, 20)

            TrackListSkeleton(rowCount: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

struct ArtistDetailSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(spacing: 24) {
                Circle()
                    .fill(RushTheme.elevatedSurface)
                    .overlay(Circle().strokeBorder(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth))
                    .frame(width: 144, height: 144)

                VStack(alignment: .leading, spacing: 10) {
                    SkeletonBlock(width: 56, height: 12, cornerRadius: 4)
                    SkeletonBlock(width: 220, height: 32, cornerRadius: 8)
                    SkeletonBlock(width: 140, height: 14, cornerRadius: 5)
                    SkeletonBlock(width: 112, height: 36, cornerRadius: 18)
                        .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, RushTheme.pageGutter)
            .padding(.top, 20)

            VStack(alignment: .leading, spacing: 12) {
                SkeletonBlock(width: 120, height: 18, cornerRadius: 5)
                    .padding(.horizontal, RushTheme.pageGutter)
                TrackListSkeleton(rowCount: 6)
            }

            VStack(alignment: .leading, spacing: 12) {
                SkeletonBlock(width: 110, height: 18, cornerRadius: 5)
                    .padding(.horizontal, RushTheme.pageGutter)
                HStack(spacing: 14) {
                    ForEach(0..<4, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 8) {
                            SkeletonBlock(width: 152, height: 152, cornerRadius: 10)
                            SkeletonBlock(width: 110, height: 12, cornerRadius: 4)
                            SkeletonBlock(width: 72, height: 10, cornerRadius: 4)
                        }
                    }
                }
                .padding(.horizontal, RushTheme.pageGutter)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

struct SearchResultsSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                SkeletonBlock(width: 100, height: 18, cornerRadius: 5)
                    .padding(.horizontal, RushTheme.pageGutter)
                TrackListSkeleton(rowCount: 6)
            }

            VStack(alignment: .leading, spacing: 12) {
                SkeletonBlock(width: 130, height: 18, cornerRadius: 5)
                    .padding(.horizontal, RushTheme.pageGutter)
                HStack(spacing: 14) {
                    ForEach(0..<4, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 8) {
                            SkeletonBlock(width: 152, height: 152, cornerRadius: 10)
                            SkeletonBlock(width: 112, height: 12, cornerRadius: 4)
                            SkeletonBlock(width: 76, height: 10, cornerRadius: 4)
                        }
                    }
                }
                .padding(.horizontal, RushTheme.pageGutter)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Searching YouTube Music…")
    }
}

struct TrackListSkeleton: View {
    var rowCount: Int = 8

    var body: some View {
        VStack(spacing: 8) {
            ForEach(0..<rowCount, id: \.self) { index in
                HStack(spacing: 12) {
                    SkeletonBlock(width: 44, height: 44, cornerRadius: 8)
                    VStack(alignment: .leading, spacing: 6) {
                        SkeletonBlock(width: index.isMultiple(of: 2) ? 210 : 165, height: 13, cornerRadius: 4)
                        SkeletonBlock(width: index.isMultiple(of: 3) ? 130 : 96, height: 11, cornerRadius: 4)
                    }
                    Spacer(minLength: 16)
                    SkeletonBlock(width: 38, height: 11, cornerRadius: 4)
                }
                .padding(.horizontal, RushTheme.pageGutter)
                .padding(.vertical, 3)
            }
        }
    }
}
