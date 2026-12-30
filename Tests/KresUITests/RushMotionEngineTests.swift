import CoreGraphics
import Foundation
import SwiftUI
import Testing
#if canImport(QuartzCore)
import QuartzCore
#endif
@testable import KresUI

private func approx(_ lhs: Double, _ rhs: Double, tol: Double = 1e-6) -> Bool {
    abs(lhs - rhs) <= tol
}

private func approx(_ lhs: CGFloat, _ rhs: CGFloat, tol: CGFloat = 1e-6) -> Bool {
    abs(lhs - rhs) <= tol
}

private func hueDistance(_ a: Double, _ b: Double) -> Double {
    let diff = abs(a - b).truncatingRemainder(dividingBy: 360.0)
    return min(diff, 360.0 - diff)
}

@Suite("RushMotionEngine")
struct RushMotionEngineTests {
    // MARK: - 1. MotionStep

    @Test("MotionStep dt == 0 preserves value and velocity")
    func motionStepZeroDeltaTime() {
        let step = MotionStep(response: 0.4, dampingRatio: 0.8, dt: 0)
        #expect(step.positionScale == 1)
        #expect(step.positionFromVelocity == 0)
        #expect(step.velocityScale == 1)
        #expect(step.velocityFromPosition == 0)

        let next = step.advance(20, toward: 100, velocity: 50)
        #expect(next.value == 20)
        #expect(next.velocity == 50)
    }

    @Test("MotionStep response == 0 snaps immediately including at dt == 0")
    func motionStepZeroResponseSnap() {
        let atZero = MotionStep(response: 0, dampingRatio: 0.8, dt: 0)
        let atFrame = MotionStep(response: 0, dampingRatio: 0.8, dt: 1.0 / 60.0)

        for step in [atZero, atFrame] {
            let next = step.advance(20, toward: 100, velocity: 50)
            #expect(next.value == 100)
            #expect(next.velocity == 0)
        }
    }

    @Test("MotionStep underdamped overshoots and settles")
    func motionStepUnderdamped() {
        let step = MotionStep(response: 0.4, dampingRatio: 0.35, dt: 1.0 / 60.0)
        var value: CGFloat = 0
        var velocity: CGFloat = 0
        var maxVal: CGFloat = 0

        for _ in 0..<240 {
            let next = step.advance(value, toward: 100, velocity: velocity)
            value = next.value
            velocity = next.velocity
            maxVal = max(maxVal, value)
            #expect(Double(value).isFinite && Double(velocity).isFinite)
        }

        #expect(maxVal > 105) // visible overshoot
        #expect(approx(value, 100, tol: 0.5))
        #expect(approx(velocity, 0, tol: 1.0))
    }

    @Test("MotionStep critically damped converges without overshoot")
    func motionStepCriticallyDamped() {
        let step = MotionStep(response: 0.35, dampingRatio: 1.0, dt: 1.0 / 60.0)
        var value: CGFloat = 0
        var velocity: CGFloat = 0

        for _ in 0..<180 {
            let next = step.advance(value, toward: 100, velocity: velocity)
            value = next.value
            velocity = next.velocity
            #expect(value <= 100 + 1e-6)
            #expect(Double(value).isFinite && Double(velocity).isFinite)
        }

        #expect(approx(value, 100, tol: 0.1))
        #expect(approx(velocity, 0, tol: 0.5))
    }

    @Test("MotionStep overdamped remains stable near critical and at high ratios")
    func motionStepOverdamped() {
        let critical = MotionStep(response: 0.5, dampingRatio: 1.0, dt: 1.0 / 60.0)
        let nearCritical = MotionStep(response: 0.5, dampingRatio: 1.0001, dt: 1.0 / 60.0)
        #expect(approx(critical.positionScale, nearCritical.positionScale, tol: 1e-3))
        #expect(approx(critical.velocityScale, nearCritical.velocityScale, tol: 1e-3))

        for ratio in [CGFloat(2.5), CGFloat(50.0)] {
            let step = MotionStep(response: 0.5, dampingRatio: ratio, dt: 1.0 / 60.0)
            var value: CGFloat = 0
            var velocity: CGFloat = 0
            for _ in 0..<180 {
                let next = step.advance(value, toward: 100, velocity: velocity)
                value = next.value
                velocity = next.velocity
                #expect(Double(value).isFinite && Double(velocity).isFinite)
                #expect(value >= -1e-6 && value <= 100 + 1e-6)
            }
        }

        #expect(approx(MotionStep.overdampedRoot(2.0), sqrt(3.0), tol: 1e-9))
        #expect(Double(MotionStep.overdampedRoot(1e10)).isFinite)
    }

