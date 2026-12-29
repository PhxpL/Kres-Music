import CoreGraphics
import Foundation
import SwiftUI
#if canImport(QuartzCore)
import QuartzCore
#endif

// MARK: - 1. Analytical Harmonic Spring Step (Wave)

/// Closed-form damped harmonic oscillator step advancing position and velocity over one interval.
/// All components of a point, size, rectangle, or vector share these four coefficients.
struct MotionStep: Sendable, Equatable {
    let positionScale: CGFloat
    let positionFromVelocity: CGFloat
    let velocityScale: CGFloat
    let velocityFromPosition: CGFloat

    /// Initializes a spring step from period `response` (seconds) and `dampingRatio`.
    init(response: CGFloat, dampingRatio: CGFloat, dt: TimeInterval) {
        let safeResponse = max(0, response)
        // Zero response snaps immediately to the target, including at dt == 0.
        let omega: CGFloat = safeResponse == 0 ? .infinity : (2 * .pi) / safeResponse
        self.init(angularFrequency: omega, dampingRatio: dampingRatio, dt: dt)
    }

    /// Initializes a spring step from undamped `angularFrequency` (rad/s) and `dampingRatio`.
    init(angularFrequency: CGFloat, dampingRatio: CGFloat, dt: TimeInterval) {
        if angularFrequency.isInfinite && angularFrequency > 0 {
            positionScale = 0
            positionFromVelocity = 0
            velocityScale = 0
            velocityFromPosition = 0
            return
        }

        let omega = max(0, angularFrequency)
        let ratio = max(0, dampingRatio)
        let delta = CGFloat(dt)

        if delta == 0 {
            positionScale = 1
            positionFromVelocity = 0
            velocityScale = 1
            velocityFromPosition = 0
            return
        }

        let time = omega * delta
        if time == 0 {
            // Zero restoring force or damping: constant-velocity drift.
            positionScale = 1
            positionFromVelocity = delta
            velocityScale = 1
            velocityFromPosition = 0
            return
        }

        let impulse: CGFloat
        if ratio < 1 {
            // Underdamped oscillator.
            let frequency = sqrt(1 - ratio * ratio)
            let decay = exp(-ratio * time)
            let cosine = decay * cos(frequency * time)
            impulse = decay * sin(frequency * time) / frequency
            positionScale = cosine + ratio * impulse
            velocityScale = cosine - ratio * impulse
        } else if ratio == 1 {
            // Critically damped limit.
            let decay = exp(-time)
            impulse = time * decay
            positionScale = decay + impulse
            velocityScale = decay - impulse
        } else {
            // Overdamped oscillator; factored root and expm1 preserve precision near critical damping.
            let root = Self.overdampedRoot(ratio)
            let slowRate = 1 / (ratio + root)
            let slow = exp(-time * slowRate)
            let difference = -slow * expm1(-2 * time * root)
            impulse = (difference / 2) / root
            positionScale = slow + slowRate * impulse
            velocityScale = (slow - difference) - slowRate * impulse
        }

        positionFromVelocity = impulse / omega
        velocityFromPosition = -omega * impulse
    }

    /// Advances a scalar value and velocity toward `target`.
    func advance(
        _ value: CGFloat,
        toward target: CGFloat,
        velocity: CGFloat
    ) -> (value: CGFloat, velocity: CGFloat) {
        let displacement = value - target
        // Pick the nearer endpoint to avoid catastrophic cancellation near start and rest.
        let position = positionScale > 0.5
            ? value + (positionScale - 1) * displacement
            : target + positionScale * displacement
        return (
            value: position + positionFromVelocity * velocity,
            velocity: velocityFromPosition * displacement + velocityScale * velocity
        )
    }

    /// Advances both axes of a `CGPoint` sharing the same spring coefficients.
    func advance(
        _ value: CGPoint,
        toward target: CGPoint,
        velocity: CGPoint
    ) -> (value: CGPoint, velocity: CGPoint) {
        let nextX = advance(value.x, toward: target.x, velocity: velocity.x)
        let nextY = advance(value.y, toward: target.y, velocity: velocity.y)
        return (
            value: CGPoint(x: nextX.value, y: nextY.value),
            velocity: CGPoint(x: nextX.velocity, y: nextY.velocity)
        )
    }

