#if os(macOS)
import AppKit
import Carbon
import Foundation
import Observation
import SwiftUI

enum GlobalShortcutAction: String, CaseIterable, Identifiable, Codable {
    case playPause = "kresmusic.playPause"
    case nextTrack = "kresmusic.nextTrack"
    case previousTrack = "kresmusic.previousTrack"
    case toggleMiniPlayer = "kresmusic.toggleMiniPlayer"
    case togglePrivateSession = "kresmusic.togglePrivateSession"
    case volumeUp = "kresmusic.volumeUp"
    case volumeDown = "kresmusic.volumeDown"
    case toggleLyrics = "kresmusic.toggleLyrics"
    case toggleDesktopLyrics = "kresmusic.toggleDesktopLyrics"
    case quickSearch = "kresmusic.quickSearch"
    case toggleNotchPlayer = "kresmusic.toggleNotchPlayer"
    case recognizeSong = "kresmusic.recognizeSong"

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .playPause: return "Play/Pause"
        case .nextTrack: return "Next Song"
        case .previousTrack: return "Previous Song"
        case .toggleMiniPlayer: return "Mini Player"
        case .togglePrivateSession: return "Private Session"
        case .volumeUp: return "Volume Up"
        case .volumeDown: return "Volume Down"
        case .toggleLyrics: return "Lyrics Panel"
        case .toggleDesktopLyrics: return "Desktop Lyrics"
        case .quickSearch: return "Quick Search"
        case .toggleNotchPlayer: return "Notch Player"
        case .recognizeSong: return "Recognize Song"
        }
    }

    var hotKeyId: UInt32 {
        switch self {
        case .playPause: return 1
        case .nextTrack: return 2
        case .previousTrack: return 3
        case .toggleMiniPlayer: return 4
        case .togglePrivateSession: return 5
        case .volumeUp: return 6
        case .volumeDown: return 7
        case .toggleLyrics: return 8
        case .toggleDesktopLyrics: return 9
        case .quickSearch: return 10
        case .toggleNotchPlayer: return 11
        case .recognizeSong: return 12
        }
    }
}

struct KeyCombo: Codable, Equatable, Sendable {
    let keyCode: UInt32
    let carbonModifiers: UInt32
    let display: String
}

/// Native Carbon `RegisterEventHotKey` global hotkey manager (same OS mechanism as
/// `sindresorhus/KeyboardShortcuts`, with zero macro/Xcode-preview dependencies).
@MainActor
@Observable
final class ShortcutManager {
    static let shared = ShortcutManager()

    private(set) var bindings: [GlobalShortcutAction: KeyCombo] = [:]
    var activeRecordingAction: GlobalShortcutAction?
    private var hotKeyRefs: [GlobalShortcutAction: EventHotKeyRef] = [:]
    private var eventHandlerRef: EventHandlerRef?
    private weak var appState: AppState?
    private var isRegistered = false

    private static let storageKey = "rush.globalShortcuts"
    private static let defaultsSeededKey = "rush.globalShortcuts.defaultsSeededV1"
    private static let quickSearchStandaloneKey = "rush.qs.shortcutEnabled"
    private static let signature: OSType = 0x4B52534D // 'KRSM'

    var isQuickSearchShortcutActive: Bool = UserDefaults.standard.bool(forKey: "rush.qs.shortcutEnabled") {
        didSet {
            UserDefaults.standard.set(isQuickSearchShortcutActive, forKey: Self.quickSearchStandaloneKey)
            rebindAll()
        }
    }

    private init() {
        loadBindings()
        seedDefaultShortcutsIfNeeded()
    }