    @Test("MotionStep advances CGPoint and CGSize matching scalar axes")
    func motionStepMultiComponentAdvance() {
        let step = MotionStep(response: 0.35, dampingRatio: 0.75, dt: 1.0 / 60.0)

        let p = CGPoint(x: 10, y: -40)
        let pTarget = CGPoint(x: 110, y: 60)
        let pVel = CGPoint(x: 20, y: -15)
        let nextP = step.advance(p, toward: pTarget, velocity: pVel)
        let expectedX = step.advance(p.x, toward: pTarget.x, velocity: pVel.x)
        let expectedY = step.advance(p.y, toward: pTarget.y, velocity: pVel.y)
        #expect(nextP.value.x == expectedX.value && nextP.velocity.x == expectedX.velocity)
        #expect(nextP.value.y == expectedY.value && nextP.velocity.y == expectedY.velocity)

        let s = CGSize(width: 100, height: 200)
        let sTarget = CGSize(width: 320, height: 480)
        let sVel = CGSize(width: 0, height: 50)
        let nextS = step.advance(s, toward: sTarget, velocity: sVel)
        let expectedW = step.advance(s.width, toward: sTarget.width, velocity: sVel.width)
        let expectedH = step.advance(s.height, toward: sTarget.height, velocity: sVel.height)
        #expect(nextS.value.width == expectedW.value && nextS.velocity.width == expectedW.velocity)
        #expect(nextS.value.height == expectedH.value && nextS.velocity.height == expectedH.velocity)
    }

    @Test("MotionStep projection computes expected scalar and point rest positions")
    func motionStepProjection() {
        let d: CGFloat = 0.998
        let expected = 10 + (500 / 1000) * d / (1 - d)
        #expect(approx(MotionStep.project(value: 10, velocity: 500, decelerationRate: d), expected, tol: 1e-6))
        #expect(MotionStep.project(value: 42, velocity: 0) == 42)
        #expect(MotionStep.project(value: 42, velocity: 500, decelerationRate: 1.0) == 42)
        #expect(MotionStep.project(value: 42, velocity: 500, decelerationRate: 0.0) == 42)

        let projected = MotionStep.project(
            point: CGPoint(x: 10, y: 20),
            velocity: CGPoint(x: 500, y: -300),
            decelerationRate: d
        )
        #expect(approx(projected.x, MotionStep.project(value: 10, velocity: 500, decelerationRate: d)))
        #expect(approx(projected.y, MotionStep.project(value: 20, velocity: -300, decelerationRate: d)))
    }

    @Test("MotionStep settlingDuration handles zero, undamped, and damped springs")
    func motionStepSettlingDuration() {
        #expect(MotionStep.settlingDuration(response: 0, dampingRatio: 1) == 0)
        #expect(MotionStep.settlingDuration(response: 0.4, dampingRatio: 0) == .infinity)

        let under = MotionStep.settlingDuration(response: 0.4, dampingRatio: 0.5)
        let critical = MotionStep.settlingDuration(response: 0.4, dampingRatio: 1.0)
        let over = MotionStep.settlingDuration(response: 0.4, dampingRatio: 2.0)

        #expect(under.isFinite && under > 0)
        #expect(critical.isFinite && critical > 0)
        #expect(over.isFinite && over > critical)
    }

    #if canImport(QuartzCore)
    @Test("MotionStep toCAKeyframeAnimation emits normalized keyTimes in [0, 1]")
    func motionStepKeyframeAnimation() {
        let spring = MotionStep(response: 0.35, dampingRatio: 0.8, dt: 1.0 / 60.0)
        let anim = MotionStep.toCAKeyframeAnimation(from: 0, to: 100, velocity: 0, spring: spring, framerate: 60)

        let values = anim.values as? [NSNumber] ?? []
        let keyTimes = anim.keyTimes ?? []
        #expect(anim.calculationMode == .linear)
        #expect(anim.duration > 0)
        #expect(values.count == keyTimes.count)
        #expect(values.count >= 2)
        #expect(values.first?.doubleValue == 0)
        #expect(values.last?.doubleValue == 100)
        #expect(keyTimes.first?.doubleValue == 0)
        #expect(approx(keyTimes.last?.doubleValue ?? -1, 1.0, tol: 1e-9))

        for i in 1..<keyTimes.count {
            let prev = keyTimes[i - 1].doubleValue
            let curr = keyTimes[i].doubleValue
            #expect(curr >= prev && curr >= 0 && curr <= 1)
        }
    }
    #endif

