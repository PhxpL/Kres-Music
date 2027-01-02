#if os(macOS)
import AppKit
import SwiftUI

// MARK: - Shared Scroll-Wheel Monitor Hub (1 AppKit monitor instead of 1 per visible row)

@MainActor
private final class ScrollWheelMonitorHub {
    static let shared = ScrollWheelMonitorHub()

    private struct Entry {
        let id: UUID
        let priority: Int
        var handler: @MainActor (NSEvent) -> NSEvent?
    }

    private var entries: [Entry] = []
    private var monitor: Any?

    func register(id: UUID, priority: Int, handler: @escaping @MainActor (NSEvent) -> NSEvent?) {
        if let idx = entries.firstIndex(where: { $0.id == id }) {
            entries[idx].handler = handler
        } else {
            entries.append(Entry(id: id, priority: priority, handler: handler))
            entries.sort { $0.priority > $1.priority }
        }
        ensureMonitor()
    }

    func updateIfRegistered(id: UUID, handler: @escaping @MainActor (NSEvent) -> NSEvent?) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].handler = handler
    }

    func unregister(id: UUID) {
        entries.removeAll { $0.id == id }
        if entries.isEmpty, let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private func ensureMonitor() {
        guard monitor == nil, !entries.isEmpty else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            var current: NSEvent? = event
            for entry in self.entries {
                guard let ev = current else { return nil }
                current = entry.handler(ev)
            }
            return current
        }
    }
}

// MARK: - Two-Finger Horizontal Trackpad Swipe to Skip

private struct TrackpadSwipeSkipModifier: ViewModifier {
    let enabled: Bool
    let reduceMotion: Bool
    let onNext: () -> Void
    let onPrevious: () -> Void

    @State private var isHovered = false
    @State private var rawDeltaX: CGFloat = 0
    @State private var visualOffsetX: CGFloat = 0
    @State private var crossedThreshold = false
    @State private var gestureConsumed = false
    @State private var handlerID = UUID()

    private let triggerThreshold: CGFloat = 52
    private let maxVisualDrift: CGFloat = 34

    func body(content: Content) -> some View {
        let _ = syncHoveredHandler() // swiftlint:disable:this redundant_discardable_let
        content
            .offset(x: reduceMotion ? 0 : visualOffsetX)
            .overlay(alignment: .leading) {
                if visualOffsetX > 8 {
                    swipeIndicator(systemImage: "backward.fill", progress: min(1, abs(visualOffsetX) / 22))
                        .padding(.leading, 10)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .trailing) {
                if visualOffsetX < -8 {
                    swipeIndicator(systemImage: "forward.fill", progress: min(1, abs(visualOffsetX) / 22))
                        .padding(.trailing, 10)
                        .transition(.opacity)
                }
            }
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    ScrollWheelMonitorHub.shared.register(id: handlerID, priority: 20, handler: makeScrollHandler())
                } else {
                    ScrollWheelMonitorHub.shared.unregister(id: handlerID)
                    if visualOffsetX != 0 {
                        resetVisual()
                    }
                }
            }
            .onDisappear {
                isHovered = false
                ScrollWheelMonitorHub.shared.unregister(id: handlerID)
            }
    }

    @ViewBuilder
    private func swipeIndicator(systemImage: String, progress: CGFloat) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(
                Circle()
                    .fill(Color.white.opacity(crossedThreshold ? 0.28 : 0.14))
            )
            .scaleEffect(reduceMotion ? 1.0 : (crossedThreshold ? 1.08 : (0.82 + 0.18 * progress)))
            .opacity(Double(progress))
            .allowsHitTesting(false)
    }

    @MainActor
    private func syncHoveredHandler() {
        if isHovered {
            ScrollWheelMonitorHub.shared.updateIfRegistered(id: handlerID, handler: makeScrollHandler())
        }
    }

    @MainActor
    private func makeScrollHandler() -> @MainActor (NSEvent) -> NSEvent? {
        { event in
            guard enabled, isHovered else { return event }
            // Only respond to precise two-finger trackpad gestures (ignore inertia momentum so 1 swipe = 1 skip)
            guard event.hasPreciseScrollingDeltas else { return event }
            if !event.momentumPhase.isEmpty {
                return event
            }

            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY

            switch event.phase {
            case .began:
                rawDeltaX = 0
                crossedThreshold = false
                gestureConsumed = false
            case .changed:
                guard !gestureConsumed else { return nil }
                // Require clearly horizontal intent so vertical scrolling stays untouched
                if abs(dx) > abs(dy) * 1.25 || abs(rawDeltaX) > 10 {
                    rawDeltaX += dx
                    let damped = RushGesturePhysics.rubberBand(rawDeltaX, limit: maxVisualDrift)
                    visualOffsetX = damped

                    let nowCrossed = abs(rawDeltaX) >= triggerThreshold
                    if nowCrossed && !crossedThreshold {
                        crossedThreshold = true
                        RushHaptics.alignment()
                    } else if !nowCrossed && crossedThreshold {
                        crossedThreshold = false
                    }
                    return nil
                }
            case .ended, .cancelled:
                let finalDelta = rawDeltaX
                let didTrigger = !gestureConsumed && abs(finalDelta) >= triggerThreshold
                if didTrigger {
                    gestureConsumed = true
                    if finalDelta < 0 {
                        onNext()
                    } else {
                        onPrevious()
                    }
                }
                resetVisual()
                if abs(finalDelta) > 10 {
                    return nil
                }
            default:
                break
            }
            return event
        }
    }

    @MainActor
    private func resetVisual() {
        rawDeltaX = 0
        crossedThreshold = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.34, dampingFraction: 0.80)) {
            visualOffsetX = 0
        }
    }
}