    /// Advances both dimensions of a `CGSize` sharing the same spring coefficients.
    func advance(
        _ value: CGSize,
        toward target: CGSize,
        velocity: CGSize
    ) -> (value: CGSize, velocity: CGSize) {
        let nextW = advance(value.width, toward: target.width, velocity: velocity.width)
        let nextH = advance(value.height, toward: target.height, velocity: velocity.height)
        return (
            value: CGSize(width: nextW.value, height: nextH.value),
            velocity: CGSize(width: nextW.velocity, height: nextH.velocity)
        )
    }

    /// Computes `sqrt(ratio^2 - 1)` without squaring large damping ratios.
    static func overdampedRoot(_ ratio: CGFloat) -> CGFloat {
        sqrt(max(0, ratio - 1)) * sqrt(max(0, ratio + 1))
    }

    /// Projects a scalar value to its resting position under exponential deceleration.
    static func project(
        value: CGFloat,
        velocity: CGFloat,
        decelerationRate: CGFloat = 0.998
    ) -> CGFloat {
        guard decelerationRate > 0, decelerationRate < 1 else { return value }
        return value + (velocity / 1000) * decelerationRate / (1 - decelerationRate)
    }

    /// Projects a 2D point to its resting position under exponential deceleration.
    static func project(
        point: CGPoint,
        velocity: CGPoint,
        decelerationRate: CGFloat = 0.998
    ) -> CGPoint {
        CGPoint(
            x: project(value: point.x, velocity: velocity.x, decelerationRate: decelerationRate),
            y: project(value: point.y, velocity: velocity.y, decelerationRate: decelerationRate)
        )
    }

    /// Estimates the settling duration for a spring with `response` and `dampingRatio`.
    static func settlingDuration(
        response: CGFloat,
        dampingRatio: CGFloat,
        threshold: CGFloat = 0.0001
    ) -> TimeInterval {
        let safeResponse = max(0, response)
        if safeResponse == 0 { return 0 }
        let ratio = max(0, dampingRatio)
        if ratio == 0 { return .infinity }

        let omega = (2 * .pi) / safeResponse
        let decayTime = -log(max(threshold, 1e-12)) / omega
        let criticalDuration = 1.25 * decayTime

        if ratio < 1 {
            let firstPeak = .pi / (omega * sqrt(1 - ratio * ratio))
            return TimeInterval(max(decayTime / ratio, min(firstPeak, criticalDuration)))
        }

        return TimeInterval(criticalDuration * (ratio + overdampedRoot(ratio)))
    }

    #if canImport(QuartzCore)
    /// Emits a `CAKeyframeAnimation` sampled from `from` to `to` using the provided `MotionStep`.
    static func toCAKeyframeAnimation(
        from: CGFloat,
        to: CGFloat,
        velocity: CGFloat,
        spring: MotionStep,
        framerate: Int = 60,
        epsilon: CGFloat = 0.01
    ) -> CAKeyframeAnimation {
        let fps = max(1, framerate)
        let dt = 1.0 / TimeInterval(fps)
        let maxFrames = fps * 10

        var values: [NSNumber] = [NSNumber(value: Double(from))]
        var times: [TimeInterval] = [0]

        var current = from
        var currentVelocity = velocity
        var elapsed: TimeInterval = 0
        var frames = 0

        while frames < maxFrames {
            let next = spring.advance(current, toward: to, velocity: currentVelocity)
            current = next.value
            currentVelocity = next.velocity
            elapsed += dt
            frames += 1

            let valueSettled = abs(current - to) < epsilon
            let velocitySettled = abs(currentVelocity) < epsilon
            if valueSettled && velocitySettled {
                break
            }

            values.append(NSNumber(value: Double(current)))
            times.append(elapsed)
        }

        if elapsed == 0 {
            elapsed = dt
        }
        values.append(NSNumber(value: Double(to)))
        times.append(elapsed)

        let keyTimes = times.map { NSNumber(value: $0 / elapsed) }
        let animation = CAKeyframeAnimation()
        animation.calculationMode = .linear
        animation.values = values
        animation.keyTimes = keyTimes
        animation.duration = elapsed
        return animation
    }
    #endif
}