    // MARK: - 2. MotionDecay

    @Test("MotionDecay roundingFactor aligns to half-pixel grid")
    func motionDecayRounding() {
        let aligned = MotionDecay(roundingFactor: 0.5)
        #expect(aligned.round(12.24) == 12.0)
        #expect(aligned.round(12.26) == 12.5)
        #expect(aligned.round(12.74) == 12.5)
        #expect(aligned.round(12.75) == 13.0)

        let raw = MotionDecay(roundingFactor: 0)
        #expect(raw.round(12.345) == 12.345)
    }

    @Test("MotionDecay adjustedVelocity back-solves for pixel-sharp stop")
    func motionDecayAdjustedVelocity() {
        var decay = MotionDecay(value: 10.2, velocity: 823.4, decayConstant: 0.998, roundingFactor: 0.5)
        let lnDecay1000 = log(0.998) * 1000.0

        let adjusted = decay.adjustedVelocity(value: decay.value, velocity: decay.velocity)
        let unroundedTarget = decay.value - adjusted / lnDecay1000
        let gridSnapped = decay.round(unroundedTarget)
        #expect(approx(unroundedTarget, gridSnapped, tol: 1e-9))

        let solved = decay.solveVelocity(from: 10.0, to: 110.0)
        #expect(approx(decay.project(value: 10.0, velocity: solved), 110.0, tol: 1e-9))

        decay.setAdjustedVelocity(823.4)
        #expect(approx(decay.velocity, adjusted, tol: 1e-9))
    }

    @Test("MotionDecay step(dt:) converges and snaps to grid")
    func motionDecayStepConvergence() {
        var decay = MotionDecay(value: 0, velocity: 600, decayConstant: 0.998, roundingFactor: 0.5, resolutionEpsilon: 0.5)
        let expectedTarget = decay.project(value: decay.value, velocity: decay.velocity)

        // Non-positive / non-finite dt is a no-op
        let before = decay.value
        #expect(decay.step(dt: 0) == before)
        #expect(decay.step(dt: -0.1) == before)
        #expect(decay.step(dt: .nan) == before)

        var previousValue = decay.value
        for _ in 0..<1000 {
            if decay.isResolved { break }
            let next = decay.step(dt: 1.0 / 60.0)
            if !decay.isResolved {
                #expect(next >= previousValue)
            }
            previousValue = next
        }

        #expect(decay.isResolved)
        #expect(decay.velocity == 0)
        #expect(decay.value == decay.round(decay.value))
        #expect(approx(decay.value, expectedTarget, tol: 1.0))
    }

    @Test("MotionDecay hasResolved checks Double and CGPoint against epsilon")
    func motionDecayHasResolved() {
        let decay = MotionDecay(resolutionEpsilon: 0.5)
        #expect(decay.hasResolved(velocity: 0.49))
        #expect(decay.hasResolved(velocity: -0.49))
        #expect(!decay.hasResolved(velocity: 0.5))

        #expect(decay.hasResolved(velocity: CGPoint(x: 0.2, y: -0.4)))
        #expect(!decay.hasResolved(velocity: CGPoint(x: 0.2, y: 0.6)))
        #expect(!decay.hasResolved(velocity: CGPoint(x: -0.6, y: 0.1)))
    }

    #if canImport(QuartzCore)
    @Test("MotionDecay toCAKeyframeAnimation emits normalized keyTimes in [0, 1]")
    func motionDecayKeyframeAnimation() {
        let decay = MotionDecay(decayConstant: 0.998, roundingFactor: 0.5, resolutionEpsilon: 0.5)
        let anim = decay.toCAKeyframeAnimation(from: 10, velocity: 500, framerate: 60)

        let values = anim.values as? [NSNumber] ?? []
        let keyTimes = anim.keyTimes ?? []
        let expectedEnd = decay.project(
            value: 10,
            velocity: decay.adjustedVelocity(value: 10, velocity: 500)
        )

        #expect(anim.calculationMode == .linear)
        #expect(anim.duration > 0)
        #expect(values.count == keyTimes.count)
        #expect(values.count >= 2)
        #expect(values.first?.doubleValue == 10)
        #expect(values.last?.doubleValue == expectedEnd)
        #expect(keyTimes.first?.doubleValue == 0)
        #expect(approx(keyTimes.last?.doubleValue ?? -1, 1.0, tol: 1e-9))

        for i in 1..<keyTimes.count {
            let prev = keyTimes[i - 1].doubleValue
            let curr = keyTimes[i].doubleValue
            #expect(curr >= prev && curr >= 0 && curr <= 1)
        }
    }
    #endif

