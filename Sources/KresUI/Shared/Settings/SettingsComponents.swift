import SwiftUI

/// A titled group of rows inside a subtle macOS-style card container with hairlines between rows.
struct SettingsGroup<Content: View>: View {
    var title: LocalizedStringKey?
    var footer: LocalizedStringKey?
    @ViewBuilder let content: Content
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ title: LocalizedStringKey? = nil, footer: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.kres(13.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(contrast == .increased ? 0.90 : 0.80))
                    .padding(.leading, 6)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            RushHairline()
                                .padding(.leading, 48)
                        }
                        row
                            .padding(.vertical, 11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
            .background(Color.white.opacity(contrast == .increased ? 0.09 : 0.065), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(.white.opacity(contrast == .increased ? 0.24 : 0.11), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
            if let footer {
                Text(footer)
                    .font(.kres(12.5))
                    .foregroundStyle(.white.opacity(contrast == .increased ? 0.78 : 0.62))
                    .padding(.horizontal, 6)
                    .padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct SettingsRowIcon: View {
    let systemImage: String
    @Environment(AppState.self) private var appState

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(appState.accent)
            .frame(width: 30, height: 30)
            .background(appState.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(appState.accent.opacity(0.22), lineWidth: 0.5)
            }
            .accessibilityHidden(true)
    }
}

/// A name and an explanation on the left, a control on the right.
struct SettingsRow<Control: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var icon: String?
    var help: LocalizedStringKey?
    @ViewBuilder let control: Control
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        icon: String? = nil,
        help: LocalizedStringKey? = nil,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.help = help
        self.control = control()
    }

    var body: some View {
        rowContent
            .modifier(OptionalHelpModifier(help: help))
    }

    @ViewBuilder
    private var rowContent: some View {
        if SystemDevice.isTouch {
            SideOrBelow {
                names
                fixedControl
            }
            .frame(minHeight: 24)
        } else {
            HStack(spacing: 16) {
                names
                Spacer(minLength: 0)
                fixedControl
            }
            .frame(minHeight: 24)
        }
    }

    private var fixedControl: some View {
        control
            .labelsHidden()
            .controlSize(.regular)
            .fixedSize()
    }

    private var names: some View {
        HStack(alignment: .center, spacing: 12) {
            if let icon {
                SettingsRowIcon(systemImage: icon)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.kres(14.5, weight: .semibold))
                    .foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.kres(12.5))
                        .foregroundStyle(.white.opacity(contrast == .increased ? 0.86 : 0.72))
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct OptionalHelpModifier: ViewModifier {
    let help: LocalizedStringKey?

    func body(content: Content) -> some View {
        if let help {
            content.help(help)
        } else {
            content
        }
    }
}

struct SettingsToggle: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var icon: String?
    var help: LocalizedStringKey?
    @Binding var isOn: Bool

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        icon: String? = nil,
        help: LocalizedStringKey? = nil,
        isOn: Binding<Bool>
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.help = help
        _isOn = isOn
    }

    var body: some View {
        SettingsRow(title, subtitle: subtitle, icon: icon, help: help) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.regular)
                .accessibilityLabel(title)
        }
    }
}

