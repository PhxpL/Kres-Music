#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// A small friend over the other windows that dances to the music. A click plays or pauses, a drag moves it.
@MainActor
final class DesktopPetWindow {
    static let shared = DesktopPetWindow()

    private var panel: NSPanel?
    private var life: PetLife?
    private var watching: Task<Void, Never>?

    func start(appState: AppState) {
        watching?.cancel()
        watching = Task { [weak self] in
            for await choice in Observations({ (isVisible: appState.pro.isPetVisible, isOpen: appState.proAccess.isOpen, size: appState.pro.petSize) }) {
                self?.update(isVisible: choice.isVisible && choice.isOpen, size: choice.size, appState: appState)
            }
        }
    }

    private func update(isVisible: Bool, size: Double, appState: AppState) {
        guard isVisible && appState.proAccess.isOpen else {
            // Without this the view would stay alive and keep listening.
            panel?.contentView = nil
            panel?.close()
            panel = nil
            life = nil
            return
        }
        let side = 120 * size
        // Room above for a jump, sideways for a lean, and for the name of the song.
        let box = NSSize(width: max(side * 1.5, 180), height: side * 1.55 + 34)
        if let panel {
            let old = panel.frame
            panel.setFrame(NSRect(x: old.midX - box.width / 2, y: old.minY, width: box.width, height: box.height), display: true)
        } else {
            let life = PetLife()
            let panel = makePanel(size: box, life: life, appState: appState)
            life.panel = panel
            self.life = life
            self.panel = panel
            panel.orderFrontRegardless()
        }
    }

    private func makePanel(size: NSSize, life: PetLife, appState: AppState) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // Over the Dock, so that it never sinks behind it.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(
            rootView: DesktopPetView(life: life)
                .environment(appState)
                .preferredColorScheme(.dark)
        )
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.maxX - size.width - 40, y: screen.minY))
        }
        panel.setFrameAutosaveName("KresDesktopPet")
        panel.setContentSize(size)
        return panel
    }
}

/// Its mood and where it goes.
@MainActor
@Observable
final class PetLife {
    private(set) var mood = PetBrain.Mood.sitting
    @ObservationIgnored private var brain = PetBrain(now: Date.timeIntervalSinceReferenceDate)
    @ObservationIgnored private var lastTick: TimeInterval?
    @ObservationIgnored private var random = SystemRandomNumberGenerator()
    @ObservationIgnored weak var panel: NSPanel?

    @ObservationIgnored private var drawn = PetPose()
    @ObservationIgnored private var drawnAt: TimeInterval?

    var since: TimeInterval { brain.since }

    /// The room under its feet inside the window, as a share of its size.
    static let footRoom = 0.14

    func smooth(_ pose: PetPose, now: TimeInterval) -> PetPose {
        drawn = pose.eased(from: drawn, elapsed: now - (drawnAt ?? now - 1))
        drawnAt = now
        return drawn
    }

    /// It lives in the two lower corners of the screen. Dragged elsewhere, it goes to the nearer one once
    /// it is let go.
    private func land(_ panel: NSPanel, footRoom: Double, elapsed: TimeInterval) {
        guard NSEvent.pressedMouseButtons & 1 == 0, let screen = (panel.screen ?? NSScreen.main)?.frame else { return }
        let now = panel.frame
        let x = now.midX < screen.midX ? screen.minX : screen.maxX - now.width
        let dx = x - now.minX, dy = screen.minY - footRoom - now.minY
        let away = hypot(dx, dy)
        guard away > 0.5 else { return }
        let share = away < 2 ? 1 : min(1, elapsed * 12)
        panel.setFrameOrigin(NSPoint(x: now.minX + dx * share, y: now.minY + dy * share))
    }

    func tick(now: TimeInterval, isPlaying: Bool, side: Double) {
        let elapsed = min(now - (lastTick ?? now), 0.1)
        lastTick = now
        guard let panel else { return }
        land(panel, footRoom: side * Self.footRoom, elapsed: elapsed)
        // No room to walk: it stays in its corner.
        brain.think(now: now, isPlaying: isPlaying, room: (left: 0, right: 0), using: &random)
        if mood != brain.mood { mood = brain.mood }
    }

    func poke() {
        brain.poke(now: Date.timeIntervalSinceReferenceDate)
        mood = brain.mood
    }
}

