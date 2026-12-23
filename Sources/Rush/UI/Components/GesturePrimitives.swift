import AppKit
import SwiftUI

// MARK: - Native Force Touch Haptics

enum RushHaptics {
    @MainActor
    static func alignment() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    @MainActor
    static func levelChange() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }

    @MainActor
    static func generic() {
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }

    /// Fires an `.alignment` haptic tick when `value` crosses or lands on any detent in `detents`.
    @MainActor
    static func fireIfCrossedDetent(
        from oldValue: Double,
        to newValue: Double,
        detents: [Double],
        tolerance: Double = 0.015
    ) {
        for detent in detents {
            let wasNear = abs(oldValue - detent) <= tolerance
            let isNear = abs(newValue - detent) <= tolerance
            let crossed = (oldValue < detent && newValue > detent) || (oldValue > detent && newValue < detent)
            if (isNear && !wasNear) || crossed {
                alignment()
                return
            }
        }
    }
}

// MARK: - Rubber-Band Physics (Apple Fluid Interface formula)

enum RushGesturePhysics {
    /// Apple-style asymptotic rubber-band function: `f(x) = (1 - 1 / ((|x| * c / d) + 1)) * d`
    static func rubberBand(_ value: CGFloat, limit: CGFloat, coefficient: CGFloat = 0.55) -> CGFloat {
        guard limit > 0 else { return 0 }
        let absVal = abs(value)
        let damped = (1.0 - (1.0 / ((absVal * coefficient / limit) + 1.0))) * limit
        return value >= 0 ? damped : -damped
    }
}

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

// MARK: - Pure-SwiftUI ScrollView-Compatible Swipe Action Row

struct RushSwipeActionConfig {
    let title: LocalizedStringKey
    let systemImage: String
    let tint: Color
    let action: () -> Void
}

/// Pure-SwiftUI swipe-to-trigger row (works inside `ScrollView` + `LazyVStack` on macOS).
/// Supports both horizontal drag and precise two-finger trackpad horizontal swipe with rubber-band physics.
struct RushSwipeActionRow<Content: View>: View {
    let leading: RushSwipeActionConfig?
    let trailing: RushSwipeActionConfig?
    let reduceMotion: Bool
    @ViewBuilder let content: () -> Content

    @State private var offsetX: CGFloat = 0
    @State private var isHovered = false
    @State private var rawTrackpadX: CGFloat = 0
    @State private var crossedThreshold = false
    @State private var handlerID = UUID()

    private let triggerThreshold: CGFloat = 66
    private let maxOffset: CGFloat = 92

    var body: some View {
        let _ = syncHoveredHandler() // swiftlint:disable:this redundant_discardable_let
        ZStack {
            // Revealed action backdrop
            HStack(spacing: 0) {
                if let leading, offsetX > 2 {
                    actionPill(config: leading, progress: min(1, offsetX / triggerThreshold))
                        .padding(.leading, 8)
                }
                Spacer(minLength: 0)
                if let trailing, offsetX < -2 {
                    actionPill(config: trailing, progress: min(1, -offsetX / triggerThreshold))
                        .padding(.trailing, 8)
                }
            }

            content()
                .offset(x: offsetX)
        }
        .clipped()
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                ScrollWheelMonitorHub.shared.register(id: handlerID, priority: 10, handler: makeScrollHandler())
            } else {
                ScrollWheelMonitorHub.shared.unregister(id: handlerID)
                if offsetX != 0 {
                    snapBack()
                }
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 22, coordinateSpace: .local)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard abs(dx) > abs(dy) * 1.5 else { return }
                    applyRawOffset(dx)
                }
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if abs(dx) > abs(dy) * 1.2 || offsetX != 0 {
                        commitIfCrossed(raw: dx)
                    }
                }
        )
        .onDisappear {
            isHovered = false
            ScrollWheelMonitorHub.shared.unregister(id: handlerID)
        }
    }

    @ViewBuilder
    private func actionPill(config: RushSwipeActionConfig, progress: CGFloat) -> some View {
        HStack(spacing: 5) {
            Image(systemName: config.systemImage)
                .font(.system(size: 12, weight: .bold))
            if progress > 0.55 {
                Text(config.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            Capsule()
                .fill(config.tint.opacity(crossedThreshold ? 0.95 : 0.72))
        )
        .scaleEffect(crossedThreshold ? 1.06 : (0.86 + 0.14 * progress))
        .opacity(Double(min(1, progress * 1.4)))
    }

    private func applyRawOffset(_ raw: CGFloat) {
        if raw > 0 && leading == nil {
            offsetX = 0
            return
        }
        if raw < 0 && trailing == nil {
            offsetX = 0
            return
        }
        offsetX = RushGesturePhysics.rubberBand(raw, limit: maxOffset)
        let nowCrossed = abs(raw) >= triggerThreshold
        if nowCrossed && !crossedThreshold {
            crossedThreshold = true
            RushHaptics.alignment()
        } else if !nowCrossed && crossedThreshold {
            crossedThreshold = false
        }
    }

    private func commitIfCrossed(raw: CGFloat) {
        if raw >= triggerThreshold, let leading {
            leading.action()
        } else if raw <= -triggerThreshold, let trailing {
            trailing.action()
        }
        snapBack()
    }

    private func snapBack() {
        rawTrackpadX = 0
        crossedThreshold = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.32, dampingFraction: 0.82)) {
            offsetX = 0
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
                rawTrackpadX = 0
                crossedThreshold = false
            case .changed:
                if abs(dx) > abs(dy) * 1.35 || abs(rawTrackpadX) > 10 {
                    rawTrackpadX += dx
                    applyRawOffset(rawTrackpadX)
                    return nil
                }
            case .ended, .cancelled:
                let finalX = rawTrackpadX
                if abs(finalX) > 10 {
                    commitIfCrossed(raw: finalX)
                    return nil
                } else if offsetX != 0 {
                    snapBack()
                }
            default:
                break
            }
            return event
        }
    }
}

