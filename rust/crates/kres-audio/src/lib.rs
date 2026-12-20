use serde::{Deserialize, Serialize};
use std::f64::consts::PI;

/// Sleep timer modes mirroring the approved design (`Audio Labs` sheet).
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default)]
pub enum SleepTimerMode {
    #[default]
    Off,
    Seconds(u64),
    EndOfTrack,
}

/// Pure-Rust sleep timer with smooth 3-second fade-out gain multiplier.
#[derive(Debug, Clone, Default)]
pub struct SleepTimer {
    mode: SleepTimerMode,
    remaining_ms: u64,
}

impl SleepTimer {
    pub const FADE_OUT_MS: u64 = 3_000;

    pub fn set(&mut self, mode: SleepTimerMode) {
        self.mode = mode;
        self.remaining_ms = match mode {
            SleepTimerMode::Seconds(secs) => secs.saturating_mul(1000),
            SleepTimerMode::Off | SleepTimerMode::EndOfTrack => 0,
        };
    }

    pub fn mode(&self) -> SleepTimerMode {
        self.mode
    }

    pub fn remaining_secs(&self) -> u64 {
        self.remaining_ms.div_ceil(1000)
    }

    /// Advances the timer by `elapsed_ms`. Returns `(gain_multiplier, should_pause)`.
    pub fn tick(&mut self, elapsed_ms: u64) -> (f32, bool) {
        match self.mode {
            SleepTimerMode::Off | SleepTimerMode::EndOfTrack => (1.0, false),
            SleepTimerMode::Seconds(_) => {
                self.remaining_ms = self.remaining_ms.saturating_sub(elapsed_ms);
                if self.remaining_ms == 0 {
                    self.mode = SleepTimerMode::Off;
                    (0.0, true)
                } else if self.remaining_ms < Self::FADE_OUT_MS {
                    let ratio = self.remaining_ms as f32 / Self::FADE_OUT_MS as f32;
                    // Equal-power fade curve for natural perceived volume decay.
                    ((ratio * std::f32::consts::FRAC_PI_2).sin(), false)
                } else {
                    (1.0, false)
                }
            }
        }
    }

    /// Called when the current track ends. Returns `true` if playback should stop.
    pub fn on_track_ended(&mut self) -> bool {
        if self.mode == SleepTimerMode::EndOfTrack {
            self.mode = SleepTimerMode::Off;
            true
        } else {
            false
        }
    }
}

/// Real-time RMS silence detector for Skip Silence.
#[derive(Debug, Clone)]
pub struct SilenceDetector {
    pub enabled: bool,
    pub threshold_dbfs: f32,
    pub min_silence_ms: u64,
    accumulated_silence_ms: u64,
}

impl Default for SilenceDetector {
    fn default() -> Self {
        Self {
            enabled: false,
            threshold_dbfs: -42.0,
            min_silence_ms: 250,
            accumulated_silence_ms: 0,
        }
    }
}

impl SilenceDetector {
    /// Inspects interleaved PCM samples (`-1.0..=1.0`) and returns `true` if this chunk should be skipped.
    pub fn should_skip(&mut self, samples: &[f32], chunk_ms: u64) -> bool {
        if !self.enabled || samples.is_empty() {
            self.accumulated_silence_ms = 0;
            return false;
        }
        // Matches the -120 dBFS floor (rms <= 1e-6) and treats NaN as non-silent.
        if self.threshold_dbfs.is_nan() || self.threshold_dbfs <= -120.0 {
            self.accumulated_silence_ms = 0;
            return false;
        }

        // `20 * log10(sqrt(sum_sq / n)) < threshold_dbfs` is algebraically equivalent to
        // `sum_sq < n * 10^(threshold_dbfs / 10)` (avoids `sqrt` and `log10` on every buffer).
        let threshold_power = 10.0_f64.powf(f64::from(self.threshold_dbfs) / 10.0);
        let threshold_sum_sq = threshold_power * samples.len() as f64;

        // 4-lane unrolled accumulation unlocks NEON/AVX auto-vectorization, and checking every
        // 64 samples exits early on normal non-silent audio.
        let mut sum_sq = 0.0_f64;
        let (blocks, remainder) = samples.as_chunks::<64>();
        for block in blocks {
            let mut acc = [0.0_f64; 4];
            let (quads, _) = block.as_chunks::<4>();
            for chunk in quads {
                let s0 = f64::from(chunk[0]);
                let s1 = f64::from(chunk[1]);
                let s2 = f64::from(chunk[2]);
                let s3 = f64::from(chunk[3]);
                acc[0] += s0 * s0;
                acc[1] += s1 * s1;
                acc[2] += s2 * s2;
                acc[3] += s3 * s3;
            }
            sum_sq += (acc[0] + acc[1]) + (acc[2] + acc[3]);
            if sum_sq >= threshold_sum_sq {
                self.accumulated_silence_ms = 0;
                return false;
            }
        }
        for &s in remainder {
            let v = f64::from(s);
            sum_sq += v * v;
        }

        if sum_sq < threshold_sum_sq {
            self.accumulated_silence_ms = self.accumulated_silence_ms.saturating_add(chunk_ms);
            self.accumulated_silence_ms >= self.min_silence_ms
        } else {
            self.accumulated_silence_ms = 0;
            false
        }
    }
}