// MARK: - 2. Exponential Decay With Grid Rounding (Motion)

/// Exponential momentum decay with pixel-grid endpoint rounding and velocity back-solving.
struct MotionDecay: Sendable, Equatable {
    static let defaultConstant: Double = 0.998

    var value: Double
    var velocity: Double
    var decayConstant: Double {
        didSet {
            decayConstant = Self.clampConstant(decayConstant)
            lnDecay1000 = log(decayConstant) * 1000.0
        }
    }
    /// Rounding increment for pixel-sharp stops (e.g. `1.0 / backingScale`). Set `0` to disable.
    var roundingFactor: Double
    /// Velocity magnitude below which decay is considered resolved.
    var resolutionEpsilon: Double

    private var lnDecay1000: Double

    init(
        value: Double = 0,
        velocity: Double = 0,
        decayConstant: Double = MotionDecay.defaultConstant,
        roundingFactor: Double = 0.5,
        resolutionEpsilon: Double = 0.5
    ) {
        let clamped = Self.clampConstant(decayConstant)
        self.value = value
        self.decayConstant = clamped
        self.roundingFactor = max(0, roundingFactor)
        self.resolutionEpsilon = max(0, resolutionEpsilon)
        self.lnDecay1000 = log(clamped) * 1000.0
        self.velocity = velocity
    }

    private static func clampConstant(_ constant: Double) -> Double {
        guard constant.isFinite else { return defaultConstant }
        return min(max(constant, 1e-6), 1.0 - 1e-9)
    }

    /// Rounds `value` to the nearest `roundingFactor` grid step, or returns it unchanged when `roundingFactor == 0`.
    func round(_ value: Double) -> Double {
        guard roundingFactor > 0 else { return value }
        return (value / roundingFactor).rounded(.toNearestOrAwayFromZero) * roundingFactor
    }

    /// Projects the resting endpoint and snaps it to `roundingFactor` if non-zero.
    func project(value: Double, velocity: Double) -> Double {
        round(value - velocity / lnDecay1000)
    }

    /// Back-solves the initial velocity required to come to rest at `target` from `value`.
    func solveVelocity(from value: Double, to target: Double) -> Double {
        (value - target) * lnDecay1000
    }

    /// Adjusts `velocity` so the decay comes to rest cleanly on the nearest `roundingFactor` grid line.
    func adjustedVelocity(value: Double, velocity: Double) -> Double {
        guard roundingFactor > 0, velocity != 0 else { return velocity }
        let target = project(value: value, velocity: velocity)
        return solveVelocity(from: value, to: target)
    }

    /// Assigns a new velocity, automatically back-solving for a pixel-sharp resting endpoint.
    mutating func setAdjustedVelocity(_ newVelocity: Double) {
        velocity = adjustedVelocity(value: value, velocity: newVelocity)
    }

    /// Returns true when the given scalar velocity has decayed below `resolutionEpsilon`.
    func hasResolved(velocity: Double) -> Bool {
        abs(velocity) < resolutionEpsilon
    }

    /// Returns true when both axes of a 2D velocity have decayed below `resolutionEpsilon`.
    func hasResolved(velocity: CGPoint) -> Bool {
        abs(Double(velocity.x)) < resolutionEpsilon && abs(Double(velocity.y)) < resolutionEpsilon
    }

    /// Returns true when this instance's current velocity has resolved.
    var isResolved: Bool {
        hasResolved(velocity: velocity)
    }

    /// Advances a stateless `(value, velocity)` pair over `dt` seconds.
    func step(
        value: Double,
        velocity: Double,
        dt: TimeInterval
    ) -> (value: Double, velocity: Double) {
        guard dt > 0, dt.isFinite else { return (value, velocity) }
        let factor = pow(decayConstant, dt * 1000.0)
        let nextValue = value + velocity * ((factor - 1.0) / lnDecay1000)
        let nextVelocity = velocity * factor
        return (nextValue, nextVelocity)
    }