    // MARK: - 3. SecondOrderFollower

    @Test("SecondOrderFollower converges toward target")
    func secondOrderFollowerConvergence() {
        var follower = SecondOrderFollower<Double>(frequency: 2.0, zeta: 0.85, response: 1.0, initial: 0)
        for _ in 0..<240 {
            let v = follower.update(target: 1.0, timestep: 1.0 / 60.0)
            #expect(v.isFinite)
        }
        #expect(approx(follower.value, 1.0, tol: 1e-3))
        #expect(approx(follower.velocity, 0.0, tol: 1e-2))
    }

    @Test("SecondOrderFollower safely ignores non-positive and non-finite timesteps")
    func secondOrderFollowerUnsafeTimesteps() {
        var follower = SecondOrderFollower<Double>(frequency: 2.0, zeta: 0.6, response: 2.0, initial: 5.0)
        _ = follower.update(target: 10.0, timestep: 1.0 / 60.0)
        let savedValue = follower.value
        let savedVelocity = follower.velocity
        let savedPrevTarget = follower.previousTarget

        for bad in [0.0, -0.016, .nan, .infinity, -.infinity] {
            let result = follower.update(target: 99.0, timestep: bad)
            #expect(result == savedValue)
            #expect(follower.value == savedValue)
            #expect(follower.velocity == savedVelocity)
            #expect(follower.previousTarget == savedPrevTarget)
        }
    }

    @Test("SecondOrderFollower clamps k2 against frame spikes without exploding")
    func secondOrderFollowerFrameSpikeClamping() {
        var follower = SecondOrderFollower<Double>(frequency: 3.0, zeta: 0.5, response: 2.0, initial: 0)
        let spikeValue = follower.update(target: 1.0, timestep: 10.0)
        #expect(spikeValue.isFinite)
        #expect(follower.velocity.isFinite)
        #expect(abs(spikeValue) < 10.0)
        #expect(abs(follower.velocity) < 10.0)

        for _ in 0..<180 {
            let v = follower.update(target: 1.0, timestep: 1.0 / 60.0)
            #expect(v.isFinite)
        }
        #expect(approx(follower.value, 1.0, tol: 0.05))
    }

    @Test("SecondOrderFollower reset restores value, target history, and zero velocity")
    func secondOrderFollowerReset() {
        var follower = SecondOrderFollower<Double>(frequency: 2.0, zeta: 0.5, response: 1.5, initial: 0)
        _ = follower.update(target: 10.0, timestep: 1.0 / 60.0)
        #expect(follower.velocity != 0)

        follower.reset(to: 42.0)
        #expect(follower.value == 42.0)
        #expect(follower.previousTarget == 42.0)
        #expect(follower.velocity == 0)
    }

    // MARK: - 4. MotionActivity & MotionSettled

    @Test("MotionActivity supports bitflag merge operators and accessors")
    func motionActivityFlags() {
        var activity = MotionActivity.none
        #expect(!activity.any)
        #expect(!activity.changed && !activity.running && !activity.finished)

        let combined = MotionActivity.changed | MotionActivity.running
        #expect(combined.any)
        #expect(combined.changed && combined.running && !combined.finished)

        activity |= combined
        activity |= .finished
        #expect(activity.changed && activity.running && activity.finished && activity.any)
    }

