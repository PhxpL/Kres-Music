import SwiftUI

struct SettingsSidebarView: View {
    @Environment(AppState.self) private var appState
    @Binding var page: SettingsPage
    @Binding var query: String
    @FocusState.Binding var isSidebarFocused: Bool
    let isNarrow: Bool
    let isSearching: Bool
    let pages: [SettingsPage]
    let sidebarGroups: [(category: SettingsCategory, items: [SettingsPage])]
    let reduceTransparency: Bool
    let onMove: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsProfileHeader(
                isSelected: page == .account,
                isNarrow: isNarrow,
                isDimmed: isSearching && !pages.contains(.account)
            ) {
                page = .account
                isSidebarFocused = true
            }

            if !isNarrow {
                SettingsSearchField(query: $query)
            }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(sidebarGroups.enumerated()), id: \.element.category) { index, group in
                        groupHeader(for: group.category, showDivider: index > 0)
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(group.items) { item in
                                SettingsSidebarRow(
                                    item: item,
                                    isSelected: item == page,
                                    isNarrow: isNarrow
                                ) {
                                    page = item
                                    isSidebarFocused = true
                                }
                            }
                        }
                    }
                }
            }
            .focusable()
            .focused($isSidebarFocused)
            .focusEffectDisabled()
            .arrowKeyMoves(onMove)

            if pages.isEmpty {
                Text("No Results")
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.62))
                    .frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, SystemDevice.isTouch ? 12 : 42)
        .padding(.horizontal, isNarrow ? 6 : 12)
        .padding(.bottom, 12)
        .frame(width: isNarrow ? 56 : 252)
        .background {
            if appState.windowMaterialMode == .solid {
                RushTheme.baseBackground
                    .ignoresSafeArea()
            } else {
                ZStack {
                    Color.black.opacity(reduceTransparency ? 0.36 : 0.18)
                    if appState.followsSongColor {
                        appState.palette.subtleGlassTint.opacity(0.14)
                    }
                }
                .ignoresSafeArea()
            }
        }
    }

    @ViewBuilder
    private func groupHeader(for category: SettingsCategory, showDivider: Bool) -> some View {
        if showDivider && isNarrow {
            Color.white.opacity(0.10)
                .frame(height: 0.5)
                .padding(.vertical, 8)
                .padding(.horizontal, 6)
        } else if !isNarrow {
            VStack(alignment: .leading, spacing: 0) {
                if showDivider {
                    Color.white.opacity(0.08)
                        .frame(height: 0.75)
                        .padding(.horizontal, 10)
                        .padding(.top, 12)
                        .padding(.bottom, 10)
                }
                Text(category.title)
                    .font(.kres(12.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.74))
                    .padding(.horizontal, 10)
                    .padding(.top, showDivider ? 2 : 8)
                    .padding(.bottom, 5)
            }
        }
    }
}

struct SettingsProfileHeader: View {
    @Environment(AppState.self) private var appState
    let isSelected: Bool
    let isNarrow: Bool
    let isDimmed: Bool
    let onSelect: () -> Void

    var body: some View {
        let avatarURL = appState.activeChannel?.avatarURL ?? appState.accountInfo?.avatarURL
        let trimmedName = appState.accountInfo?.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let initial = trimmedName?.first.map { String($0).uppercased() }

        Button(action: onSelect) {
            HStack(spacing: 10) {
                profileAvatar(url: avatarURL, initial: initial)
                    .accessibilityHidden(true)

                if !isNarrow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: appState.accountInfo?.name ?? String(localized: "Guest"))
                            .font(.kres(15, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        let subtitle = appState.accountInfo?.email
                            ?? appState.accountInfo?.handle
                            ?? String(localized: "Sign in to sync")
                        Text(verbatim: subtitle)
                            .font(.kres(12.5))
                            .foregroundStyle(.white.opacity(0.68))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, isNarrow ? 2 : 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: isNarrow ? .center : .leading)
            .background(
                isSelected ? Color.white.opacity(0.10) : .clear,
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
        .opacity(isDimmed ? 0.38 : 1)
        .accessibilityLabel(Text(SettingsPage.account.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func profileAvatar(url: URL?, initial: String?) -> some View {
        if let url {
            ArtworkImage(url: url, cornerRadius: 10, targetSize: 36)
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(appState.accentFill)
                .frame(width: 36, height: 36)
                .overlay {
                    if let initial {
                        Text(verbatim: initial)
                            .font(.kres(15, weight: .semibold))
                            .foregroundStyle(appState.onAccent)
                    } else {
                        Image(systemName: "person.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(appState.onAccent)
                    }
                }
        }
    }
}

struct SettingsSearchField: View {
    @Binding var query: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(RushTheme.tertiaryText)
            TextField("Search Settings", text: $query)
                .textFieldStyle(.plain)
                .font(.kres(13.5))
                .foregroundStyle(.white)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.56))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                        .fingerSized()
                }
                .buttonStyle(.plain)
                .iconHelp("Clear Search")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .rushHairlineBorder(RoundedRectangle(cornerRadius: 8, style: .continuous), color: .white.opacity(0.07))
    }
}

struct SettingsSidebarRow: View {
    @Environment(AppState.self) private var appState
    let item: SettingsPage
    let isSelected: Bool
    let isNarrow: Bool
    let action: () -> Void

    var body: some View {
        let isSupportItem = item == .support
        let isUpdateItem = item == .update
        let iconColor: Color = (isSupportItem || isUpdateItem)
            ? appState.accent
            : (isSelected ? .white : .white.opacity(0.56))
        let rowBg: Color = isSelected
            ? Color.white.opacity(0.11)
            : (isUpdateItem ? appState.accent.opacity(0.12) : .clear)

        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: item.symbol)
                    .font(.system(size: 15.5, weight: isUpdateItem ? .semibold : .medium))
                    .foregroundStyle(iconColor)
                    .frame(width: 22)
                if !isNarrow {
                    Text(item.title)
                        .font(.kres(14.5, weight: (isSelected || isUpdateItem) ? .semibold : .medium))
                        .foregroundStyle((isSelected || isUpdateItem) ? .white : .white.opacity(0.78))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isUpdateItem, let update = appState.availableUpdate {
                        Text(verbatim: "v\(update.version)")
                            .font(.kres(11.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(appState.onAccent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(appState.accentFill, in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: isNarrow ? (SystemDevice.isTouch ? TouchDesign.fingerSize : 38) : 36)
            .background(rowBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                if isUpdateItem {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(appState.accent.opacity(0.35), lineWidth: RushTheme.hairlineWidth)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
        .accessibilityLabel(Text(item.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct SettingsSectionHeader: View {
    @Environment(AppState.self) private var appState
    let item: SettingsPage

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: item.symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(appState.accent)
                .frame(width: 42, height: 42)
                .background(appState.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(appState.accent.opacity(0.24), lineWidth: RushTheme.hairlineWidth)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(RushTheme.pageTitle(26))
                    .foregroundStyle(.white)
                Text(item.subtitle)
                    .font(.kres(13.5))
                    .foregroundStyle(.white.opacity(0.68))
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