    /// Advances internal `value` and `velocity` by `dt` seconds, snapping cleanly when resolved.
    @discardableResult
    mutating func step(dt: TimeInterval) -> Double {
        let next = step(value: value, velocity: velocity, dt: dt)
        value = next.value
        velocity = next.velocity

        if hasResolved(velocity: velocity) {
            if roundingFactor > 0 {
                value = round(value)
            }
            velocity = 0
        }
        return value
    }

    #if canImport(QuartzCore)
    /// Emits a `CAKeyframeAnimation` for a momentum decay from `from` with initial `velocity`.
    func toCAKeyframeAnimation(
        from: CGFloat,
        velocity: CGFloat,
        framerate: Int = 60
    ) -> CAKeyframeAnimation {
        let fps = max(1, framerate)
        let dt = 1.0 / TimeInterval(fps)
        let maxFrames = fps * 10

        let startValue = Double(from)
        let startVelocity = adjustedVelocity(value: startValue, velocity: Double(velocity))
        let targetValue = project(value: startValue, velocity: startVelocity)

        var values: [NSNumber] = [NSNumber(value: startValue)]
        var times: [TimeInterval] = [0]

        var current = startValue
        var currentVelocity = startVelocity
        var elapsed: TimeInterval = 0
        var frames = 0

        while !hasResolved(velocity: currentVelocity) && frames < maxFrames {
            let next = step(value: current, velocity: currentVelocity, dt: dt)
            current = next.value
            currentVelocity = next.velocity
            elapsed += dt
            frames += 1

            values.append(NSNumber(value: current))
            times.append(elapsed)
        }

        if elapsed == 0 {
            elapsed = dt
        }
        values.append(NSNumber(value: targetValue))
        times.append(elapsed)

        let keyTimes = times.map { NSNumber(value: $0 / elapsed) }
        let animation = CAKeyframeAnimation()
        animation.calculationMode = .linear
        animation.values = values
        animation.keyTimes = keyTimes
        animation.duration = elapsed
        return animation
    }
    #endif
}

// MARK: - 3. Second-Order Dynamics Follower (Pow)

/// Second-order dynamical system with target-velocity anticipation and frame-spike clamping.
struct SecondOrderFollower<V: VectorArithmetic> {
    var k1: Double
    var k2: Double
    var k3: Double

    var previousTarget: V
    var value: V
    var velocity: V

    /// - Parameters:
    ///   - frequency: Natural frequency in Hz (clamped above zero).
    ///   - zeta: Damping coefficient (`0` undamped, `1` critical, `> 1` overdamped).
    ///   - response: Initial response / target-velocity anticipation factor.
    ///   - initial: Starting value and initial target.
    init(
        frequency: Double = 1.0,
        zeta: Double = 0.5,
        response: Double = 2.0,
        initial: V = .zero
    ) {
        let f = max(frequency, 1e-6)
        self.k1 = zeta / (.pi * f)
        self.k2 = 1.0 / pow(2.0 * .pi * f, 2)
        self.k3 = (response * zeta) / (2.0 * .pi * f)
        self.previousTarget = initial
        self.value = initial
        self.velocity = .zero
    }

    /// Advances the follower toward `target` over `timestep` seconds.
    /// Non-positive or non-finite timesteps safely return the current `value`.
    mutating func update(target: V, timestep: TimeInterval) -> V {
        guard timestep > 0, timestep.isFinite else { return value }

        let xd = (target - previousTarget) / timestep
        previousTarget = target

        // Clamp k2 against large timesteps to guarantee numerical stability across frame spikes.
        let stableK2 = max(k2, 1.1 * (timestep * timestep / 4.0 + timestep * k1 / 2.0))

        value = value + velocity * timestep
        velocity = velocity + ((target + (xd * k3) - value - (velocity * k1)) / stableK2) * timestep
        return value
    }

    /// Resets value, target history, and velocity immediately.
    mutating func reset(to initial: V) {
        previousTarget = initial
        value = initial
        velocity = .zero
    }
}

extension SecondOrderFollower: Sendable where V: Sendable {}

private func * <V: VectorArithmetic>(lhs: V, rhs: Double) -> V {
    var copy = lhs
    copy.scale(by: rhs)
    return copy
}

private func / <V: VectorArithmetic>(lhs: V, rhs: Double) -> V {
    var copy = lhs
    copy.scale(by: 1.0 / rhs)
    return copy
}

