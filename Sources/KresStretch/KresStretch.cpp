#include "include/KresStretch.h"
#include "signalsmith-stretch.h"

struct KresPitchShifter {
    signalsmith::stretch::SignalsmithStretch<float> stretch;
    float tonalityLimit = 0;
};

KresPitchShifter *kres_pitch_create(int channels, double sample_rate) {
    auto *shifter = new KresPitchShifter;
    shifter->stretch.presetDefault(channels, static_cast<float>(sample_rate));
    // Above 8 kHz the sound is moved less, which keeps cymbals and breath natural.
    shifter->tonalityLimit = static_cast<float>(8000.0 / sample_rate);
    return shifter;
}

void kres_pitch_destroy(KresPitchShifter *shifter) { delete shifter; }

void kres_pitch_reset(KresPitchShifter *shifter) { shifter->stretch.reset(); }

void kres_pitch_set_semitones(KresPitchShifter *shifter, float semitones) {
    shifter->stretch.setTransposeSemitones(semitones, shifter->tonalityLimit);
}

void kres_pitch_process(KresPitchShifter *shifter, float *const *input, float *const *output, int frames) {
    shifter->stretch.process(input, frames, output, frames);
}

int kres_pitch_latency(const KresPitchShifter *shifter) {
    return shifter->stretch.inputLatency() + shifter->stretch.outputLatency();
}
