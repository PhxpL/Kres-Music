import SwiftUI

/// A titled group of rows with a hairline between them. Rows are content, so the fill is plain;
/// glass stays on the sidebar and the controls.
struct SettingsGroup<Content: View>: View {
    var title: LocalizedStringKey?
    @ViewBuilder let content: Content

    init(_ title: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.kres(13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.62))
                    .padding(.horizontal, 14)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            RushHairline().padding(.leading, 14)
                        }
                        row
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .rushElevatedCard(cornerRadius: 12, fill: RushTheme.insetFill)
        }
    }
}

/// A name and an explanation on the left, a control on the right.
struct SettingsRow<Control: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    @ViewBuilder let control: Control

    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.subtitle = subtitle
        self.control = control()
    }

    var body: some View {
        if SystemDevice.isTouch {
            SideOrBelow {
                names
                fixedControl
            }
            .frame(minHeight: 28)
        } else {
            HStack(spacing: 16) {
                names
                Spacer(minLength: 0)
                fixedControl
            }
            .frame(minHeight: 28)
        }
    }

    private var fixedControl: some View {
        control
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.kres(13, weight: .medium))
                .foregroundStyle(.white)
            if let subtitle {
                Text(subtitle)
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.62))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsToggle: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    @Binding var isOn: Bool

    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.subtitle = subtitle
        _isOn = isOn
    }

    var body: some View {
        SettingsRow(title, subtitle: subtitle) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.regular)
                .accessibilityLabel(title)
        }
    }
}

/// A choice among a few, each a button of its own, with the chosen one filled.
struct SettingsChoice<Option: Identifiable & Equatable>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    let options: [Option]
    @Binding var selection: Option
    let name: (Option) -> LocalizedStringKey

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    init(
        _ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, options: [Option],
        selection: Binding<Option>, name: @escaping (Option) -> LocalizedStringKey
    ) {
        self.title = title
        self.subtitle = subtitle
        self.options = options
        _selection = selection
        self.name = name
    }

    var body: some View {
        SettingsRow(title, subtitle: subtitle) {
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
    }
}

struct SettingsSlider<Accessory: View>: View {
    let title: LocalizedStringKey
    let value: Text
    @Binding var position: Double
    let range: ClosedRange<Double>
    var step: Double?
    @ViewBuilder let accessory: Accessory

    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.kres(13, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
                value
                    .font(.kres(12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.62))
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
    init(title: LocalizedStringKey, value: Text, position: Binding<Double>, range: ClosedRange<Double>, step: Double? = nil) {
        self.init(title: title, value: value, position: position, range: range, step: step) { EmptyView() }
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