private struct DesktopPetView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    let life: PetLife
    @State private var isHovering = false
    @State private var showsSong = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    private var frameRate: Double {
        if reduceMotion { return 1 }
        return switch life.mood {
        case .dancing, .walking, .happy: 60
        case .sitting: 15
        case .sleeping: 8
        }
    }

    var body: some View {
        let isPlaying = appState.engine.isPlaying
        let side = 120 * appState.pro.petSize
        VStack(spacing: 2) {
            Spacer(minLength: 0)
            if showsSong || isHovering { bubble.transition(.opacity) }
            TimelineView(.animation(minimumInterval: 1 / frameRate)) { context in
                let now = context.date.timeIntervalSinceReferenceDate
                let music = isPlaying && !reduceMotion ? MusicPulse.shared.moment(at: context.date) : .silence
                let pose = life.smooth(
                    PetPose.pose(
                        mood: life.mood, since: life.since, now: now,
                        beat: Double(music.beat), beatCount: music.beatCount, isStill: reduceMotion
                    ),
                    now: now
                )
                PetPicture(skin: appState.pro.petSkin, pose: pose, accent: appState.accent)
                    .overlay(alignment: .topTrailing) { if let sleep = pose.sleep { dream(sleep, side: side) } }
                    .onChange(of: now) { life.tick(now: now, isPlaying: isPlaying, side: side) }
            }
            .frame(width: side * 1.4, height: side * 1.15)
            // A lean or a squash reaches under its feet, and the window ends where its content does.
            .padding(.bottom, side * PetLife.footRoom)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .overlay {
            PetTouch {
                life.poke()
                appState.engine.togglePlayPause()
            }
        }
        .onHover { isHovering = $0 }
        .listensToSong(isPlaying && !reduceMotion)
        .task(id: appState.engine.currentTrack?.id) {
            guard appState.engine.currentTrack != nil else { return }
            showsSong = true
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { showsSong = false }
        }
        .animation(RushMotion.ui(reduceMotion: reduceMotion), value: showsSong || isHovering)
        .contextMenu {
            Button(isPlaying ? "Pause" : "Play") { appState.engine.togglePlayPause() }
            Button("Next Song") { appState.engine.next() }
            Divider()
            Picker("Character", selection: Bindable(appState.pro).petSkin) {
                ForEach(PetSkin.allCases) { Text($0.name).tag($0) }
            }
            Button("Open KresMusic") { MainWindow.show() }
            Button("Hide Desktop Pet") { appState.pro.isPetVisible = false }
        }
        .accessibilityElement()
        .accessibilityLabel("Desktop Pet")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { appState.engine.togglePlayPause() }
    }

    private var bubble: some View {
        let name = appState.pro.petName.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = appState.engine.currentTrack?.title ?? name
        return Group {
            if !text.isEmpty {
                VStack(spacing: 0) {
                    if !name.isEmpty, name != text {
                        Text(verbatim: name).font(.kres(10, weight: .bold)).foregroundStyle(appState.accent)
                    }
                    Text(verbatim: text).font(.kres(11, weight: .semibold)).foregroundStyle(.white)
                }
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
        }
    }

    private func dream(_ share: Double, side: Double) -> some View {
        Text(verbatim: "z")
            .font(.system(size: side * (0.10 + 0.08 * share), weight: .bold, design: .rounded))
            .foregroundStyle(.white.opacity(sin(share * .pi)))
            .shadow(color: .black.opacity(0.4), radius: 2)
            .offset(x: -side * (0.28 - 0.12 * share), y: side * (0.18 - 0.28 * share))
    }
}

/// A click, or a drag of the whole window. SwiftUI can't tell the two apart for a window that moves along.
private struct PetTouch: NSViewRepresentable {
    let onClick: () -> Void

    func makeNSView(context: Context) -> TouchView { TouchView() }
    func updateNSView(_ view: TouchView, context: Context) { view.onClick = onClick }

    final class TouchView: NSView {
        var onClick: () -> Void = {}

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            // Control-click opens the menu, like a right click.
            guard let window, !event.modifierFlags.contains(.control) else { return super.mouseDown(with: event) }
            let start = NSEvent.mouseLocation
            while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
                if next.type == .leftMouseUp { return onClick() }
                let now = NSEvent.mouseLocation
                if hypot(now.x - start.x, now.y - start.y) > 3 { return window.performDrag(with: event) }
            }
        }
    }
}
#endif