// MARK: - Player bar that makes room while a page scrolls

private struct PagePosition: Equatable {
    let offset: CGFloat
    let furthest: CGFloat
}

private struct ShrinksPlayerBarModifier: ViewModifier {
    @Environment(AppState.self) private var appState

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: PagePosition.self) { page in
            PagePosition(
                offset: (page.contentOffset.y + page.contentInsets.top).rounded(),
                furthest: (page.contentSize.height + page.contentInsets.top + page.contentInsets.bottom - page.containerSize.height).rounded()
            )
        } action: { _, page in
            appState.pageScrolled(to: page.offset, furthest: page.furthest)
        }
    }
}

extension View {
    /// For the main scroll view of a page: the player bar becomes small on the way down.
    func shrinksPlayerBar() -> some View {
        modifier(ShrinksPlayerBarModifier())
    }
}

// MARK: - Native macOS Pull-to-Refresh ScrollView

/// ScrollView with native macOS overscroll pull-to-refresh, Liquid Glass status pill,
/// and Force Touch haptic detent when pulled past the refresh threshold.
struct RushPullToRefreshScrollView<Content: View>: View {
    let isRefreshing: Bool
    let onRefresh: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @State private var pullDistance: CGFloat = 0
    @State private var isArmed: Bool = false
    @State private var isInteracting: Bool = false
    @State private var showRefreshingPill: Bool = false

    private let threshold: CGFloat = 24

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let hasSongColor = appState.engine.currentTrack != nil && appState.songReactiveBackdropEnabled
        let progress = min(1.0, max(0.0, pullDistance / threshold))
        let visible = showRefreshingPill || isRefreshing || pullDistance > 3

        ZStack(alignment: .top) {
            ScrollView {
                content()
            }
            .shrinksPlayerBar()
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                max(0, -(geo.contentOffset.y + geo.contentInsets.top))
            } action: { _, newPull in
                pullDistance = newPull
                if !isRefreshing && !showRefreshingPill {
                    if newPull >= threshold && !isArmed {
                        isArmed = true
                        RushHaptics.alignment()
                    } else if newPull < threshold * 0.65 && isArmed {
                        if isInteracting {
                            // User pulled back up before releasing — disarm cleanly
                            isArmed = false
                        } else {
                            // Fallback trigger for devices/gestures that spring back without an `.interacting` phase
                            triggerRefresh()
                        }
                    }
                }
            }
            .onScrollPhaseChange { oldPhase, newPhase in
                isInteracting = (newPhase == .interacting)
                if oldPhase == .interacting && newPhase != .interacting && isArmed && !isRefreshing {
                    triggerRefresh()
                } else if newPhase == .idle && !isRefreshing {
                    isArmed = false
                }
            }

