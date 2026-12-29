import AVFoundation
import RushCore
import SwiftUI

#if os(macOS)
import AppKit
#endif

/// Coordinates active ambient-video surfaces (`"immersive"`, `"lockscreen"`) so closing one
/// never disables the shared live video track while another surface is still visible.
@MainActor
final class StationAmbientVideoCoordinator {
    static let shared = StationAmbientVideoCoordinator()
    private var activeSurfaces: Set<String> = []

    func setActive(_ active: Bool, for surface: String, engine: DualDeckAudioEngine) {
        if active {
            activeSurfaces.insert(surface)
        } else {
            activeSurfaces.remove(surface)
        }
        engine.setStationAmbientVideoActive(!activeSurfaces.isEmpty)
    }
}

/// Low-light ambient live video backdrop bound directly to the active deck's `AVPlayer`.
/// Uses a single `AVPlayerLayer` with zero extra players or streams.
struct StationAmbientVideoView: View {
    let player: AVPlayer
    let isActive: Bool
    /// False for Lock Screen overlays, which macOS may report as covered or inactive.
    var pausesWhenCovered: Bool = true
    var onVisibilityChange: @MainActor (Bool) -> Void = { _ in }

    var body: some View {
        ZStack {
            #if os(macOS)
            StationAmbientVideoLayerHost(
                player: player,
                isActive: isActive,
                pausesWhenCovered: pausesWhenCovered,
                onVisibilityChange: onVisibilityChange
            )
            #endif

            // GPU-friendly low-light ambient scrim (avoids heavy multi-layer blur on live video).
            Color.black.opacity(0.66)

            RadialGradient(
                colors: [
                    Color.black.opacity(0.06),
                    Color.black.opacity(0.42)
                ],
                center: .center,
                startRadius: 120,
                endRadius: 900
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Compact pill badge indicating a live YouTube Station stream.
struct StationLiveBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color(red: 1.0, green: 0.23, blue: 0.19))
                .frame(width: 6.5, height: 6.5)
            Text("Station")
                .font(.kres(12, weight: .semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.56), in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(.white.opacity(0.16), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live station")
    }
}

#if os(macOS)
private struct StationAmbientVideoLayerHost: NSViewRepresentable {
    let player: AVPlayer
    let isActive: Bool
    let pausesWhenCovered: Bool
    let onVisibilityChange: @MainActor (Bool) -> Void

    func makeNSView(context: Context) -> StationAmbientVideoNSView {
        let view = StationAmbientVideoNSView()
        view.onVisibilityChange = onVisibilityChange
        view.update(player: player, isActive: isActive, pausesWhenCovered: pausesWhenCovered)
        return view
    }

    func updateNSView(_ view: StationAmbientVideoNSView, context: Context) {
        view.onVisibilityChange = onVisibilityChange
        view.update(player: player, isActive: isActive, pausesWhenCovered: pausesWhenCovered)
    }

    static func dismantleNSView(_ view: StationAmbientVideoNSView, coordinator: ()) {
        view.detach()
    }
}

@MainActor
private final class StationAmbientVideoNSView: NSView {
    private let videoLayer = AVPlayerLayer()
    private var readinessObserver: NSKeyValueObservation?
    private weak var observedWindow: NSWindow?
    private var isActive = false
    private var pausesWhenCovered = true
    private var isWindowVisible = true
    private weak var boundPlayer: AVPlayer?
    var onVisibilityChange: @MainActor (Bool) -> Void = { _ in }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        videoLayer.videoGravity = .resizeAspectFill
        videoLayer.backgroundColor = NSColor.clear.cgColor
        videoLayer.opacity = 0
        videoLayer.isHidden = true
        layer?.addSublayer(videoLayer)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleVisibilityNotification),
            name: NSApplication.didHideNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleVisibilityNotification),
            name: NSApplication.didUnhideNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleVisibilityNotification),
            name: NSApplication.didResignActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleVisibilityNotification),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observeWindow(window)
        refreshWindowVisibility()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = bounds
        CATransaction.commit()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func update(player: AVPlayer, isActive: Bool, pausesWhenCovered: Bool) {
        self.isActive = isActive
        self.pausesWhenCovered = pausesWhenCovered
        self.boundPlayer = player
        refreshWindowVisibility()
        applyLayerState()
    }

    func detach() {
        readinessObserver?.invalidate()
        readinessObserver = nil
        removeWindowObservers()
        NotificationCenter.default.removeObserver(self)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.opacity = 0
        videoLayer.isHidden = true
        videoLayer.player = nil
        CATransaction.commit()
        boundPlayer = nil
    }

    private func observeWindow(_ newWindow: NSWindow?) {
        if observedWindow === newWindow { return }
        removeWindowObservers()
        observedWindow = newWindow
        guard let newWindow else { return }

        let center = NotificationCenter.default
        center.addObserver(
            self,
            selector: #selector(handleVisibilityNotification),
            name: NSWindow.didChangeOcclusionStateNotification,
            object: newWindow
        )
        center.addObserver(
            self,
            selector: #selector(handleVisibilityNotification),
            name: NSWindow.didMiniaturizeNotification,
            object: newWindow
        )
        center.addObserver(
            self,
            selector: #selector(handleVisibilityNotification),
            name: NSWindow.didDeminiaturizeNotification,
            object: newWindow
        )
    }

    private func removeWindowObservers() {
        guard let observedWindow else { return }
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: observedWindow)
        center.removeObserver(self, name: NSWindow.didMiniaturizeNotification, object: observedWindow)
        center.removeObserver(self, name: NSWindow.didDeminiaturizeNotification, object: observedWindow)
        self.observedWindow = nil
    }

    @objc private func handleVisibilityNotification(_ notification: Notification) {
        refreshWindowVisibility()
    }

    private func refreshWindowVisibility() {
        let visible: Bool
        if !pausesWhenCovered {
            visible = true
        } else if let window {
            visible = !NSApp.isHidden
                && !window.isMiniaturized
                && window.occlusionState.contains(.visible)
        } else {
            visible = false
        }
        guard visible != isWindowVisible else { return }
        isWindowVisible = visible
        onVisibilityChange(visible)
        applyLayerState()
    }

    private func applyLayerState() {
        let shouldAttach = isActive && isWindowVisible
        guard shouldAttach, let player = boundPlayer else {
            readinessObserver?.invalidate()
            readinessObserver = nil
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            videoLayer.opacity = 0
            videoLayer.isHidden = true
            videoLayer.player = nil
            CATransaction.commit()
            return
        }

        if videoLayer.player !== player {
            videoLayer.player = player
            videoLayer.isHidden = false
            videoLayer.opacity = 0
            readinessObserver?.invalidate()
            readinessObserver = videoLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] _, _ in
                Task { @MainActor in
                    self?.updateLayerOpacity()
                }
            }
        } else {
            videoLayer.isHidden = false
            updateLayerOpacity()
        }
    }

    private func updateLayerOpacity() {
        let targetOpacity: Float = (isActive && isWindowVisible && videoLayer.isReadyForDisplay) ? 1 : 0
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.35)
        videoLayer.opacity = targetOpacity
        CATransaction.commit()
    }
}
#endif
