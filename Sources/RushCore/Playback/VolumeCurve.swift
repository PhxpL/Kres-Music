import Foundation

/// Pure perceptual volume mapping between linear slider positions (`0...1`)
/// and linear amplitude gain (`0...1`) using a power curve.
///
/// Human loudness perception is roughly logarithmic, so raising a linear UI
/// slider value to an exponent (default `2.5`) spreads perceived loudness more
/// evenly across the slider travel and gives finer control at low volumes.
public enum VolumeCurve {
    /// Default perceptual curve exponent for slider-to-gain conversion.
    public static let defaultExponent: Float = 2.5

    /// Maps a normalized linear slider value (`0...1`) to amplitude gain (`0...1`).
    ///
    /// Out-of-range values are clamped to `0...1`. Non-finite inputs are sanitized:
    /// `NaN` and `-infinity` map to `0`, and `+infinity` maps to `1`. Non-finite or
    /// non-positive exponents fall back to ``defaultExponent``.
    public static func linearToGain(_ linear: Float, exponent: Float = defaultExponent) -> Float {
        let x = clampUnit(linear)
        guard x > 0 else { return 0 }
        guard x < 1 else { return 1 }
        return clampUnit(pow(x, sanitizedExponent(exponent)))
    }

    /// Maps an amplitude gain (`0...1`) back to a normalized linear slider value (`0...1`).
    ///
    /// Inverse of ``linearToGain(_:exponent:)`` over `0...1` for positive finite exponents.
    /// Out-of-range values are clamped to `0...1`. Non-finite inputs are sanitized:
    /// `NaN` and `-infinity` map to `0`, and `+infinity` maps to `1`. Non-finite or
    /// non-positive exponents fall back to ``defaultExponent``.
    public static func gainToLinear(_ gain: Float, exponent: Float = defaultExponent) -> Float {
        let g = clampUnit(gain)
        guard g > 0 else { return 0 }
        guard g < 1 else { return 1 }
        return clampUnit(pow(g, 1 / sanitizedExponent(exponent)))
    }

    private static func clampUnit(_ value: Float) -> Float {
        guard !value.isNaN else { return 0 }
        return min(max(value, 0), 1)
    }

    private static func sanitizedExponent(_ exponent: Float) -> Float {
        guard exponent.isFinite, exponent > 0 else { return defaultExponent }
        return exponent
    }
}