// MARK: - 4. Motion Activity Flags & Settled Magnitude (animate-core)

/// Bitflag summary describing what happened during one animation tick.
struct MotionActivity: OptionSet, Sendable, Equatable, Hashable {
    let rawValue: UInt8

    static let none: MotionActivity = []
    static let changed = MotionActivity(rawValue: 1 << 0)
    static let running = MotionActivity(rawValue: 1 << 1)
    static let finished = MotionActivity(rawValue: 1 << 2)

    var changed: Bool { contains(.changed) }
    var running: Bool { contains(.running) }
    var finished: Bool { contains(.finished) }
    var any: Bool { !isEmpty }

    static func | (lhs: MotionActivity, rhs: MotionActivity) -> MotionActivity {
        lhs.union(rhs)
    }

    static func |= (lhs: inout MotionActivity, rhs: MotionActivity) {
        lhs.formUnion(rhs)
    }
}

/// Euclidean magnitude and epsilon-settlement helpers across scalar and vector types.
enum MotionSettled {
    static func magnitude(_ value: CGFloat) -> Double { abs(Double(value)) }
    static func magnitude(_ value: Double) -> Double { abs(value) }
    static func magnitude(_ value: CGPoint) -> Double { hypot(Double(value.x), Double(value.y)) }
    static func magnitude(_ value: CGSize) -> Double { hypot(Double(value.width), Double(value.height)) }
    static func magnitude(_ values: [Double]) -> Double {
        sqrt(values.reduce(0.0) { $0 + $1 * $1 })
    }
    static func magnitude(_ value: SIMD2<Double>) -> Double {
        hypot(value.x, value.y)
    }
    static func magnitude(_ value: SIMD3<Double>) -> Double {
        sqrt(value.x * value.x + value.y * value.y + value.z * value.z)
    }
    static func magnitude(_ value: SIMD4<Double>) -> Double {
        sqrt(value.x * value.x + value.y * value.y + value.z * value.z + value.w * value.w)
    }

    static func isWithinEpsilon(_ value: CGFloat, epsilon: Double = 0.001) -> Bool {
        magnitude(value) < epsilon
    }
    static func isWithinEpsilon(_ value: Double, epsilon: Double = 0.001) -> Bool {
        magnitude(value) < epsilon
    }
    static func isWithinEpsilon(_ value: CGPoint, epsilon: Double = 0.001) -> Bool {
        magnitude(value) < epsilon
    }
    static func isWithinEpsilon(_ value: CGSize, epsilon: Double = 0.001) -> Bool {
        magnitude(value) < epsilon
    }
    static func isWithinEpsilon(_ values: [Double], epsilon: Double = 0.001) -> Bool {
        magnitude(values) < epsilon
    }
    static func isWithinEpsilon(_ value: SIMD2<Double>, epsilon: Double = 0.001) -> Bool {
        magnitude(value) < epsilon
    }
    static func isWithinEpsilon(_ value: SIMD3<Double>, epsilon: Double = 0.001) -> Bool {
        magnitude(value) < epsilon
    }
    static func isWithinEpsilon(_ value: SIMD4<Double>, epsilon: Double = 0.001) -> Bool {
        magnitude(value) < epsilon
    }
}

// MARK: - 5. Fixed-Timestep Spring Coefficient Cache (natura)

/// Bounded value-type cache reusing computed `MotionStep` coefficients across simultaneous springs.
struct MotionStepCache: Sendable {
    struct Key: Hashable, Sendable {
        let dtMicros: Int64
        let omegaTenThousandths: Int64
        let ratioTenThousandths: Int64

        init(dt: TimeInterval, angularFrequency: CGFloat, dampingRatio: CGFloat) {
            self.dtMicros = Self.quantize(dt, scale: 1_000_000)
            self.omegaTenThousandths = Self.quantize(Double(angularFrequency), scale: 10_000)
            self.ratioTenThousandths = Self.quantize(Double(dampingRatio), scale: 10_000)
        }

        private static func quantize(_ value: Double, scale: Double) -> Int64 {
            guard value.isFinite else { return value > 0 ? Int64.max : Int64.min }
            let scaled = (value * scale).rounded()
            if scaled >= Double(Int64.max) { return Int64.max }
            if scaled <= Double(Int64.min) { return Int64.min }
            return Int64(scaled)
        }
    }