            if visible {
                HStack(spacing: 8) {
                    if isRefreshing || showRefreshingPill {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.82)
                        Text("Refreshing…")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                    } else {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(isArmed ? (hasSongColor ? appState.palette.accent : .white) : .white.opacity(0.80))
                            .rotationEffect(.degrees(isArmed ? 180 : 0))
                            .animation(reduceMotion ? .none : .spring(response: 0.24, dampingFraction: 0.78), value: isArmed)

                        Text(isArmed ? "Release to refresh" : "Pull to refresh")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(isArmed ? 0.96 : 0.78))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .rustGlassMaterial(
                    hasSongColor ? .regular : .clear,
                    in: Capsule(),
                    tint: hasSongColor ? appState.palette.subtleGlassTint : nil,
                    interactive: false,
                    reduceTransparency: reduceTransparency,
                    castsShadow: true
                )
                .padding(.top, 10)
                .scaleEffect((isRefreshing || showRefreshingPill) ? 1.0 : (0.86 + 0.14 * progress))
                .opacity((isRefreshing || showRefreshingPill) ? 1.0 : Double(min(1.0, progress * 1.35)))
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .move(edge: .top)))
                .zIndex(5)
            }
        }
        .onChange(of: isRefreshing) { _, refreshing in
            if !refreshing && showRefreshingPill {
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.30, dampingFraction: 0.85)) {
                    showRefreshingPill = false
                }
            }
        }
    }

    private func triggerRefresh() {
        isArmed = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.28, dampingFraction: 0.82)) {
            showRefreshingPill = true
        }
        RushHaptics.generic()
        onRefresh()
        // Auto-clear local spinner pill after a brief minimum visibility if the page refresh finishes synchronously
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            if !isRefreshing {
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.30, dampingFraction: 0.85)) {
                    showRefreshingPill = false
                }
            }
        }
    }
}

// MARK: - Hold-to-Seek Transport Button (Tap = Skip, Hold = Continuous Rewind / Fast-Forward)

struct RushHoldSeekButton<Label: View>: View {
    var helpText: LocalizedStringKey?
    let onTap: () -> Void
    let onHoldStep: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var isHovered = false
    @State private var isPressed = false
    @State private var didHoldSeek = false
    @State private var holdTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }

    var body: some View {
        let base = label()
            .background {
                let alpha = (isHovered ? 0.08 : 0.0) + (isPressed ? 0.14 : 0.0)
                Circle()
                    .fill(Color.white.opacity(alpha))
                    .overlay {
                        if isHovered || isPressed {
                            Circle()
                                .strokeBorder(Color.white.opacity(isPressed ? 0.28 : 0.14), lineWidth: 0.65)
                        }
                    }
            }
            .scaleEffect(reduceMotion ? 1.0 : (isPressed ? 1.06 : (isHovered ? 1.015 : 1.0)))
            .animation(
                isPressed
                    ? RustGlassTuning.pressDown(reduceMotion: reduceMotion)
                    : RustGlassTuning.pressRelease(reduceMotion: reduceMotion),
                value: isPressed
            )
            .onHover { hovering in
                withAnimation(RustGlassTuning.snap(reduceMotion: reduceMotion)) {
                    isHovered = hovering
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPressed else { return }
                        isPressed = true
                        didHoldSeek = false
                        holdTask?.cancel()
                        holdTask = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(340))
                            guard !Task.isCancelled else { return }
                            didHoldSeek = true
                            RushHaptics.alignment()
                            while !Task.isCancelled {
                                onHoldStep()
                                try? await Task.sleep(for: .milliseconds(160))
                            }
                        }
                    }
                    .onEnded { value in
                        holdTask?.cancel()
                        holdTask = nil
                        isPressed = false
                        let stayedInside = abs(value.translation.width) < 36 && abs(value.translation.height) < 36
                        if !didHoldSeek && stayedInside {
                            onTap()
                        }
                        didHoldSeek = false
                    }
            )
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap() }
            .onDisappear {
                holdTask?.cancel()
                holdTask = nil
            }

        if let helpText {
            base.iconHelp(helpText)
        } else {
            base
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

    @State private var isHovered = false
    @State private var rawDeltaX: CGFloat = 0
    @State private var crossedThreshold = false
    @State private var shelfRoom = HorizontalScrollRoom()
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
                shelfRoom = HorizontalScrollRoom(under: event.locationInWindow, in: event.window?.contentView)
            case .changed:
                guard abs(dx) > abs(dy) * 1.6 || abs(rawDeltaX) > 14 else { return event }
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

    func scrollWheelVolume(
        volume: Binding<Float>,
        sensitivity: Float = 0.0045
    ) -> some View {
        modifier(ScrollWheelVolumeModifier(volume: volume, sensitivity: sensitivity))
    }

    func spacebarPlayPause(onToggle: @escaping () -> Void) -> some View {
        modifier(SpacebarPlayPauseModifier(onToggle: onToggle))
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
