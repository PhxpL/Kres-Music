import SwiftUI

// MARK: - Delayed Hover (avoids hover animation storms while scrolling past cards on macOS)

/// Coalesces hover dwell timers across scrolling cards into a single reusable `DispatchWorkItem`,
/// avoiding per-card Swift concurrency `Task` allocations and clock timer churn during fast scrolls.
@MainActor
private final class DelayedHoverCoordinator {
    static let shared = DelayedHoverCoordinator()

    private var pendingID: UUID?
    private var pendingWork: DispatchWorkItem?

    func schedule(id: UUID, delayMs: Int, action: @escaping @MainActor () -> Void) {
        pendingWork?.cancel()
        pendingID = id
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.pendingID == id else { return }
                self.pendingID = nil
                self.pendingWork = nil
                action()
            }
        }
        pendingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delayMs), execute: work)
    }

    func cancel(id: UUID) {
        guard pendingID == id else { return }
        pendingWork?.cancel()
        pendingWork = nil
        pendingID = nil
    }
}

@MainActor
private final class HoverStateBox {
    let id = UUID()
    var isActive = false
}

private struct DelayedHoverModifier: ViewModifier {
    let delayMs: Int
    let action: (Bool) -> Void
    @State private var box = HoverStateBox()

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                if hovering {
                    DelayedHoverCoordinator.shared.schedule(id: box.id, delayMs: delayMs) {
                        box.isActive = true
                        action(true)
                    }
                } else {
                    DelayedHoverCoordinator.shared.cancel(id: box.id)
                    if box.isActive {
                        box.isActive = false
                        action(false)
                    }
                }
            }
            .onDisappear {
                DelayedHoverCoordinator.shared.cancel(id: box.id)
                if box.isActive {
                    box.isActive = false
                    action(false)
                }
            }
    }
}