    @Test("MotionSettled computes Euclidean magnitudes across scalar and vector types")
    func motionSettledMagnitudes() {
        #expect(approx(MotionSettled.magnitude(CGFloat(-3.5)), 3.5))
        #expect(approx(MotionSettled.magnitude(Double(-4.25)), 4.25))
        #expect(approx(MotionSettled.magnitude(CGPoint(x: 3, y: 4)), 5.0))
        #expect(approx(MotionSettled.magnitude(CGSize(width: 6, height: 8)), 10.0))
        #expect(approx(MotionSettled.magnitude([3.0, 4.0, 12.0]), 13.0))
        #expect(approx(MotionSettled.magnitude([]), 0.0))
        #expect(approx(MotionSettled.magnitude(SIMD2<Double>(3, 4)), 5.0))
        #expect(approx(MotionSettled.magnitude(SIMD3<Double>(2, 3, 6)), 7.0))
        #expect(approx(MotionSettled.magnitude(SIMD4<Double>(1, 2, 2, 4)), 5.0))

        #expect(MotionSettled.isWithinEpsilon(CGFloat(0.0005), epsilon: 0.001))
        #expect(!MotionSettled.isWithinEpsilon(CGPoint(x: 0.001, y: 0.001), epsilon: 0.001))
        #expect(MotionSettled.isWithinEpsilon(SIMD2<Double>(0.0003, 0.0004), epsilon: 0.001))
    }

    // MARK: - 5. MotionStepCache

    @Test("MotionStepCache matches direct MotionStep, reuses entries, bounds size, and clears")
    func motionStepCacheBehavior() {
        var cache = MotionStepCache(maxEntries: 4)
        let directOmega = MotionStep(angularFrequency: 12.5, dampingRatio: 0.8, dt: 1.0 / 60.0)
        let cachedOmega = cache.step(dt: 1.0 / 60.0, angularFrequency: 12.5, dampingRatio: 0.8)
        #expect(cachedOmega == directOmega)
        #expect(cache.count == 1)

        // Reuse existing entry
        let reused = cache.step(dt: 1.0 / 60.0, angularFrequency: 12.5, dampingRatio: 0.8)
        #expect(reused == directOmega)
        #expect(cache.count == 1)

        // Response overload matches direct MotionStep
        let directResp = MotionStep(response: 0.4, dampingRatio: 0.9, dt: 1.0 / 60.0)
        let cachedResp = cache.step(dt: 1.0 / 60.0, response: 0.4, dampingRatio: 0.9)
        #expect(cachedResp == directResp)
        #expect(cache.count == 2)

        // Respects maxEntries bound across many distinct inserts
        for i in 0..<12 {
            _ = cache.step(dt: 1.0 / 60.0, angularFrequency: CGFloat(5 + i), dampingRatio: 0.7)
            #expect(cache.count <= cache.maxEntries)
        }

        // Handles non-finite inputs without crashing or exceeding bound
        let snapStep = cache.step(dt: 1.0 / 60.0, angularFrequency: .infinity, dampingRatio: 1.0)
        #expect(snapStep == MotionStep(response: 0, dampingRatio: 1.0, dt: 1.0 / 60.0))
        _ = cache.step(dt: .nan, angularFrequency: 10, dampingRatio: 0.8)
        _ = cache.step(dt: .infinity, angularFrequency: -.infinity, dampingRatio: .nan)
        #expect(cache.count <= cache.maxEntries)

        cache.removeAll()
        #expect(cache.count == 0)
    }

    // MARK: - 6. OklchColor

    @Test("OklchColor round-trips sRGB <-> OKLab <-> OKLCH accurately")
    func oklchRoundTrip() {
        let samples: [(Double, Double, Double)] = [
            (1, 0, 0),
            (0, 1, 0),
            (0, 0, 1),
            (1, 0.5, 0.1),
            (0.2, 0.6, 0.9),
            (0.85, 0.25, 0.75)
        ]

        for (r, g, b) in samples {
            let oklch = OklchColor(srgbRed: r, green: g, blue: b, alpha: 0.8)
            let lab = oklch.toOKLab()
            let backFromLab = OklchColor.fromOKLab(l: lab.l, a: lab.a, b: lab.b, alpha: lab.alpha)
            let srgb = backFromLab.toSRGB()

            #expect(approx(srgb.red, r, tol: 1e-4))
            #expect(approx(srgb.green, g, tol: 1e-4))
            #expect(approx(srgb.blue, b, tol: 1e-4))
            #expect(approx(srgb.alpha, 0.8, tol: 1e-6))
        }
    }

