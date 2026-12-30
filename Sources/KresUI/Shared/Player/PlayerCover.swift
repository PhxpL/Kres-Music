import AVFoundation
import SwiftUI

/// The large cover of the full-screen player: the album's moving cover when it has one,
/// or the still picture, which can drift slowly so the screen is never frozen.
struct PlayerCover: View {
    let url: URL?
    let loop: URL?
    let size: CGFloat
    let isMoving: Bool
    let driftsWhenStill: Bool
    var pausesWhenCovered = true
    /// How far the moving cover is through its loop, from 0 to 1, told four times a second.
    var onLoopProgress: @MainActor (Double) -> Void = { _ in }

    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride
    @State private var bars = CoverBars.none

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }
    private var isDrifting: Bool { !reduceMotion && driftsWhenStill && isMoving && loop == nil }

    var body: some View {
        let driftAnimation: Animation? = reduceMotion
            ? nil
            : (isDrifting ? .easeInOut(duration: 14).repeatForever(autoreverses: true) : .easeOut(duration: 0.8))
        let loopAnimation: Animation? = reduceMotion ? nil : .easeOut(duration: 0.4)

        ArtworkImage(url: url, cornerRadius: 0, targetSize: size)
            .frame(width: size, height: size)
            // Only the drift repeats. A wider animation would also repeat a change of the cover's size.
            .animation(driftAnimation) { cover in
                cover.scaleEffect(isDrifting ? 1.09 : 1)
            }
            .overlay {
                if let loop {
                    LoopingVideo(
                        file: loop,
                        isPlaying: isMoving && !reduceMotion,
                        pausesWhenCovered: pausesWhenCovered,
                        onProgress: onLoopProgress
                    )
                    .id(loop)
                    .transition(.opacity)
                }
            }
            .animation(loopAnimation, value: loop)
            .mask {
                // A moving cover fills the square, whatever the still one looks like.
                CoverFade(size: size, bars: loop == nil ? bars : .none)
                    .animation(loopAnimation, value: loop)
            }
            .task(id: url) { await findBars() }
    }

    /// Asks for the same picture as `ArtworkImage`, so it is loaded only once.
    private func findBars() async {
        let pixelSize = ImageCache.bucketPixelSize(for: size, scale: displayScale)
        let image = await ImageCache.shared.image(for: url, maxPixelSize: pixelSize)
        var found = CoverBars.none
        if let image, let picture = image.pixels {
            found = await CoverBars.find(in: picture, scale: ArtworkImage.letterboxScale(url: url, imageSize: image.size))
        }
        // The next song's cover may already be on its way.
        guard !Task.isCancelled else { return }
        bars = found
    }
}

/// A silent video that repeats without a gap and without the controls of a video player.
struct LoopingVideo {
    let file: URL
    let isPlaying: Bool
    /// Off for a window over the lock screen, which macOS may count as covered.
    var pausesWhenCovered = true
    let onProgress: @MainActor (Double) -> Void

    @MainActor
    private func makeView() -> LoopingVideoView {
        let view = LoopingVideoView()
        view.onProgress = onProgress
        view.pausesWhenCovered = pausesWhenCovered
        view.load(file)
        view.isPlaying = isPlaying
        return view
    }
}

#if os(macOS)
extension LoopingVideo: NSViewRepresentable {
    func makeNSView(context: Context) -> LoopingVideoView { makeView() }
    func updateNSView(_ view: LoopingVideoView, context: Context) { view.isPlaying = isPlaying }
    static func dismantleNSView(_ view: LoopingVideoView, coordinator: ()) { view.stop() }
}
typealias PlatformView = NSView
#else
extension LoopingVideo: UIViewRepresentable {
    func makeUIView(context: Context) -> LoopingVideoView { makeView() }
    func updateUIView(_ view: LoopingVideoView, context: Context) { view.isPlaying = isPlaying }
    static func dismantleUIView(_ view: LoopingVideoView, coordinator: ()) { view.stop() }
}
typealias PlatformView = UIView
#endif

final class LoopingVideoView: PlatformView {
    private let player = AVQueuePlayer()
    private let videoLayer = AVPlayerLayer()
    private var looper: AVPlayerLooper?
    private var readiness: NSKeyValueObservation?
    private var clock: Any?
    var onProgress: @MainActor (Double) -> Void = { _ in }
    var pausesWhenCovered = true

    var isPlaying = false {
        didSet { if isPlaying != oldValue { applyPlayback() } }
    }

    /// Nobody sees it while the window is covered or the app is unfocused.
    private var isSeen = true {
        didSet { if isSeen != oldValue { applyPlayback() } }
    }

    private var isAppActive = true {
        didSet { if isAppActive != oldValue { applyPlayback() } }
    }

    func load(_ file: URL) {
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        // The song goes to the speaker or the television, never this.
        player.allowsExternalPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: file))

        clock = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, let length = self.player.currentItem?.duration.seconds, length > 0 else { return }
                self.onProgress(min(1, max(0, time.seconds / length)))
            }
        }

        videoLayer.player = player
        videoLayer.videoGravity = .resizeAspectFill
        // The still cover shows until the first frame is there.
        videoLayer.opacity = 0
        readiness = videoLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self, self.videoLayer.isReadyForDisplay else { return }
                self.videoLayer.opacity = 1
            }
        }
        #if os(macOS)
        wantsLayer = true
        layer?.addSublayer(videoLayer)
        isAppActive = NSApp?.isActive ?? true
        NotificationCenter.default.addObserver(
            self, selector: #selector(visibilityChanged), name: NSWindow.didChangeOcclusionStateNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(appActiveChanged), name: NSApplication.didBecomeActiveNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(appActiveChanged), name: NSApplication.didResignActiveNotification, object: nil
        )
        #else
        layer.addSublayer(videoLayer)
        isUserInteractionEnabled = false
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.willEnterForegroundNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged), name: name, object: nil)
        }
        #endif
    }

    func stop() {
        player.pause()
        if let clock { player.removeTimeObserver(clock) }
        clock = nil
        looper?.disableLooping()
        looper = nil
        readiness = nil
        videoLayer.player = nil
        NotificationCenter.default.removeObserver(self)
    }

    private func applyPlayback() {
        let allowedByFocus = isAppActive || !pausesWhenCovered
        if isPlaying && allowedByFocus && (isSeen || !pausesWhenCovered) {
            player.play()
        } else {
            player.pause()
        }
    }

    @objc private func appActiveChanged(_ notification: Notification) {
        #if os(macOS)
        isAppActive = notification.name == NSApplication.didBecomeActiveNotification
        #endif
    }

    @objc private func visibilityChanged(_ notification: Notification) {
        #if os(macOS)
        isSeen = window?.occlusionState.contains(.visible) ?? false
        #else
        isSeen = notification.name == UIApplication.willEnterForegroundNotification
        #endif
    }

    private func fitVideo() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = bounds
        CATransaction.commit()
    }

    #if os(macOS)
    override func layout() {
        super.layout()
        fitVideo()
    }

    /// Double-clicks and swipes belong to the cover under it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    #else
    override func layoutSubviews() {
        super.layoutSubviews()
        fitVideo()
    }
    #endif
}