    let maxEntries: Int
    private var entries: [Key: MotionStep] = [:]

    init(maxEntries: Int = 128) {
        self.maxEntries = max(1, maxEntries)
    }

    var count: Int { entries.count }

    /// Returns a cached `MotionStep` for `(dt, angularFrequency, dampingRatio)`, computing it on a miss.
    mutating func step(
        dt: TimeInterval,
        angularFrequency: CGFloat,
        dampingRatio: CGFloat
    ) -> MotionStep {
        let key = Key(dt: dt, angularFrequency: angularFrequency, dampingRatio: dampingRatio)
        if let cached = entries[key] {
            return cached
        }
        if entries.count >= maxEntries {
            entries.removeAll(keepingCapacity: true)
        }
        let computed = MotionStep(
            angularFrequency: angularFrequency,
            dampingRatio: dampingRatio,
            dt: dt
        )
        entries[key] = computed
        return computed
    }

    /// Convenience lookup keyed by period `response` and `dampingRatio`.
    mutating func step(
        dt: TimeInterval,
        response: CGFloat,
        dampingRatio: CGFloat
    ) -> MotionStep {
        let safeResponse = max(0, response)
        let omega: CGFloat = safeResponse == 0 ? .infinity : (2 * .pi) / safeResponse
        return step(dt: dt, angularFrequency: omega, dampingRatio: dampingRatio)
    }

    mutating func removeAll() {
        entries.removeAll(keepingCapacity: true)
    }
}

// MARK: - 6. Perceptual OKLab / OKLCH Color Interpolation (animato)

/// Color space used when interpolating between `OklchColor` endpoints.
enum MotionColorSpace: Sendable, Equatable {
    case linearSRGB
    case oklab
    case oklch
}

/// Perceptual cylindrical OKLCH color with NaN-free achromatic conversion and shortest-arc hue blending.
struct OklchColor: Sendable, Equatable {
    /// Lightness in `[0, 1]`.
    let l: Double
    /// Chroma `>= 0`.
    let c: Double
    /// Hue in degrees `[0, 360)`.
    let h: Double
    /// Opacity clamped to `[0, 1]`.
    let alpha: Double

    private static let achromaticEpsilon = 1e-6

    init(l: Double, c: Double, h: Double, alpha: Double = 1.0) {
        self.l = l.isFinite ? l : 0
        let safeC = c.isFinite ? max(0, c) : 0
        self.c = safeC
        self.h = safeC < Self.achromaticEpsilon ? 0 : Self.normalizeDegrees(h)
        self.alpha = Self.clamp01(alpha)
    }

    init(linearRed r: Double, green g: Double, blue b: Double, alpha: Double = 1.0) {
        let lCone = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
        let mCone = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
        let sCone = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b

        let lRoot = cbrt(lCone)
        let mRoot = cbrt(mCone)
        let sRoot = cbrt(sCone)

        let labL = 0.2104542553 * lRoot + 0.7936177850 * mRoot - 0.0040720468 * sRoot
        let labA = 1.9779984951 * lRoot - 2.4285922050 * mRoot + 0.4505937099 * sRoot
        let labB = 0.0259040371 * lRoot + 0.7827717662 * mRoot - 0.8086757660 * sRoot

        self = Self.fromOKLab(l: labL, a: labA, b: labB, alpha: alpha)
    }

    init(srgbRed r: Double, green g: Double, blue b: Double, alpha: Double = 1.0) {
        self.init(
            linearRed: Self.srgbToLinear(r),
            green: Self.srgbToLinear(g),
            blue: Self.srgbToLinear(b),
            alpha: alpha
        )
    }

    /// Converts a SwiftUI `Color` using the supplied `EnvironmentValues`.
    init(color: Color, in environment: EnvironmentValues = EnvironmentValues()) {
        let resolved = color.resolve(in: environment)
        self.init(
            linearRed: Double(resolved.linearRed),
            green: Double(resolved.linearGreen),
            blue: Double(resolved.linearBlue),
            alpha: Double(resolved.opacity)
        )
    }

