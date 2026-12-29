import Accelerate
import Foundation

/// What the music is doing right now, for anything on screen that moves with it. All values are 0...1.
public struct SoundMoment: Equatable, Sendable {
    public static let bandCount = 48

    public var bands = [Float](repeating: 0, count: Self.bandCount)
    public var level: Float = 0
    public var bass: Float = 0
    public var mid: Float = 0
    public var treble: Float = 0
    /// Jumps to 1 on a bass drum and falls off again.
    public var beat: Float = 0
    /// Goes up by one at each beat.
    public var beatCount = 0

    public init() {}

    public static let silence = SoundMoment()

    /// Whether anything is still moving on screen.
    public var isStill: Bool { level < 0.004 && beat < 0.004 && !bands.contains { $0 > 0.004 } }
}

/// Turns sound into bands and beats: a Hann window, a Fourier transform, bands spaced as we hear them,
/// a level that follows the song's own loudness, and a beat each time the bass jumps.
///
/// The bands, the levelling and the beat detection are adapted from Synesthia (MIT); see
/// THIRD_PARTY_NOTICES.md.
public struct SoundAnalyzer: Sendable {
    public static let windowSize = 2048
    /// The smoothing below was tuned for about 47 passes a second.
    private static let passSeconds = 1024.0 / 48_000

    private var transform = FourierTransform(size: Self.windowSize)
    private let window: [Float]
    private var windowed = [Float](repeating: 0, count: Self.windowSize)
    private var edges: [Int]
    private var raw = [Float](repeating: 0, count: SoundMoment.bandCount)
    private var beatAverage: Float = 0
    private var isInBeat = false
    private var peakDB: Float = Self.referenceDB
    private var hasPeak = false
    private var gainDB: Float = 0
    private let bassBands: Range<Int>
    private let midBands: Range<Int>
    private let trebleBands: Range<Int>

    private static let referenceDB: Float = -8
    private static let gateDB: Float = -55

    public private(set) var moment = SoundMoment()

    public init(sampleRate: Double) {
        let size = Self.windowSize
        window = (0..<size).map { Float(0.5 - 0.5 * cos(2 * .pi * Double($0) / Double(size))) }
        let rate = sampleRate > 0 ? sampleRate : 48_000
        let lowest = 30.0, highest = min(16_000, rate * 0.45)
        var edges: [Int] = []
        for band in 0...SoundMoment.bandCount {
            let frequency = lowest * pow(highest / lowest, Double(band) / Double(SoundMoment.bandCount))
            let bin = Int((frequency * Double(size) / rate).rounded(.up))
            // At the low end several bands want the same bin, and each gets its own.
            edges.append(min(max(bin, (edges.last ?? 0) + 1), size / 2 - 1))
        }
        self.edges = edges
        func bands(_ range: ClosedRange<Double>) -> Range<Int> {
            let inside = (0..<SoundMoment.bandCount).filter {
                range.contains(Double(edges[$0]) * rate / Double(size))
            }
            guard let first = inside.first, let last = inside.last else { return 0..<1 }
            return first..<(last + 1)
        }
        bassBands = bands(20...180)
        midBands = bands(300...3000)
        trebleBands = bands(4000...16_000)
    }

    /// `samples` holds the newest `windowSize` samples; `elapsed` is the time since the pass before.
    public mutating func analyze(_ samples: [Float], elapsed: TimeInterval) {
        guard samples.count == Self.windowSize else { return }
        let passes = Float(min(max(elapsed, 0), 0.25) / Self.passSeconds)
        guard passes > 0 else { return }

        var power: Float = 0
        samples.withUnsafeBufferPointer { sampleBuf in
            guard let base = sampleBuf.baseAddress else { return }
            vDSP_svesq(base, 1, &power, vDSP_Length(Self.windowSize))
            window.withUnsafeBufferPointer { winBuf in
                guard let winBase = winBuf.baseAddress else { return }
                vDSP_vmul(base, 1, winBase, 1, &windowed, 1, vDSP_Length(Self.windowSize))
            }
        }
        let levelDB = 10 * log10(max(power / Float(samples.count), 1e-12))
        follow(levelDB: levelDB, passes: passes)
        moment.level = Self.unit((levelDB + gainDB + 60) / 60)

        transform.squaredMagnitudes(of: windowed)
        // The same scale as a transform that counts both halves.
        let scale = 2 / Float(Self.windowSize)
        for band in raw.indices {
            var sum: Float = 0
            let bins = edges[band]..<max(edges[band + 1], edges[band] + 1)
            for bin in bins { sum += transform.magnitudes[bin] }
            let decibels = 20 * log10(max((sum / Float(bins.count)).squareRoot() * scale, 1e-9))
            raw[band] = Self.unit((decibels + gainDB + 72) / 66)
        }

        // Up fast and down slowly, so that hits are sharp and nothing flickers.
        let rise = 1 - pow(0.35, passes), fall = 1 - pow(0.88, passes)
        for band in raw.indices {
            let step = raw[band] - moment.bands[band]
            moment.bands[band] += step * (step > 0 ? rise : fall)
        }
        moment.bass = average(moment.bands, bassBands)
        moment.mid = average(moment.bands, midBands)
        moment.treble = average(moment.bands, trebleBands)
        findBeat(passes: passes)
    }

