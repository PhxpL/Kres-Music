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

    var id: String { rawValue }

    var label: String {
        switch self {
        case .playPause: return "Play / Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .toggleMiniPlayer: return "Toggle Mini Player"
        case .togglePrivateSession: return "Toggle Private Session"
        case .volumeUp: return "Volume Up"
        case .volumeDown: return "Volume Down"
        case .toggleLyrics: return "Toggle Lyrics Panel"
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
    var activeRecordingAction: GlobalShortcutAction? = nil
    private var hotKeyRefs: [GlobalShortcutAction: EventHotKeyRef] = [:]
    private var eventHandlerRef: EventHandlerRef?
    private weak var appState: AppState?
    private var isRegistered = false

    private static let storageKey = "rush.globalShortcuts"
    private static let signature: OSType = 0x4B52534D // 'KRSM'

    private init() {
        loadBindings()
    }

    func registerHandlers(appState: AppState) {
        self.appState = appState
        guard !isRegistered else { return }
        isRegistered = true
        installCarbonHandler()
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
        for (k, v) in decoded {
            if let action = GlobalShortcutAction(rawValue: k) {
                map[action] = v
            }
        }
        bindings = map
    }

    private func saveBindings() {
        var raw: [String: KeyCombo] = [:]
        for (k, v) in bindings {
            raw[k.rawValue] = v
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

        for (action, combo) in bindings {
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
        }
    }

    static func formatCombo(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, characters: String?) -> KeyCombo {
        var carbon: UInt32 = 0
        var symbols = ""
        if modifiers.contains(.control) { carbon |= UInt32(controlKey); symbols += "⌃" }
        if modifiers.contains(.option)  { carbon |= UInt32(optionKey);  symbols += "⌥" }
        if modifiers.contains(.shift)   { carbon |= UInt32(shiftKey);   symbols += "⇧" }
        if modifiers.contains(.command) { carbon |= UInt32(cmdKey);     symbols += "⌘" }

        let keyLabel: String
        switch keyCode {
        case 36: keyLabel = "↩"
        case 48: keyLabel = "⇥"
        case 49: keyLabel = "Space"
        case 51: keyLabel = "⌫"
        case 117: keyLabel = "⌦"
        case 122: keyLabel = "F1"
        case 120: keyLabel = "F2"
        case 99: keyLabel = "F3"
        case 118: keyLabel = "F4"
        case 96: keyLabel = "F5"
        case 97: keyLabel = "F6"
        case 98: keyLabel = "F7"
        case 100: keyLabel = "F8"
        case 101: keyLabel = "F9"
        case 109: keyLabel = "F10"
        case 103: keyLabel = "F11"
        case 111: keyLabel = "F12"
        case 123: keyLabel = "←"
        case 124: keyLabel = "→"
        case 125: keyLabel = "↓"
        case 126: keyLabel = "↑"
        default:
            let trimmed = (characters ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            keyLabel = trimmed.isEmpty ? "Key\(keyCode)" : trimmed.uppercased()
        }
        return KeyCombo(keyCode: UInt32(keyCode), carbonModifiers: carbon, display: symbols + keyLabel)
    }
}

struct ShortcutRecorderButton: View {
    let action: GlobalShortcutAction
    @State private var manager = ShortcutManager.shared
    @State private var isRecording = false
    @State private var keyMonitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                Text(isRecording ? "Press shortcut…" : (manager.combo(for: action)?.display ?? "Record Shortcut"))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(isRecording ? Color.accentColor : .white.opacity(manager.combo(for: action) == nil ? 0.6 : 0.95))
                    .frame(minWidth: 118)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isRecording ? Color.accentColor.opacity(0.18) : Color.white.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(isRecording ? Color.accentColor : Color.white.opacity(0.18), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            if manager.combo(for: action) != nil {
                Button {
                    manager.setCombo(nil, for: action)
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
            manager.setCombo(combo, for: action)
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
