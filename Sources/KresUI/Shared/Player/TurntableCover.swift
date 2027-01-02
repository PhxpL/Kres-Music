import RushCore
import SwiftUI

/// The song as a record on a turntable, in the place of its cover. A hand on the record scratches,
/// and the arm moves to another part of the song.
///
/// The tonearm is adapted from Vinyl33 (MIT); see THIRD_PARTY_NOTICES.md.
struct TurntableCover: View {
    let size: CGFloat
    let style: RecordStyle

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var handAngle: Double?
    @State private var armShare: Double?
    @State private var lastTick = 0

    private var engine: DualDeckAudioEngine { appState.engine }
    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var recordSize: CGFloat { size * 0.86 }
    private var pivot: CGPoint { CGPoint(x: size * 0.93, y: size * 0.13) }
    private var armLength: CGFloat { size * 0.62 }

    var body: some View {
        let isStill = !engine.isPlaying && !engine.isScratching && handAngle == nil
        let interval = RushMotion.frameInterval(reduceMotion: reduceMotion, batterySaver: appState.isBatterySaverActive)
        TimelineView(.animation(minimumInterval: interval, paused: isStill || (reduceMotion && !engine.isScratching))) { context in
            let time = engine.scratchTime ?? engine.interpolatedPosition(at: context.date)
            ZStack {
                plinth
                Record(style: style, url: engine.currentTrack?.highResArtworkURL, size: recordSize, palette: appState.palette)
                    .equatable()
                    .rotationEffect(.degrees(reduceMotion && !engine.isScratching ? 0 : RecordTurn.degrees(at: time)))
                    .overlay { Sheen().frame(width: recordSize, height: recordSize) }
                    .position(x: size * 0.46, y: size * 0.5)
                    .gesture(scratching)
                    .scrollWheelScratch(isEnabled: engine.currentTrack != nil) { phase in scroll(phase) }
                arm(at: time)
            }
        }
        .frame(width: size, height: size)
        .coordinateSpace(.named("turntable"))
        .listensToSong(true)
        .accessibilityElement()
        .accessibilityLabel("Turntable")
        .accessibilityValue(Text(verbatim: engine.currentTrack?.title ?? ""))
        .accessibilityAdjustableAction { direction in
            engine.seekBy(direction == .increment ? 10 : -10)
        }
        .onDisappear { engine.endScratch() }
    }

    private var plinth: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.05, style: .continuous)
        return shape
            .fill(.black.opacity(0.28))
            .overlay {
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.20), Color(white: 0.10)], center: .center, startRadius: 0, endRadius: size * 0.46))
                    .frame(width: size * 0.9, height: size * 0.9)
                    .position(x: size * 0.46, y: size * 0.5)
                    // Seen through a transparent record it would turn it dark.
                    .opacity(style == .clear ? 0.2 : 1)
            }
            .rushHairlineBorder(shape, color: RushTheme.strongHairline)
    }

    // MARK: - The hand on the record

    private var scratching: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named("turntable"))
            .onChanged { drag in
                let center = CGPoint(x: size * 0.46, y: size * 0.5)
                let angle = atan2(drag.location.y - center.y, drag.location.x - center.x) * 180 / .pi
                guard let old = handAngle else {
                    handAngle = angle
                    engine.beginScratch()
                    return
                }
                handAngle = angle
                turn(by: RecordTurn.seconds(from: old, to: angle))
            }
            .onEnded { _ in
                handAngle = nil
                engine.endScratch()
            }
    }

    private func scroll(_ phase: ScratchScroll) {
        switch phase {
        case .began: engine.beginScratch()
        case .moved(let points): turn(by: Double(points) / Double(recordSize) * 0.9)
        case .ended: engine.endScratch()
        }
    }

    private func turn(by seconds: TimeInterval) {
        engine.scratch(by: seconds)
        // A light tick at each eighth of a turn, as if the hand felt the grooves.
        let tick = Int(((engine.scratchTime ?? 0) * RecordTurn.degreesPerSecond / 45).rounded(.down))
        if tick != lastTick {
            lastTick = tick
            RushHaptics.alignment()
        }
    }

    // MARK: - The arm

    private func arm(at time: TimeInterval) -> some View {
        let share = armShare ?? (engine.duration > 0 ? min(max(time / engine.duration, 0), 1) : 0)
        return Tonearm(length: armLength)
            .equatable()
            .rotationEffect(.degrees(engine.currentTrack == nil ? 2 : Self.angle(of: share)), anchor: UnitPoint(x: 0.5, y: 8 / armLength))
            .contentShape(Rectangle())
            .position(x: pivot.x, y: pivot.y + armLength / 2)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named("turntable"))
                    .onChanged { drag in
                        guard engine.duration > 0 else { return }
                        let turn = atan2(pivot.x - drag.location.x, drag.location.y - pivot.y) * 180 / .pi
                        armShare = Self.share(at: turn)
                    }
                    .onEnded { _ in
                        if let armShare { engine.seek(to: armShare * engine.duration) }
                        armShare = nil
                    }
            )
            .animation(armShare == nil && !reduceMotion ? .easeOut(duration: 0.25) : nil, value: engine.currentTrack?.id)
    }

    /// From the outer groove to the last one before the label.
    private static let armRange = 16.0...37.0

    static func angle(of share: Double) -> Double {
        armRange.lowerBound + (armRange.upperBound - armRange.lowerBound) * share
    }

    static func share(at angle: Double) -> Double {
        min(max((angle - armRange.lowerBound) / (armRange.upperBound - armRange.lowerBound), 0), 1)
    }
}