/// A choice among a few, each a button of its own, with automatic fallback to a compact menu on narrow widths.
struct SettingsChoice<Option: Identifiable & Equatable>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var icon: String?
    var help: LocalizedStringKey?
    let options: [Option]
    @Binding var selection: Option
    let name: (Option) -> LocalizedStringKey

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        icon: String? = nil,
        help: LocalizedStringKey? = nil,
        options: [Option],
        selection: Binding<Option>,
        name: @escaping (Option) -> LocalizedStringKey
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.help = help
        self.options = options
        _selection = selection
        self.name = name
    }

    var body: some View {
        Group {
            if SystemDevice.isTouch {
                SettingsRow(title, subtitle: subtitle, icon: icon, help: help) {
                    pillStrip
                }
            } else if subtitle != nil && options.count <= 4 {
                VStack(alignment: .leading, spacing: 10) {
                    namesLabel
                    pillStrip
                        .controlSize(.regular)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(OptionalHelpModifier(help: help))
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        namesLabel
                        Spacer(minLength: 8)
                        pillStrip
                            .controlSize(.regular)
                            .fixedSize()
                    }
                    .frame(minHeight: 24)

                    HStack(spacing: 16) {
                        namesLabel
                        Spacer(minLength: 8)
                        compactMenuPicker
                            .labelsHidden()
                            .controlSize(.regular)
                            .fixedSize()
                    }
                    .frame(minHeight: 24)
                }
                .modifier(OptionalHelpModifier(help: help))
            }
        }
    }

    private var pillStrip: some View {
        HStack(spacing: 8) {
            ForEach(options) { option in
                Button(name(option)) {
                    withAnimation(RushMotion.ui(reduceMotion: sysReduceMotion || appState.reduceMotionOverride)) {
                        selection = option
                    }
                    RushHaptics.alignment()
                }
                .buttonStyle(.rush(isSelected: selection == option))
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
    }

    private var compactMenuPicker: some View {
        Picker(
            title,
            selection: Binding<Option.ID>(
                get: { selection.id },
                set: { newId in
                    if let matched = options.first(where: { $0.id == newId }) {
                        withAnimation(RushMotion.ui(reduceMotion: sysReduceMotion || appState.reduceMotionOverride)) {
                            selection = matched
                        }
                        RushHaptics.alignment()
                    }
                }
            )
        ) {
            ForEach(options) { option in
                Text(name(option)).tag(option.id)
            }
        }
        .pickerStyle(.menu)
        .tint(.white)
    }

    private var namesLabel: some View {
        HStack(alignment: .center, spacing: 12) {
            if let icon {
                SettingsRowIcon(systemImage: icon)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.kres(14.5, weight: .semibold))
                    .foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.kres(12.5))
                        .foregroundStyle(.white.opacity(contrast == .increased ? 0.86 : 0.72))
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsSlider<Accessory: View>: View {
    let title: LocalizedStringKey
    let value: Text
    @Binding var position: Double
    let range: ClosedRange<Double>
    var step: Double?
    var icon: String?
    @ViewBuilder let accessory: Accessory

    @Environment(AppState.self) private var appState
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let icon {
                    SettingsRowIcon(systemImage: icon)
                }
                Text(title)
                    .font(.kres(14.5, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                value
                    .font(.kres(13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(contrast == .increased ? 0.86 : 0.72))
                accessory
                    .controlSize(.small)
            }
            RustGlassDropletSlider(
                value: $position,
                range: range,
                step: step,
                scale: 0.92,
                accent: appState.accent,
                reduceTransparencyOverride: appState.reduceTransparencyOverride,
                reduceMotionOverride: appState.reduceMotionOverride
            )
            .accessibilityLabel(title)
        }
    }
}

extension SettingsSlider where Accessory == EmptyView {
    init(title: LocalizedStringKey, value: Text, position: Binding<Double>, range: ClosedRange<Double>, step: Double? = nil, icon: String? = nil) {
        self.init(title: title, value: value, position: position, range: range, step: step, icon: icon) { EmptyView() }
    }
}

struct SettingsField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    var isSecret = false
    var kind = TypedText.plain
    @FocusState private var isFocused: Bool

    init(_ title: LocalizedStringKey, text: Binding<String>, isSecret: Bool = false, kind: TypedText = .plain) {
        self.title = title
        _text = text
        self.isSecret = isSecret
        self.kind = kind
    }

    var body: some View {
        Group {
            if isSecret {
                SecureField(title, text: $text)
            } else {
                TextField(title, text: $text)
            }
        }
        .focused($isFocused)
        .typed(kind)
        .accessibilityLabel(title)
        .textFieldStyle(.plain)
        .font(.kres(13))
        .foregroundStyle(.white)
        .padding(.horizontal, 11)
        .frame(minHeight: SystemDevice.isTouch ? 44 : 30)
        .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .rushHairlineBorder(RoundedRectangle(cornerRadius: 8, style: .continuous), color: RushTheme.strongHairline)
        // The whole box takes the touch, not only the line of text in it.
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }
}

/// Progressive disclosure row inside a `SettingsGroup` so advanced options stay approachable.
struct SettingsDisclosure<Content: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    var icon: String
    @State private var isExpanded = false
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(RushMotion.ui(reduceMotion: sysReduceMotion || appState.reduceMotionOverride)) {
                    isExpanded.toggle()
                }
                RushHaptics.alignment()
            } label: {
                HStack(spacing: 10) {
                    SettingsRowIcon(systemImage: icon)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.kres(13, weight: .medium))
                            .foregroundStyle(.white)
                        if let subtitle {
                            Text(subtitle)
                                .font(.kres(11.5))
                                .foregroundStyle(.white.opacity(contrast == .increased ? 0.84 : 0.66))
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(contrast == .increased ? 0.80 : 0.58))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(spacing: 0) {
                    Group(subviews: content()) { rows in
                        ForEach(rows) { row in
                            RushHairline()
                                .padding(.leading, 36)
                            row
                                .padding(.vertical, 9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.top, 6)
            }
        }
    }
}

/// Heads a page that a guest can read but not change.
struct SignInNotice: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        SettingsGroup {
            SettingsRow("Sign in to use this") {
                Button("Sign In") {
                    appState.showLoginSheet = true
                    AppWindow.show()
                }
                .buttonStyle(.rushProminent)
                .controlSize(.small)
            }
        }
    }
}