// MARK: - Two-Finger Scroll Wheel Volume Control with Force Touch Detents

private struct ScrollWheelVolumeModifier: ViewModifier {
    @Binding var volume: Float
    let sensitivity: Float

    @State private var isHovered = false
    @State private var handlerID = UUID()

    func body(content: Content) -> some View {
        let _ = syncHoveredHandler() // swiftlint:disable:this redundant_discardable_let
        content
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    ScrollWheelMonitorHub.shared.register(id: handlerID, priority: 30, handler: makeScrollHandler())
                } else {
                    ScrollWheelMonitorHub.shared.unregister(id: handlerID)
                }
            }
            .onDisappear {
                isHovered = false
                ScrollWheelMonitorHub.shared.unregister(id: handlerID)
            }
    }

    @MainActor
    private func syncHoveredHandler() {
        if isHovered {
            ScrollWheelMonitorHub.shared.updateIfRegistered(id: handlerID, handler: makeScrollHandler())
        }
    }

    @MainActor
    private func makeScrollHandler() -> @MainActor (NSEvent) -> NSEvent? {
        { event in
            guard isHovered else { return event }
            let dy = event.scrollingDeltaY
            let dx = event.scrollingDeltaX
            // Only capture vertical scroll so horizontal trackpad swipes still work
            guard abs(dy) > abs(dx) * 1.15, abs(dy) > 0.1 else { return event }

            let scale: Float = event.hasPreciseScrollingDeltas ? sensitivity : (sensitivity * 4.5)
            let oldVal = Double(volume)
            let delta = Float(dy) * scale
            let next = min(1.0, max(0.0, volume + delta))
            if next != volume {
                volume = next
                let newVal = Double(next)
                RushHaptics.fireIfCrossedDetent(from: oldVal, to: newVal, detents: [0.0, 0.5, 1.0], tolerance: 0.012)
            }
            return nil
        }
    }
}

// MARK: - Two Fingers on the Record

private struct ScrollWheelScratchModifier: ViewModifier {
    let isEnabled: Bool
    let onScroll: @MainActor (ScratchScroll) -> Void

    @State private var handlerID = UUID()
    @State private var touch = Touch()