/// What two fingers on the trackpad do to the record.
enum ScratchScroll {
    case began, moved(CGFloat), ended
}

private struct Record: View, Equatable {
    let style: RecordStyle
    let url: URL?
    let size: CGFloat
    let palette: ArtworkPalette

    var body: some View {
        ZStack {
            Circle().fill(vinyl)
            if style == .clear { Circle().strokeBorder(.white.opacity(0.32), lineWidth: 1.5) }
            Canvas { canvas, area in
                let center = CGPoint(x: area.width / 2, y: area.height / 2)
                var radius = area.width * 0.21
                var index = 0
                while radius < area.width * 0.485 {
                    // Every so often a wider gap, as between two songs.
                    let isGap = index % 17 == 16
                    let ring = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                    canvas.stroke(Path(ellipseIn: ring), with: .color(.white.opacity(isGap ? 0.13 : 0.05)), lineWidth: isGap ? 1.2 : 0.6)
                    radius += area.width * 0.0085
                    index += 1
                }
            }
            ArtworkImage(url: url, cornerRadius: 0, targetSize: size * 0.4)
                .frame(width: size * 0.38, height: size * 0.38)
                .clipShape(Circle())
                .overlay { Circle().strokeBorder(.black.opacity(0.35), lineWidth: 1) }
            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.55)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.022, height: size * 0.022)
        }
        .frame(width: size, height: size)
        .drawingGroup()
        .contentShape(Circle())
        .shadow(color: .black.opacity(style == .clear ? 0.1 : 0.4), radius: 10, y: 5)
    }

    private var vinyl: AnyShapeStyle {
        switch style {
        case .black: AnyShapeStyle(Color(white: 0.055))
        case .song: AnyShapeStyle(palette.accentFill.mix(with: .black, by: 0.25))
        case .clear: AnyShapeStyle(palette.accent.mix(with: .white, by: 0.55).opacity(0.17))
        }
    }
}

/// The light on the record. It stays where it is while the record turns.
private struct Sheen: View {
    var body: some View {
        Circle()
            .fill(AngularGradient(
                stops: [
                    .init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.13), location: 0.10),
                    .init(color: .white.opacity(0), location: 0.20), .init(color: .white.opacity(0), location: 0.50),
                    .init(color: .white.opacity(0.10), location: 0.60), .init(color: .white.opacity(0), location: 0.70),
                    .init(color: .white.opacity(0), location: 1)
                ],
                center: .center
            ))
            .allowsHitTesting(false)
    }
}

private struct Tonearm: View, Equatable {
    let length: CGFloat

    private static let width: CGFloat = 44

    var body: some View {
        let c = Self.width / 2, h = length
        let tube = Path { path in
            path.move(to: CGPoint(x: c, y: 8))
            path.addLine(to: CGPoint(x: c, y: h * 0.10))
            path.addCurve(
                to: CGPoint(x: c + 3, y: h * 0.56),
                control1: CGPoint(x: c + 16, y: h * 0.26), control2: CGPoint(x: c + 16, y: h * 0.44)
            )
            path.addCurve(
                to: CGPoint(x: c - 6, y: h - 40),
                control1: CGPoint(x: c - 9, y: h * 0.68), control2: CGPoint(x: c - 9, y: h - 62)
            )
        }
        ZStack(alignment: .topLeading) {
            tube.stroke(Color(white: 0.30), style: StrokeStyle(lineWidth: 6.5, lineCap: .round))
            tube.stroke(
                LinearGradient(colors: [Color(white: 0.98), Color(white: 0.62)], startPoint: .leading, endPoint: .trailing),
                style: StrokeStyle(lineWidth: 4.4, lineCap: .round)
            )
            tube.stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 1, lineCap: .round)).offset(x: -1.1)
            ZStack {
                Circle().fill(AngularGradient(
                    colors: [Color(white: 0.92), Color(white: 0.55), Color(white: 0.92), Color(white: 0.55), Color(white: 0.92)],
                    center: .center
                ))
                Circle().strokeBorder(Color(white: 0.3), lineWidth: 1)
                Circle().fill(Color(white: 0.12)).padding(9)
            }
            .frame(width: 34, height: 34)
            .position(x: c, y: 8)
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(white: 0.20), Color(white: 0.03)], startPoint: .top, endPoint: .bottom))
                .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.18), lineWidth: 0.8) }
                .frame(width: 17, height: 40)
                .rotationEffect(.degrees(14), anchor: .bottom)
                .position(x: c - 8, y: h - 22)
        }
        .frame(width: Self.width, height: h)
        .shadow(color: .black.opacity(0.5), radius: 5, x: 4, y: 6)
    }
}