    /// Lets everything sink when no sound comes any more.
    public mutating func rest(elapsed: TimeInterval) {
        var left = Float(exp(-min(max(elapsed, 0), 0.25) / 0.18))
        let count = vDSP_Length(moment.bands.count)
        moment.bands.withUnsafeMutableBufferPointer { buf in
            guard let base = buf.baseAddress else { return }
            vDSP_vsmul(base, 1, &left, base, 1, count)
        }
        moment.level *= left
        moment.bass *= left
        moment.mid *= left
        moment.treble *= left
        moment.beat *= left
    }

    /// One pulse for each jump in the bass. A long bass note gives one, not a flicker.
    private mutating func findBeat(passes: Float) {
        let now = average(raw, bassBands)
        beatAverage += (now - beatAverage) * (1 - pow(0.975, passes))
        if !isInBeat, now > beatAverage * 1.3, now > 0.15 {
            isInBeat = true
            moment.beat = 1
            moment.beatCount &+= 1
        } else {
            if now < beatAverage * 1.1 { isInBeat = false }
            moment.beat *= pow(0.9, passes)
        }
    }

    /// Follows how loud the song is, so that a quiet recording moves as much as a loud one.
    private mutating func follow(levelDB: Float, passes: Float) {
        if levelDB > Self.gateDB {
            peakDB = hasPeak ? max(levelDB, peakDB - 0.053 * passes) : levelDB
            hasPeak = true
        }
        let target = min(max(Self.referenceDB - peakDB, -12), 24)
        let speed: Float = target < gainDB ? 0.85 : 0.98
        gainDB += (target - gainDB) * (1 - pow(speed, passes))
    }

    private func average(_ values: [Float], _ range: Range<Int>) -> Float {
        values[range].reduce(0, +) / Float(range.count)
    }

    private static func unit(_ value: Float) -> Float { min(max(value, 0), 1) }
}

/// A plain radix-2 Fourier transform. Quick enough for one window per frame on screen.
struct FourierTransform: Sendable {
    private let size: Int
    private let reversed: [Int]
    private let cosines: [Float]
    private let sines: [Float]
    private var real: [Float]
    private var imaginary: [Float]
    /// The squared size of each frequency, for the lower half.
    private(set) var magnitudes: [Float]

    init(size: Int) {
        precondition(size > 1 && size & (size - 1) == 0)
        self.size = size
        let bits = size.trailingZeroBitCount
        reversed = (0..<size).map { index in
            (0..<bits).reduce(0) { $0 | ((index >> $1) & 1) << (bits - 1 - $1) }
        }
        cosines = (0..<size / 2).map { Float(cos(2 * .pi * Double($0) / Double(size))) }
        sines = (0..<size / 2).map { Float(-sin(2 * .pi * Double($0) / Double(size))) }
        real = [Float](repeating: 0, count: size)
        imaginary = real
        magnitudes = [Float](repeating: 0, count: size / 2)
    }

    mutating func squaredMagnitudes(of samples: [Float]) {
        for i in 0..<size {
            real[i] = samples[reversed[i]]
            imaginary[i] = 0
        }
        real.withUnsafeMutableBufferPointer { re in
            imaginary.withUnsafeMutableBufferPointer { im in
                cosines.withUnsafeBufferPointer { cosines in
                    sines.withUnsafeBufferPointer { sines in
                        var half = 1
                        while half < size {
                            let step = size / (half * 2)
                            var start = 0
                            while start < size {
                                for k in 0..<half {
                                    let a = start + k, b = a + half
                                    let c = cosines[k * step], s = sines[k * step]
                                    let x = re[b] * c - im[b] * s
                                    let y = re[b] * s + im[b] * c
                                    re[b] = re[a] - x
                                    im[b] = im[a] - y
                                    re[a] += x
                                    im[a] += y
                                }
                                start += half * 2
                            }
                            half *= 2
                        }
                    }
                }
            }
        }
        for i in magnitudes.indices { magnitudes[i] = real[i] * real[i] + imaginary[i] * imaginary[i] }
    }
}