/// 10-band ISO graphic EQ center frequencies (Hz).
pub const ISO_10_BANDS_HZ: [f64; 10] = [
    32.0, 64.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0,
];

/// Normalized biquad peaking filter coefficients (RBJ Audio EQ Cookbook).
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq)]
pub struct BiquadCoeffs {
    pub b0: f64,
    pub b1: f64,
    pub b2: f64,
    pub a1: f64,
    pub a2: f64,
}

pub fn peaking_eq_coeffs(sample_rate: f64, freq_hz: f64, gain_db: f64, q: f64) -> BiquadCoeffs {
    if !sample_rate.is_finite()
        || sample_rate <= 0.0
        || !freq_hz.is_finite()
        || !gain_db.is_finite()
        || !q.is_finite()
    {
        return BiquadCoeffs {
            b0: 1.0,
            b1: 0.0,
            b2: 0.0,
            a1: 0.0,
            a2: 0.0,
        };
    }

    let a = 10.0_f64.powf(gain_db / 40.0);
    let omega = 2.0 * PI * (freq_hz / sample_rate).clamp(0.0001, 0.49);
    let sin_w = omega.sin();
    let cos_w = omega.cos();
    let alpha = sin_w / (2.0 * q.max(0.1));

    let b0 = 1.0 + alpha * a;
    let b1 = -2.0 * cos_w;
    let b2 = 1.0 - alpha * a;
    let a0 = 1.0 + alpha / a;
    let a1 = -2.0 * cos_w;
    let a2 = 1.0 - alpha / a;

    BiquadCoeffs {
        b0: b0 / a0,
        b1: b1 / a0,
        b2: b2 / a0,
        a1: a1 / a0,
        a2: a2 / a0,
    }
}

/// Computes linear gain for `-14 LUFS` loudness normalization clamped to safe headroom.
pub fn lufs_normalization_gain(measured_lufs: f32, target_lufs: f32) -> f32 {
    if !measured_lufs.is_finite() || !target_lufs.is_finite() {
        return 1.0;
    }
    let delta_db = (target_lufs - measured_lufs).clamp(-12.0, 6.0);
    10.0_f32.powf(delta_db / 20.0)
}

/// Telemetry snapshot surfaced in the **Stats for Nerds** Liquid Glass popover.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct AudioTelemetry {
    pub container: String,
    pub codec: String,
    pub sample_rate_hz: u32,
    pub bit_depth: u16,
    pub bitrate_kbps: u32,
    pub channels: u8,
    pub output_device: String,
    pub buffer_health_ms: u32,
    pub lufs_gain_db: f32,
    pub source_route: String,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sleep_timer_fades_out_and_pauses() {
        let mut timer = SleepTimer::default();
        timer.set(SleepTimerMode::Seconds(10));
        let (g1, p1) = timer.tick(5_000);
        assert_eq!(g1, 1.0);
        assert!(!p1);

        let (g2, p2) = timer.tick(3_500);
        assert!(g2 < 1.0 && g2 > 0.0);
        assert!(!p2);

        let (g3, p3) = timer.tick(2_000);
        assert_eq!(g3, 0.0);
        assert!(p3);
    }

    #[test]
    fn sleep_timer_end_of_track_stops_once() {
        let mut timer = SleepTimer::default();
        timer.set(SleepTimerMode::EndOfTrack);
        assert!(timer.on_track_ended());
        assert!(!timer.on_track_ended());
    }

    #[test]
    fn silence_detector_skips_dead_air() {
        let mut det = SilenceDetector {
            enabled: true,
            threshold_dbfs: -40.0,
            min_silence_ms: 200,
            accumulated_silence_ms: 0,
        };
        assert!(!det.should_skip(&[0.0; 128], 100));
        assert!(det.should_skip(&[0.0; 128], 150));
        assert!(!det.should_skip(&[0.5; 128], 100));
    }

    #[test]
    fn lufs_normalization_clamps_gain() {
        assert!((lufs_normalization_gain(-14.0, -14.0) - 1.0).abs() < 1e-4);
        assert!(lufs_normalization_gain(-8.0, -14.0) < 1.0);
        assert!(lufs_normalization_gain(-40.0, -14.0) <= 2.01);
        assert_eq!(lufs_normalization_gain(f32::NAN, -14.0), 1.0);
    }

    #[test]
    fn peaking_eq_returns_unity_on_invalid_inputs() {
        let unity = BiquadCoeffs {
            b0: 1.0,
            b1: 0.0,
            b2: 0.0,
            a1: 0.0,
            a2: 0.0,
        };
        assert_eq!(peaking_eq_coeffs(0.0, 1000.0, 6.0, 1.0), unity);
        assert_eq!(peaking_eq_coeffs(48_000.0, f64::NAN, 6.0, 1.0), unity);
        let valid = peaking_eq_coeffs(48_000.0, 1000.0, 0.0, 1.0);
        assert!((valid.b0 - 1.0).abs() < 1e-9);
    }
}