    @Test("OklchColor avoids NaN on pure black, white, and gray")
    func oklchAchromaticZeroNaN() {
        for level in [0.0, 0.5, 1.0] {
            let color = OklchColor(srgbRed: level, green: level, blue: level, alpha: 1.0)
            #expect(color.l.isFinite && color.c == 0 && color.h == 0 && color.alpha == 1.0)

            let lab = color.toOKLab()
            let linear = color.toLinearSRGB()
            let srgb = color.toSRGB()
            #expect(lab.l.isFinite && lab.a.isFinite && lab.b.isFinite)
            #expect(linear.red.isFinite && linear.green.isFinite && linear.blue.isFinite)
            #expect(approx(srgb.red, level, tol: 1e-4))
            #expect(approx(srgb.green, level, tol: 1e-4))
            #expect(approx(srgb.blue, level, tol: 1e-4))
        }
    }

    @Test("OklchColor lerp uses shortest-arc hue, clamps t and alpha, and supports all spaces")
    func oklchLerpAndSpaces() {
        let a = OklchColor(l: 0.6, c: 0.15, h: 350, alpha: 1.5)
        let b = OklchColor(l: 0.6, c: 0.15, h: 10, alpha: -0.2)
        #expect(a.alpha == 1.0)
        #expect(b.alpha == 0.0)

        let mid = OklchColor.lerp(a, b, t: 0.5, in: .oklch)
        #expect(hueDistance(mid.h, 0.0) < 1e-6)
        #expect(approx(mid.alpha, 0.5))

        let quarter = OklchColor.lerp(a, b, t: 0.25, in: .oklch)
        #expect(hueDistance(quarter.h, 355.0) < 1e-6)

        let reverseMid = OklchColor.lerp(b, a, t: 0.5, in: .oklch)
        #expect(hueDistance(reverseMid.h, 0.0) < 1e-6)

        // Clamped t values (including NaN)
        #expect(OklchColor.lerp(a, b, t: -0.5, in: .oklch) == a)
        #expect(OklchColor.lerp(a, b, t: 1.5, in: .oklch) == b)
        #expect(OklchColor.lerp(a, b, t: .nan, in: .oklch) == a)

        // Achromatic hue inheritance without NaN
        let gray = OklchColor(srgbRed: 0.5, green: 0.5, blue: 0.5)
        let fromGray = OklchColor.lerp(gray, a, t: 0.5, in: .oklch)
        #expect(fromGray.h == a.h && fromGray.l.isFinite && fromGray.c.isFinite)

        // All three interpolation modes agree at endpoints and stay finite at midpoint
        let red = OklchColor(srgbRed: 1, green: 0, blue: 0)
        let blue = OklchColor(srgbRed: 0, green: 0, blue: 1)
        for space in [MotionColorSpace.linearSRGB, .oklab, .oklch] {
            let start = OklchColor.lerp(red, blue, t: 0, in: space).toSRGB()
            let half = OklchColor.lerp(red, blue, t: 0.5, in: space)
            let end = OklchColor.lerp(red, blue, t: 1, in: space).toSRGB()
            #expect(approx(start.red, 1, tol: 1e-4) && approx(start.blue, 0, tol: 1e-4))
            #expect(approx(end.red, 0, tol: 1e-4) && approx(end.blue, 1, tol: 1e-4))
            #expect(half.l.isFinite && half.c.isFinite && half.h.isFinite)
        }

        let linearMid = OklchColor.lerp(red, blue, t: 0.5, in: .linearSRGB)
        let oklchMid = OklchColor.lerp(red, blue, t: 0.5, in: .oklch)
        #expect(oklchMid.c > linearMid.c)
    }

    // MARK: - 7. AsymmetricTiming

    @Test("AsymmetricTiming uses separate forward and reverse durations and curves")
    func asymmetricTimingDirectionsAndCurves() {
        let timing = AsymmetricTiming(
            forwardDuration: 0.4,
            reverseDuration: 0.2,
            forwardCurve: .linear,
            reverseCurve: .linear
        )
        #expect(timing.duration(isForward: true) == 0.4)
        #expect(timing.duration(isForward: false) == 0.2)
        #expect(approx(timing.progress(elapsed: 0.2, isForward: true), 0.5))
        #expect(approx(timing.progress(elapsed: 0.2, isForward: false), 1.0))
        #expect(!timing.isComplete(elapsed: 0.39, isForward: true))
        #expect(timing.isComplete(elapsed: 0.4, isForward: true))
        #expect(timing.isComplete(elapsed: 0.2, isForward: false))

        let curves: [AsymmetricTiming.Curve] = [.linear, .easeIn, .easeOut, .easeInOut, .easeOutCubic, .easeInOutCubic]
        for curve in curves {
            #expect(approx(curve.value(0), 0))
            #expect(approx(curve.value(1), 1))
            let mid = curve.value(0.5)
            #expect(mid >= 0 && mid <= 1)
        }
    }