    /// Kept outside of the view's state changes: it follows every event.
    @MainActor
    private final class Touch {
        var isScratching = false
    }

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                if hovering, isEnabled {
                    ScrollWheelMonitorHub.shared.register(id: handlerID, priority: 40, handler: handle)
                } else {
                    leave()
                }
            }
            .onDisappear { leave() }
    }

    private func leave() {
        ScrollWheelMonitorHub.shared.unregister(id: handlerID)
        end()
    }

    private func end() {
        guard touch.isScratching else { return }
        touch.isScratching = false
        onScroll(.ended)
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        // A mouse wheel has no fingers to lift, and what rolls on after the fingers left is not a hand.
        guard event.hasPreciseScrollingDeltas else { return event }
        guard event.momentumPhase == [] else { return touch.isScratching ? nil : event }
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            guard touch.isScratching else { return event }
            end()
            return nil
        }
        let dy = event.scrollingDeltaY
        if !touch.isScratching {
            // Sideways still skips to another song.
            guard event.phase.contains(.changed), abs(dy) > abs(event.scrollingDeltaX) * 1.15 else { return event }
            touch.isScratching = true
            onScroll(.began)
        }
        onScroll(.moved(-dy))
        return nil
    }
}

// MARK: - Two-Finger Trackpad Swipe on a Row

private struct TrackpadRowSwipeModifier: ViewModifier {
    @Binding var offset: CGFloat
    let onDrag: (CGFloat) -> Void
    let onEnd: (CGFloat) -> Void
    let onCancel: () -> Void

    @State private var isHovered = false
    @State private var rawDeltaX: CGFloat = 0
    @State private var handlerID = UUID()

    func body(content: Content) -> some View {
        let _ = syncHoveredHandler() // swiftlint:disable:this redundant_discardable_let
        content
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    ScrollWheelMonitorHub.shared.register(id: handlerID, priority: 10, handler: makeScrollHandler())
                } else {
                    ScrollWheelMonitorHub.shared.unregister(id: handlerID)
                    if offset != 0 {
                        rawDeltaX = 0
                        onCancel()
                    }
                }
            }
            .onDisappear {
                isHovered = false
                ScrollWheelMonitorHub.shared.unregister(id: handlerID)
            }
    }

    private func syncHoveredHandler() {
        if isHovered {
            ScrollWheelMonitorHub.shared.updateIfRegistered(id: handlerID, handler: makeScrollHandler())
        }
    }

    private func makeScrollHandler() -> @MainActor (NSEvent) -> NSEvent? {
        { event in
            guard isHovered, event.hasPreciseScrollingDeltas else { return event }
            if !event.momentumPhase.isEmpty { return event }

            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY

            switch event.phase {
            case .began:
                rawDeltaX = 0
            case .changed:
                if abs(dx) > abs(dy) * 1.35 || abs(rawDeltaX) > 10 {
                    rawDeltaX += dx
                    onDrag(rawDeltaX)
                    return nil
                }
            case .ended, .cancelled:
                let finalX = rawDeltaX
                rawDeltaX = 0
                if abs(finalX) > 10 {
                    onEnd(finalX)
                    return nil
                } else if offset != 0 {
                    onCancel()
                }
            default:
                break
            }
            return event
        }
    }
}

// MARK: - Spacebar Play/Pause Monitor (Ignored when typing in any text field)

private struct SpacebarPlayPauseModifier: ViewModifier {
    let onToggle: () -> Void
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard event.keyCode == 49 else { return event } // Spacebar
                    let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
                    guard mods.isEmpty else { return event }
                    let targetWindow = event.window ?? NSApp.keyWindow
                    if targetWindow?.isSheet == true || targetWindow?.attachedSheet != nil {
                        return event
                    }
                    if let responder = targetWindow?.firstResponder {
                        if responder is NSText || responder is NSTextField {
                            return event
                        }
                        let typeName = String(describing: type(of: responder))
                        if typeName.contains("WK") {
                            return event
                        }
                    }
                    Task { @MainActor in
                        onToggle()
                    }
                    return nil
                }
            }
            .onDisappear {
                if let monitor {
                    NSEvent.removeMonitor(monitor)
                    self.monitor = nil
                }
            }
    }
}