    private func seedDefaultShortcutsIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: Self.defaultsSeededKey) else { return }
        UserDefaults.standard.set(true, forKey: Self.defaultsSeededKey)
        let ctrlOpt = UInt32(controlKey | optionKey)
        let ctrlOptShift = UInt32(controlKey | optionKey | shiftKey)
        if bindings[.quickSearch] == nil {
            bindings[.quickSearch] = KeyCombo(keyCode: UInt32(kVK_ANSI_F), carbonModifiers: ctrlOpt, display: "⌃⌥F")
        }
        if bindings[.toggleNotchPlayer] == nil {
            bindings[.toggleNotchPlayer] = KeyCombo(keyCode: UInt32(kVK_ANSI_N), carbonModifiers: ctrlOpt, display: "⌃⌥N")
        }
        if bindings[.recognizeSong] == nil {
            bindings[.recognizeSong] = KeyCombo(keyCode: UInt32(kVK_ANSI_F), carbonModifiers: ctrlOptShift, display: "⌃⌥⇧F")
        }
        saveBindings()
    }

    func registerHandlers(appState: AppState) {
        self.appState = appState
        appState.customization.onShortcutsToggle = { [weak self] enabled in
            self?.setEnabled(enabled)
        }
        guard !isRegistered else { return }
        isRegistered = true
        installCarbonHandler()
        setEnabled(appState.customization.globalShortcutsEnabled)
    }

    func setEnabled(_ enabled: Bool) {
        rebindAll()
    }

    func setQuickSearchShortcut(_ combo: KeyCombo?) {
        if let combo {
            bindings[.quickSearch] = combo
            isQuickSearchShortcutActive = true
        } else {
            bindings.removeValue(forKey: .quickSearch)
            isQuickSearchShortcutActive = false
        }
        saveBindings()
        rebindAll()
    }

    func clearAllBindings() {
        bindings.removeAll()
        isQuickSearchShortcutActive = false
        saveBindings()
        rebindAll()
    }

    func combo(for action: GlobalShortcutAction) -> KeyCombo? {
        bindings[action]
    }

    func setCombo(_ combo: KeyCombo?, for action: GlobalShortcutAction) {
        if let combo {
            bindings[action] = combo
        } else {
            bindings.removeValue(forKey: action)
        }
        saveBindings()
        rebindAll()
    }

    private func loadBindings() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([String: KeyCombo].self, from: data) else {
            return
        }
        var map: [GlobalShortcutAction: KeyCombo] = [:]
        for (key, combo) in decoded {
            if let action = GlobalShortcutAction(rawValue: key) {
                map[action] = combo
            }
        }
        bindings = map
    }

    private func saveBindings() {
        var raw: [String: KeyCombo] = [:]
        for (key, combo) in bindings {
            raw[key.rawValue] = combo
        }
        if let data = try? JSONEncoder().encode(raw) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    private func installCarbonHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return noErr }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr else { return noErr }
                let id = hotKeyID.id
                let manager = Unmanaged<ShortcutManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    manager.dispatchHotKey(id: id)
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )
    }

    private func rebindAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()

        let allEnabled = appState?.customization.globalShortcutsEnabled ?? false
        let quickSearchOnly = isQuickSearchShortcutActive

        guard allEnabled || quickSearchOnly else { return }

        for (action, combo) in bindings {
            if !allEnabled && action != .quickSearch { continue }
            var ref: EventHotKeyRef?
            let hkID = EventHotKeyID(signature: Self.signature, id: action.hotKeyId)
            let status = RegisterEventHotKey(
                combo.keyCode,
                combo.carbonModifiers,
                hkID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeyRefs[action] = ref
            }
        }
    }

    private func dispatchHotKey(id: UInt32) {
        guard let appState,
              let action = GlobalShortcutAction.allCases.first(where: { $0.hotKeyId == id }) else { return }
        switch action {
        case .playPause:
            appState.engine.togglePlayPause()
        case .nextTrack:
            appState.engine.next()
        case .previousTrack:
            appState.engine.previous()
        case .toggleMiniPlayer:
            appState.toggleMiniPlayer()
        case .togglePrivateSession:
            appState.isPrivateSession.toggle()
        case .volumeUp:
            appState.engine.volumeUp()
        case .volumeDown:
            appState.engine.volumeDown()
        case .toggleLyrics:
            appState.toggleSidePanel(.lyrics)
        case .toggleDesktopLyrics:
            appState.isDesktopLyricsVisible.toggle()
        case .quickSearch:
            AppState.surfaces?.toggleQuickSearch(appState: appState)
        case .toggleNotchPlayer:
            AppState.surfaces?.toggleNotchPlayer(appState: appState)
        case .recognizeSong:
            AppState.surfaces?.toggleSongRecognition(appState: appState)
        }
    }

    private static let specialKeyLabels: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 117: "⌦",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        123: "←", 124: "→", 125: "↓", 126: "↑"
    ]

    static func formatCombo(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, characters: String?) -> KeyCombo {
        var carbon: UInt32 = 0
        var symbols = ""
        if modifiers.contains(.control) { carbon |= UInt32(controlKey); symbols += "⌃" }
        if modifiers.contains(.option) { carbon |= UInt32(optionKey);  symbols += "⌥" }
        if modifiers.contains(.shift) { carbon |= UInt32(shiftKey);   symbols += "⇧" }
        if modifiers.contains(.command) { carbon |= UInt32(cmdKey);     symbols += "⌘" }

        let keyLabel: String
        if let special = specialKeyLabels[keyCode] {
            keyLabel = special
        } else {
            let trimmed = (characters ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            keyLabel = trimmed.isEmpty ? "Key\(keyCode)" : trimmed.uppercased()
        }
        return KeyCombo(keyCode: UInt32(keyCode), carbonModifiers: carbon, display: symbols + keyLabel)
    }
}

