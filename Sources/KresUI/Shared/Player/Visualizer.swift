import RushCore
import SwiftUI

/// The song drawn as it sounds, in its own colours. It stays behind everything else and never takes a click.
struct Visualizer: View {
    let style: VisualizerStyle
    /// False while nobody can see it, so that nothing is worked out for nobody.
    var isSeen = true

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    /// Stays on for a moment after the song stops, so that everything sinks instead of freezing.
    @State private var isAwake = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride || appState.isBatterySaverActive }

    var body: some View {
        if style != .off, !reduceMotion {
            let isPlaying = appState.engine.isPlaying
            let interval = RushMotion.frameInterval(reduceMotion: reduceMotion, batterySaver: appState.isBatterySaverActive)
            let isPaused = !isSeen || !(isPlaying || isAwake) || !AppFocusObserver.shared.isAppActive
            TimelineView(.animation(minimumInterval: interval, paused: isPaused)) { context in
                let drawing = VisualizerDrawing(
                    moment: MusicPulse.shared.moment(at: context.date),
                    time: context.date.timeIntervalSinceReferenceDate,
                    colors: [appState.palette.accent, appState.palette.secondaryAccent]
                )
                Canvas { canvas, size in drawing.draw(style, in: &canvas, size: size) }
            }
            .task(id: isPlaying) {
                if !isPlaying { try? await Task.sleep(for: .seconds(1.5)) }
                if !Task.isCancelled { isAwake = isPlaying }
            }
            .listensToSong(isSeen)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
        }
    }
}

struct VisualizerDrawing {
    let moment: SoundMoment
    let time: TimeInterval
    let colors: [Color]

    func draw(_ style: VisualizerStyle, in canvas: inout GraphicsContext, size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        switch style {
        case .off: break
        case .bars: drawBars(in: &canvas, size: size)
        case .waves: drawWaves(in: &canvas, size: size)
        case .glow: drawGlow(in: &canvas, size: size)
        }
    }

    /// The low notes in the middle and the high ones at both ends.
    private func drawBars(in canvas: inout GraphicsContext, size: CGSize) {
        let bands = moment.bands
        let count = bands.count * 2
        let step = size.width / CGFloat(count)
        let width = max(2, step * 0.58)
        let tallest = size.height * 0.34
        var path = Path()
        for index in 0..<count {
            let band = index < bands.count ? bands.count - 1 - index : index - bands.count
            let height = max(width, CGFloat(bands[band]) * tallest)
            path.addRoundedRect(
                in: CGRect(x: (CGFloat(index) + 0.5) * step - width / 2, y: size.height - height, width: width, height: height + width),
                cornerSize: CGSize(width: width / 2, height: width / 2)
            )
        }
        canvas.fill(path, with: .linearGradient(
            Gradient(colors: [colors[1].opacity(0.75), colors[0].opacity(0.4)]),
            startPoint: CGPoint(x: 0, y: size.height - tallest), endPoint: CGPoint(x: 0, y: size.height)
        ))
    }

    private func drawWaves(in canvas: inout GraphicsContext, size: CGSize) {
        let strengths = [moment.bass, moment.mid, moment.treble].map(CGFloat.init)
        for (index, strength) in strengths.enumerated() {
            let base = size.height * (0.80 + 0.05 * CGFloat(index))
            let height = size.height * (0.015 + 0.15 * strength)
            let speed = 0.5 + 0.28 * Double(index)
            let turns = 1.4 + 0.9 * Double(index)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height))
            let points = 64
            for point in 0...points {
                let share = Double(point) / Double(points)
                let swing = sin(share * turns * 2 * .pi + time * speed) * 0.7
                    + sin(share * turns * 4.6 * .pi - time * speed * 1.4) * 0.3
                path.addLine(to: CGPoint(x: size.width * share, y: base - height * swing))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
            canvas.fill(path, with: .color(colors[index % 2].opacity(0.30 - 0.05 * Double(index))))
        }
    }

    /// Soft light that swells with the song. It never flashes: the beat moves its size, not its strength.
    private func drawGlow(in canvas: inout GraphicsContext, size: CGSize) {
        let side = max(size.width, size.height)
        let lights: [(place: UnitPoint, strength: Float, color: Color)] = [
            (UnitPoint(x: 0.18 + 0.05 * sin(time * 0.21), y: 0.82), moment.bass + moment.beat * 0.12, colors[0]),
            (UnitPoint(x: 0.84, y: 0.28 + 0.06 * cos(time * 0.17)), moment.mid, colors[1]),
            (UnitPoint(x: 0.55 + 0.08 * cos(time * 0.13), y: 1.02), moment.treble, colors[0])
        ]
        for light in lights {
            let radius = side * (0.20 + 0.32 * CGFloat(light.strength))
            let center = CGPoint(x: size.width * light.place.x, y: size.height * light.place.y)
            canvas.fill(
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                with: .radialGradient(
                    Gradient(colors: [light.color.opacity(0.42), light.color.opacity(0)]),
                    center: center, startRadius: 0, endRadius: radius
                )
            )
        }
    }
}

private struct SongListening: ViewModifier {
    let isActive: Bool
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onChange(of: isActive, initial: true) { _, isActive in
                isActive ? MusicPulse.shared.start(id) : MusicPulse.shared.stop(id)
            }
            .onDisappear { MusicPulse.shared.stop(id) }
    }
}

extension View {
    /// Keeps the song's sound within reach of `MusicPulse` while this is on screen.
    func listensToSong(_ isActive: Bool = true) -> some View { modifier(SongListening(isActive: isActive)) }
}