private struct EscapeKeyModifier: ViewModifier {
    let onEscape: @MainActor () -> Bool
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard event.keyCode == 53 else { return event } // Escape
                    let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
                    guard mods.isEmpty else { return event }
                    let targetWindow = event.window ?? NSApp.keyWindow
                    guard let mainWindow = MainWindow.current, targetWindow === mainWindow else {
                        return event
                    }
                    if mainWindow.isSheet || mainWindow.attachedSheet != nil {
                        return event
                    }
                    if mainWindow.childWindows?.contains(where: {
                        $0.isVisible && String(describing: type(of: $0)).contains("Popover")
                    }) == true {
                        return event
                    }
                    if let responder = mainWindow.firstResponder {
                        if responder is NSText || responder is NSTextField {
                            return event
                        }
                        if String(describing: type(of: responder)).contains("WK") {
                            return event
                        }
                    }
                    let handled = MainActor.assumeIsolated {
                        onEscape()
                    }
                    return handled ? nil : event
                }
            }
            .onDisappear {
                if let monitor {
                    NSEvent.removeMonitor(monitor)
                    self.monitor = nil
                }
            }
    }
}

// MARK: - Two-Finger Trackpad Swipe Back / Forward Navigation

/// The directions in which the shelf under the pointer can still scroll sideways.
@MainActor
struct HorizontalScrollRoom: Equatable {
    var towardStart = false
    var towardEnd = false

    init() {}

    /// SwiftUI scroll views are backed by `NSScrollView`, so the shelf is found by position.
    init(under point: NSPoint, in root: NSView?) {
        guard let root, !root.isHiddenOrHasHiddenAncestor,
              root.convert(root.visibleRect, to: nil).contains(point) else { return }
        if let scrollView = root as? NSScrollView, let document = scrollView.documentView {
            let visible = scrollView.documentVisibleRect
            towardStart = visible.minX > document.frame.minX + 1
            towardEnd = visible.maxX < document.frame.maxX - 1
        }
        for child in root.subviews {
            let inner = HorizontalScrollRoom(under: point, in: child)
            towardStart = towardStart || inner.towardStart
            towardEnd = towardEnd || inner.towardEnd
        }
    }
}

private struct TrackpadSwipeNavigateModifier: ViewModifier {
    let canGoBack: Bool
    let canGoForward: Bool
    let reduceMotion: Bool
    let onBack: () -> Void
    let onForward: () -> Void

    @MainActor
    private final class ShelfRoomCache {
        var checked = false
        var room = HorizontalScrollRoom()

        func reset() {
            checked = false
            room = HorizontalScrollRoom()
        }

        func resolve(for event: NSEvent) -> HorizontalScrollRoom {
            if !checked {
                checked = true
                room = HorizontalScrollRoom(under: event.locationInWindow, in: event.window?.contentView)
            }
            return room
        }
    }

    @State private var isHovered = false
    @State private var rawDeltaX: CGFloat = 0
    @State private var crossedThreshold = false
    @State private var shelfRoomCache = ShelfRoomCache()
    @State private var handlerID = UUID()

    private let triggerThreshold: CGFloat = 78

