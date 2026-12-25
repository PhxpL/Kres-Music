#ifndef KRES_STRETCH_H
#define KRES_STRETCH_H

#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/// A C face for Signalsmith Stretch, used to move a song to another key without changing its speed.
typedef struct KresPitchShifter KresPitchShifter;

/// Allocates everything it needs, so call it away from the audio thread.
KresPitchShifter *kres_pitch_create(int channels, double sample_rate);
void kres_pitch_destroy(KresPitchShifter *shifter);

void kres_pitch_reset(KresPitchShifter *shifter);
void kres_pitch_set_semitones(KresPitchShifter *shifter, float semitones);
/// Input and output must not overlap. There is one pointer for each channel.
void kres_pitch_process(KresPitchShifter *shifter, float *const *input, float *const *output, int frames);
/// How many frames later than its input the sound comes out.
int kres_pitch_latency(const KresPitchShifter *shifter);

#ifdef __cplusplus
}
#endif

#endif