extension View {
    /// Only reports hover after the pointer lingers briefly, so cards scrolling beneath
    /// a stationary cursor do not trigger hover animations or overlay creation.
    func onDelayedHover(delayMs: Int = 75, perform action: @escaping (Bool) -> Void) -> some View {
        modifier(DelayedHoverModifier(delayMs: delayMs, action: action))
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
    @State private var crossedThreshold = false
    /// The row's own tap must not fire when a swipe is let go.
    @State private var isSwiping = false
    /// Also falls back when the scroll view takes the touch over, which `onEnded` does not hear of.
    @GestureState private var isDragging = false

    private let triggerThreshold: CGFloat = 66
    private let maxOffset: CGFloat = 92

    var body: some View {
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
                .disabled(isSwiping)
                .offset(x: offsetX)
        }
        .clipped()
        .trackpadRowSwipe(offset: $offsetX, onDrag: applyRawOffset, onEnd: { commitIfCrossed(raw: $0) }, onCancel: snapBack)
        .simultaneousGesture(
            DragGesture(minimumDistance: 22, coordinateSpace: .local)
                .updating($isDragging) { _, state, _ in state = true }
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard abs(dx) > abs(dy) * 1.5 else { return }
                    isSwiping = true
                    applyRawOffset(dx)
                }
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if abs(dx) > abs(dy) * 1.2 || offsetX != 0 {
                        commitIfCrossed(raw: dx, velocity: value.velocity.width)
                    }
                }
        )
        .onChange(of: isDragging) { _, dragging in
            guard !dragging, isSwiping else { return }
            // A turn later, so that the button under the finger has already let go.
            Task { @MainActor in
                isSwiping = false
                if offsetX != 0 { snapBack() }
            }
        }
    }

    @ViewBuilder
    private func actionPill(config: RushSwipeActionConfig, progress: CGFloat) -> some View {
        HStack(spacing: 5) {
            Image(systemName: config.systemImage)
                .font(.system(size: 12, weight: .bold))
            if progress > 0.55 {
                Text(config.title)
                    .font(.kres(11, weight: .semibold))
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

    private func commitIfCrossed(raw: CGFloat, velocity: CGFloat = 0) {
        let canProject = velocity != 0 && abs(raw) >= triggerThreshold * 0.35
        let projected = canProject
            ? MotionStep.project(value: raw, velocity: velocity, decelerationRate: 0.990)
            : raw
        if (raw >= triggerThreshold || (raw > 0 && projected >= triggerThreshold)), let leading {
            leading.action()
        } else if (raw <= -triggerThreshold || (raw < 0 && projected <= -triggerThreshold)), let trailing {
            trailing.action()
        }
        snapBack()
    }

    private func snapBack() {
        crossedThreshold = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.32, dampingFraction: 0.82)) {
            offsetX = 0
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

    @ViewBuilder
    func body(content: Content) -> some View {
        if SystemDevice.isTouch {
            content.onScrollGeometryChange(for: PagePosition.self) { page in
                PagePosition(
                    offset: (page.contentOffset.y + page.contentInsets.top).rounded(),
                    furthest: (page.contentSize.height + page.contentInsets.top + page.contentInsets.bottom - page.containerSize.height).rounded()
                )
            } action: { _, page in
                appState.pageScrolled(to: page.offset, furthest: page.furthest)
            }
        } else {
            // The player bar never shrinks on macOS, so skip per-frame scroll geometry observation.
            content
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

/// Isolated observable state so pull-to-refresh updates re-render ONLY the floating pill,
/// never the `ScrollView` or its page content.
@MainActor
@Observable
private final class PullToRefreshModel {
    var pullDistance: CGFloat = 0
    var isArmed = false
    var showRefreshingPill = false
    @ObservationIgnored var isInteracting = false
}

/// ScrollView with native macOS overscroll pull-to-refresh, Liquid Glass status pill,
/// and Force Touch haptic detent when pulled past the refresh threshold.
struct RushPullToRefreshScrollView<Content: View>: View {
    let isRefreshing: Bool
    let onRefresh: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    @State private var model = PullToRefreshModel()

    private let threshold: CGFloat = 20
    private let pillRevealDeadzone: CGFloat = 6

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        ScrollView {
            content()
        }
        .shrinksPlayerBar()
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            let rawPull = -(geo.contentOffset.y + geo.contentInsets.top)
            // Collapse micro-bounce noise into 0 so normal scrolling triggers zero state updates.
            return rawPull <= pillRevealDeadzone ? 0 : rawPull.rounded()
        } action: { _, newPull in
            guard model.pullDistance != newPull else { return }
            model.pullDistance = newPull
            if !isRefreshing && !model.showRefreshingPill {
                if newPull >= threshold && !model.isArmed {
                    model.isArmed = true
                    RushHaptics.alignment()
                } else if newPull < threshold * 0.65 && model.isArmed {
                    if model.isInteracting {
                        model.isArmed = false
                    } else {
                        triggerRefresh()
                    }
                }
            }
        }
        .onScrollPhaseChange { oldPhase, newPhase in
            model.isInteracting = (newPhase == .interacting)
            if oldPhase == .interacting && newPhase != .interacting && model.isArmed && !isRefreshing {
                triggerRefresh()
            } else if newPhase == .idle && !isRefreshing {
                model.isArmed = false
            }
        }
        .overlay(alignment: .top) {
            PullToRefreshPill(
                model: model,
                isRefreshing: isRefreshing,
                threshold: threshold,
                deadzone: pillRevealDeadzone
            )
        }
        .onChange(of: isRefreshing) { _, refreshing in
            if !refreshing && model.showRefreshingPill {
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.30, dampingFraction: 0.85)) {
                    model.showRefreshingPill = false
                }
            }
        }
    }

    private func triggerRefresh() {
        model.isArmed = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.28, dampingFraction: 0.82)) {
            model.showRefreshingPill = true
        }
        RushHaptics.generic()
        onRefresh()
        // Auto-clear local spinner pill after a brief minimum visibility if the page refresh finishes synchronously
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            if !isRefreshing {
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.30, dampingFraction: 0.85)) {
                    model.showRefreshingPill = false
                }
            }
        }
    }
}

private struct PullToRefreshPill: View {
    let model: PullToRefreshModel
    let isRefreshing: Bool
    let threshold: CGFloat
    let deadzone: CGFloat

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let visible = model.showRefreshingPill || isRefreshing || model.pullDistance > deadzone
        if visible {
            let hasSongColor = appState.engine.currentTrack != nil && appState.songReactiveBackdropEnabled
            let progress = min(1.0, max(0.0, model.pullDistance / threshold))

            HStack(spacing: 8) {
                if isRefreshing || model.showRefreshingPill {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.82)
                    Text("Refreshing…")
                        .font(.kres(12, weight: .semibold))
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(model.isArmed ? (hasSongColor ? appState.palette.accent : .white) : .white.opacity(0.80))
                        .rotationEffect(.degrees(model.isArmed ? 180 : 0))
                        .animation(reduceMotion ? .none : .spring(response: 0.24, dampingFraction: 0.78), value: model.isArmed)

                    Text(model.isArmed ? "Release to refresh" : "Pull to refresh")
                        .font(.kres(12, weight: .medium))
                        .foregroundStyle(.white.opacity(model.isArmed ? 0.96 : 0.78))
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
            .chromeTextSize()
            .scaleEffect((isRefreshing || model.showRefreshingPill) ? 1.0 : (0.86 + 0.14 * progress))
            .opacity((isRefreshing || model.showRefreshingPill) ? 1.0 : Double(min(1.0, progress * 1.35)))
            .allowsHitTesting(false)
            .transition(.opacity.combined(with: .move(edge: .top)))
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
            .fingerSized()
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