    static func fromOKLab(l: Double, a: Double, b: Double, alpha: Double = 1.0) -> OklchColor {
        let safeL = l.isFinite ? l : 0
        let safeA = a.isFinite ? a : 0
        let safeB = b.isFinite ? b : 0
        let chroma = hypot(safeA, safeB)
        if !chroma.isFinite || chroma < achromaticEpsilon {
            return OklchColor(l: safeL, c: 0, h: 0, alpha: alpha)
        }
        let hue = normalizeDegrees(atan2(safeB, safeA) * (180.0 / .pi))
        return OklchColor(l: safeL, c: chroma, h: hue, alpha: alpha)
    }

    func toOKLab() -> (l: Double, a: Double, b: Double, alpha: Double) {
        let radians = h * (.pi / 180.0)
        return (
            l: l,
            a: c * cos(radians),
            b: c * sin(radians),
            alpha: alpha
        )
    }

    func toLinearSRGB() -> (red: Double, green: Double, blue: Double, alpha: Double) {
        let lab = toOKLab()
        let lRoot = lab.l + 0.3963377774 * lab.a + 0.2158037573 * lab.b
        let mRoot = lab.l - 0.1055613458 * lab.a - 0.0638541728 * lab.b
        let sRoot = lab.l - 0.0894841775 * lab.a - 1.2914855480 * lab.b

        let lCone = lRoot * lRoot * lRoot
        let mCone = mRoot * mRoot * mRoot
        let sCone = sRoot * sRoot * sRoot

        let r = 4.0767416621 * lCone - 3.3077115913 * mCone + 0.2309699292 * sCone
        let g = -1.2684380046 * lCone + 2.6097574011 * mCone - 0.3413193965 * sCone
        let b = -0.0041960863 * lCone - 0.7034186147 * mCone + 1.7076147010 * sCone
        return (red: r, green: g, blue: b, alpha: alpha)
    }

    func toSRGB() -> (red: Double, green: Double, blue: Double, alpha: Double) {
        let linear = toLinearSRGB()
        return (
            red: Self.clamp01(Self.linearToSRGB(linear.red)),
            green: Self.clamp01(Self.linearToSRGB(linear.green)),
            blue: Self.clamp01(Self.linearToSRGB(linear.blue)),
            alpha: alpha
        )
    }

    /// Converts back to a SwiftUI `Color` clamped to the sRGB gamut.
    var swiftUIColor: Color {
        let srgb = toSRGB()
        return Color(.sRGB, red: srgb.red, green: srgb.green, blue: srgb.blue, opacity: srgb.alpha)
    }

    /// Interpolates between `start` and `end` in the chosen perceptual or linear color space.
    static func lerp(
        _ start: OklchColor,
        _ end: OklchColor,
        t: Double,
        in space: MotionColorSpace = .oklch
    ) -> OklchColor {
        let u = clamp01(t)
        let alpha = clamp01(start.alpha + (end.alpha - start.alpha) * u)

        switch space {
        case .oklch:
            let l = start.l + (end.l - start.l) * u
            let c = start.c + (end.c - start.c) * u
            let startAchromatic = start.c < achromaticEpsilon
            let endAchromatic = end.c < achromaticEpsilon

            let h: Double
            if startAchromatic && endAchromatic {
                h = 0
            } else if startAchromatic {
                h = end.h
            } else if endAchromatic {
                h = start.h
            } else {
                var delta = (end.h - start.h).truncatingRemainder(dividingBy: 360.0)
                if delta > 180.0 {
                    delta -= 360.0
                } else if delta < -180.0 {
                    delta += 360.0
                }
                h = normalizeDegrees(start.h + delta * u)
            }
            return OklchColor(l: l, c: c, h: h, alpha: alpha)

        case .oklab:
            let a = start.toOKLab()
            let b = end.toOKLab()
            return fromOKLab(
                l: a.l + (b.l - a.l) * u,
                a: a.a + (b.a - a.a) * u,
                b: a.b + (b.b - a.b) * u,
                alpha: alpha
            )

        case .linearSRGB:
            let a = start.toLinearSRGB()
            let b = end.toLinearSRGB()
            return OklchColor(
                linearRed: a.red + (b.red - a.red) * u,
                green: a.green + (b.green - a.green) * u,
                blue: a.blue + (b.blue - a.blue) * u,
                alpha: alpha
            )
        }
    }