    func body(content: Content) -> some View {
        let _ = syncHoveredHandler() // swiftlint:disable:this redundant_discardable_let
        content
            .overlay(alignment: .leading) {
                if rawDeltaX > 14 && canGoBack {
                    navEdgePill(systemImage: "chevron.left", progress: min(1, rawDeltaX / triggerThreshold))
                        .padding(.leading, 14)
                }
            }
            .overlay(alignment: .trailing) {
                if rawDeltaX < -14 && canGoForward {
                    navEdgePill(systemImage: "chevron.right", progress: min(1, -rawDeltaX / triggerThreshold))
                        .padding(.trailing, 14)
                }
            }
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    ScrollWheelMonitorHub.shared.register(id: handlerID, priority: 0, handler: makeScrollHandler())
                } else {
                    ScrollWheelMonitorHub.shared.unregister(id: handlerID)
                    rawDeltaX = 0
                    crossedThreshold = false
                }
            }
            .onDisappear {
                isHovered = false
                ScrollWheelMonitorHub.shared.unregister(id: handlerID)
            }
    }

    private func navEdgePill(systemImage: String, progress: CGFloat) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(Circle().fill(Color.white.opacity(crossedThreshold ? 0.28 : 0.14)))
            .scaleEffect(reduceMotion ? 1.0 : (crossedThreshold ? 1.08 : (0.84 + 0.16 * progress)))
            .opacity(Double(progress))
            .allowsHitTesting(false)
    }

    @MainActor
    private func syncHoveredHandler() {
        if isHovered {
            ScrollWheelMonitorHub.shared.updateIfRegistered(id: handlerID, handler: makeScrollHandler())
        }
    }

    @MainActor
    private func makeScrollHandler() -> @MainActor (NSEvent) -> NSEvent? {
        { event in
            guard isHovered, canGoBack || canGoForward, event.hasPreciseScrollingDeltas else { return event }
            if !event.momentumPhase.isEmpty { return event }
            let dx = event.scrollingDeltaX
            let dy = event.scrollingDeltaY

            switch event.phase {
            case .began:
                rawDeltaX = 0
                crossedThreshold = false
                // Defer the NSView hierarchy walk until we actually detect a horizontal swipe.
                shelfRoomCache.reset()
            case .changed:
                guard abs(dx) > abs(dy) * 1.6 || abs(rawDeltaX) > 14 else { return event }
                let shelfRoom = shelfRoomCache.resolve(for: event)
                let candidate = rawDeltaX + dx
                // A shelf that can still scroll that way owns the swipe.
                if (candidate > 0 && canGoBack && !shelfRoom.towardStart)
                    || (candidate < 0 && canGoForward && !shelfRoom.towardEnd) {
                    rawDeltaX = candidate
                    let nowCrossed = abs(rawDeltaX) >= triggerThreshold
                    if nowCrossed && !crossedThreshold {
                        crossedThreshold = true
                        RushHaptics.alignment()
                    } else if !nowCrossed && crossedThreshold {
                        crossedThreshold = false
                    }
                }
            case .ended, .cancelled:
                let finalX = rawDeltaX
                rawDeltaX = 0
                crossedThreshold = false
                if finalX >= triggerThreshold && canGoBack {
                    onBack()
                    return nil
                } else if finalX <= -triggerThreshold && canGoForward {
                    onForward()
                    return nil
                }
            default:
                break
            }
            return event
        }
    }
}

// MARK: - View Extensions

extension View {
    func trackpadSwipeSkip(
        enabled: Bool = true,
        reduceMotion: Bool = false,
        onNext: @escaping () -> Void,
        onPrevious: @escaping () -> Void
    ) -> some View {
        modifier(
            TrackpadSwipeSkipModifier(
                enabled: enabled,
                reduceMotion: reduceMotion,
                onNext: onNext,
                onPrevious: onPrevious
            )
        )
    }

    /// The trackpad half of a row's swipe actions. A finger or a mouse drag works without it.
    func trackpadRowSwipe(
        offset: Binding<CGFloat>,
        onDrag: @escaping (CGFloat) -> Void,
        onEnd: @escaping (CGFloat) -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        modifier(TrackpadRowSwipeModifier(offset: offset, onDrag: onDrag, onEnd: onEnd, onCancel: onCancel))
    }

    func scrollWheelVolume(
        volume: Binding<Float>,
        sensitivity: Float = 0.0045
    ) -> some View {
        modifier(ScrollWheelVolumeModifier(volume: volume, sensitivity: sensitivity))
    }

    /// Two fingers up or down on the trackpad, from the first touch to the last.
    func scrollWheelScratch(isEnabled: Bool, onScroll: @escaping @MainActor (ScratchScroll) -> Void) -> some View {
        modifier(ScrollWheelScratchModifier(isEnabled: isEnabled, onScroll: onScroll))
    }

    func spacebarPlayPause(onToggle: @escaping () -> Void) -> some View {
        modifier(SpacebarPlayPauseModifier(onToggle: onToggle))
    }

    func escapeKeyHandler(onEscape: @escaping @MainActor () -> Bool) -> some View {
        modifier(EscapeKeyModifier(onEscape: onEscape))
    }

    func trackpadSwipeNavigate(
        canGoBack: Bool,
        canGoForward: Bool,
        reduceMotion: Bool = false,
        onBack: @escaping () -> Void,
        onForward: @escaping () -> Void
    ) -> some View {
        modifier(
            TrackpadSwipeNavigateModifier(
                canGoBack: canGoBack,
                canGoForward: canGoForward,
                reduceMotion: reduceMotion,
                onBack: onBack,
                onForward: onForward
            )
        )
    }
}
#endif