struct ShortcutRecorderButton: View {
    let action: GlobalShortcutAction
    /// When true, recording a combo immediately activates this global shortcut without requiring the master toggle.
    var standalone: Bool = false
    @Environment(AppState.self) private var appState
    @State private var manager = ShortcutManager.shared
    @State private var isRecording = false
    @State private var keyMonitor: Any?

    private var displayedCombo: KeyCombo? {
        if standalone && action == .quickSearch && !manager.isQuickSearchShortcutActive && !appState.customization.globalShortcutsEnabled {
            return nil
        }
        return manager.combo(for: action)
    }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                label
                    .frame(minWidth: 112)
                    .opacity(isRecording || displayedCombo != nil ? 1 : 0.72)
            }
            .buttonStyle(.rush(isSelected: isRecording))
            .controlSize(.small)

            if displayedCombo != nil {
                Button {
                    if standalone && action == .quickSearch {
                        manager.setQuickSearchShortcut(nil)
                    } else {
                        manager.setCombo(nil, for: action)
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
                .help("Clear Shortcut")
            }
        }
        .onChange(of: manager.activeRecordingAction) { _, active in
            if isRecording && active != action {
                stopRecording(clearManager: false)
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private var label: Text {
        if isRecording { return Text("Press shortcut…") }
        return displayedCombo.map { Text(verbatim: $0.display) } ?? Text("Set Shortcut")
    }

    private func startRecording() {
        stopRecording(clearManager: false)
        manager.activeRecordingAction = action
        isRecording = true
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape cancels
                stopRecording()
                return nil
            }
            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard !mods.isEmpty else { return nil } // require at least one modifier for global hotkeys
            let combo = ShortcutManager.formatCombo(
                keyCode: event.keyCode,
                modifiers: mods,
                characters: event.charactersIgnoringModifiers
            )
            if standalone && action == .quickSearch {
                manager.setQuickSearchShortcut(combo)
            } else {
                manager.setCombo(combo, for: action)
            }
            stopRecording()
            return nil
        }
    }

    private func stopRecording(clearManager: Bool = true) {
        isRecording = false
        if clearManager && manager.activeRecordingAction == action {
            manager.activeRecordingAction = nil
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }
}

// MARK: - Settings page

struct ShortcutSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var custom = appState.customization

        SettingsGroup(
            "Global Keyboard Shortcuts",
            footer: "Shortcuts are completely optional. Every feature can be opened and configured directly from Settings, the sidebar, or the menu bar."
        ) {
            SettingsToggle(
                "Enable Global Keyboard Shortcuts",
                icon: "keyboard",
                help: "Allows recorded shortcuts to trigger from any app",
                isOn: $custom.globalShortcutsEnabled
            )
            if custom.globalShortcutsEnabled {
                SettingsRow("Clear All Shortcuts", icon: "trash") {
                    Button("Clear All", role: .destructive) {
                        ShortcutManager.shared.clearAllBindings()
                    }
                }
            }
        }

        if custom.globalShortcutsEnabled {
            SettingsGroup("Shortcut Bindings") {
                ForEach(GlobalShortcutAction.allCases) { action in
                    SettingsRow(action.label, icon: "command") {
                        ShortcutRecorderButton(action: action)
                    }
                }
            }
        }
    }
}
#endif