    private static func clamp01(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    private static func normalizeDegrees(_ degrees: Double) -> Double {
        guard degrees.isFinite else { return 0 }
        let mod = degrees.truncatingRemainder(dividingBy: 360.0)
        return mod < 0 ? mod + 360.0 : mod
    }

    private static func srgbToLinear(_ c: Double) -> Double {
        let clamped = clamp01(c)
        return clamped <= 0.04045
            ? clamped / 12.92
            : pow((clamped + 0.055) / 1.055, 2.4)
    }

    private static func linearToSRGB(_ c: Double) -> Double {
        let clamped = clamp01(c)
        return clamped <= 0.0031308
            ? clamped * 12.92
            : 1.055 * pow(clamped, 1.0 / 2.4) - 0.055
    }
}

extension Color {
    /// Perceptually interpolates two SwiftUI colors in OKLCH, OKLab, or linear sRGB.
    static func lerp(
        _ start: Color,
        _ end: Color,
        t: Double,
        in space: MotionColorSpace = .oklch,
        environment: EnvironmentValues = EnvironmentValues()
    ) -> Color {
        let lhs = OklchColor(color: start, in: environment)
        let rhs = OklchColor(color: end, in: environment)
        return OklchColor.lerp(lhs, rhs, t: t, in: space).swiftUIColor
    }
}

// MARK: - 7. Asymmetric Forward/Reverse Timing (lilt)

/// Pure-function asymmetric timing returning drift-free unit progress in `[0, 1]`.
struct AsymmetricTiming: Sendable, Equatable {
    enum Curve: Sendable, Equatable {
        case linear
        case easeIn
        case easeOut
        case easeInOut
        case easeOutCubic
        case easeInOutCubic

        func value(_ t: Double) -> Double {
            let x = min(max(t, 0), 1)
            switch self {
            case .linear:
                return x
            case .easeIn:
                return 1.0 - cos((x * .pi) / 2.0)
            case .easeOut:
                return sin((x * .pi) / 2.0)
            case .easeInOut:
                return -(cos(.pi * x) - 1.0) / 2.0
            case .easeOutCubic:
                let inv = 1.0 - x
                return 1.0 - inv * inv * inv
            case .easeInOutCubic:
                if x < 0.5 {
                    return 4.0 * x * x * x
                }
                let inv = -2.0 * x + 2.0
                return 1.0 - (inv * inv * inv) / 2.0
            }
        }
    }

    let forwardDuration: TimeInterval
    let reverseDuration: TimeInterval
    let forwardCurve: Curve
    let reverseCurve: Curve

    init(
        forwardDuration: TimeInterval,
        reverseDuration: TimeInterval,
        forwardCurve: Curve = .linear,
        reverseCurve: Curve = .linear
    ) {
        self.forwardDuration = max(0, forwardDuration)
        self.reverseDuration = max(0, reverseDuration)
        self.forwardCurve = forwardCurve
        self.reverseCurve = reverseCurve
    }

    /// Returns the active transition duration for the given direction.
    func duration(isForward: Bool) -> TimeInterval {
        isForward ? forwardDuration : reverseDuration
    }

    /// Returns drift-free unit progress in `[0, 1]` from transition start to completion.
    func progress(elapsed: TimeInterval, isForward: Bool) -> Double {
        guard !elapsed.isNaN else { return 0 }
        guard elapsed.isFinite else { return elapsed.sign == .minus ? 0 : 1 }

        let activeDuration = duration(isForward: isForward)
        guard activeDuration > 0, activeDuration.isFinite else {
            return elapsed >= 0 ? 1 : 0
        }

        let linear = min(max(elapsed / activeDuration, 0), 1)
        let curve = isForward ? forwardCurve : reverseCurve
        return curve.value(linear)
    }

    /// Returns true once `elapsed` has reached or passed the active direction's duration.
    func isComplete(elapsed: TimeInterval, isForward: Bool) -> Bool {
        guard !elapsed.isNaN else { return false }
        return elapsed >= duration(isForward: isForward)
    }
}