    @Test("AsymmetricTiming handles zero duration, negative, and non-finite elapsed values safely")
    func asymmetricTimingSafety() {
        let zero = AsymmetricTiming(forwardDuration: 0, reverseDuration: -1)
        #expect(zero.forwardDuration == 0)
        #expect(zero.reverseDuration == 0)
        #expect(zero.progress(elapsed: 0, isForward: true) == 1)
        #expect(zero.progress(elapsed: -0.1, isForward: true) == 0)
        #expect(zero.isComplete(elapsed: 0, isForward: true))
        #expect(zero.isComplete(elapsed: 0, isForward: false))

        let timing = AsymmetricTiming(forwardDuration: 0.5, reverseDuration: 0.3)
        #expect(timing.progress(elapsed: -1.0, isForward: true) == 0)
        #expect(timing.progress(elapsed: .nan, isForward: true) == 0)
        #expect(timing.progress(elapsed: -.infinity, isForward: true) == 0)
        #expect(timing.progress(elapsed: .infinity, isForward: true) == 1)
        #expect(!timing.isComplete(elapsed: .nan, isForward: true))
        #expect(timing.isComplete(elapsed: .infinity, isForward: true))
        #expect(!timing.isComplete(elapsed: -.infinity, isForward: true))
    }

    // MARK: - Regression Checks

    @Test("MotionStep.project with 0.990 deceleration rejects gentle slips and commits decisive flicks")
    func swipeProjectionDecelerationRegression() {
        let triggerThreshold: CGFloat = 66
        let gentleSlip = MotionStep.project(value: 10, velocity: 120, decelerationRate: 0.990)
        let decisiveFlick = MotionStep.project(value: 40, velocity: 350, decelerationRate: 0.990)

        #expect(gentleSlip < triggerThreshold)
        #expect(decisiveFlick >= triggerThreshold)
    }

    @Test("OklchColor.lerp 9-color mesh crossfade stays finite and matches endpoints")
    func oklchMeshCrossfadeSanity() {
        let fromMesh: [OklchColor] = [
            OklchColor(srgbRed: 0, green: 0, blue: 0),
            OklchColor(srgbRed: 0.5, green: 0.5, blue: 0.5),
            OklchColor(srgbRed: 1, green: 1, blue: 1),
            OklchColor(srgbRed: 0.9, green: 0.2, blue: 0.1),
            OklchColor(srgbRed: 0.1, green: 0.8, blue: 0.4),
            OklchColor(srgbRed: 0.1, green: 0.3, blue: 0.95),
            OklchColor(srgbRed: 0.8, green: 0.1, blue: 0.7),
            OklchColor(srgbRed: 0.95, green: 0.8, blue: 0.1),
            OklchColor(srgbRed: 0.2, green: 0.7, blue: 0.9)
        ]
        let toMesh: [OklchColor] = Array(fromMesh.reversed())

        let start = zip(fromMesh, toMesh).map { OklchColor.lerp($0, $1, t: 0, in: .oklch) }
        let mid = zip(fromMesh, toMesh).map { OklchColor.lerp($0, $1, t: 0.5, in: .oklch) }
        let end = zip(fromMesh, toMesh).map { OklchColor.lerp($0, $1, t: 1, in: .oklch) }

        #expect(start.count == 9 && mid.count == 9 && end.count == 9)
        for i in 0..<9 {
            #expect(approx(start[i].l, fromMesh[i].l, tol: 1e-6))
            #expect(approx(start[i].c, fromMesh[i].c, tol: 1e-6))
            #expect(hueDistance(start[i].h, fromMesh[i].h) < 1e-6 || fromMesh[i].c < 1e-6)
            #expect(approx(end[i].l, toMesh[i].l, tol: 1e-6))
            #expect(approx(end[i].c, toMesh[i].c, tol: 1e-6))
            #expect(hueDistance(end[i].h, toMesh[i].h) < 1e-6 || toMesh[i].c < 1e-6)

            let srgb = mid[i].toSRGB()
            #expect(mid[i].l.isFinite && mid[i].c.isFinite && mid[i].h.isFinite && mid[i].alpha.isFinite)
            #expect(srgb.red.isFinite && srgb.green.isFinite && srgb.blue.isFinite && srgb.alpha.isFinite)
        }
    }
}
