# src/core/audio - the abstract audio state

Package `CORE` (uses `CL`). One abstract model of sound shared by every
machine and every audio host ([docs/audio.md](../../../docs/audio.md)), in
the static subset of [docs/lisp.md](../../../docs/lisp.md). Loaded as part
of `XSPE_CORE` via `src/core/audio/files.cmake` in the exact load order
after `src/core/callplan.lisp`.

| File | Contents |
|---|---|
| `audio.lisp` | canonical enumerations (`defaudenum`, `aud-code`), voice banks (`defaudbank`), arithmetic (`aud-sat16`, `aud-q15`, `aud-f32-s16`), interpolation/resampling (`aud-rs`, `aud-rs-feed`, `aud-rs-hold-ticks`), envelopes, pans, filters (`aud-one-pole`, `aud-biquad-step`), delays, I3DL2 parameters, and the event queue (`aud-evq`) |
| `adpcm.lisp` | ADPCM: a kind is a row (`defadpcm`) and the decoder comes out of it: with a step of its own (its steps, moves, rounding and ends: `adpcm-decode`), or with a filter over the samples before (its weights, rounding, ranges and ends: `with-adpcm`, `adpcm-next`). The rows of IMA, XA (the PS1's and PS2's voices too) and DSP-ADPCM, and in each chip's file that chip's |
| `audfm.lisp` | FM voices: the OPL2/OPL3 (YM3812/YMF262) operator, envelope, waveform, LFO, rhythm, and connection rules (`aud-fm`, `aud-fm-write`, `aud-fm-sample`); loaded by `src/dev/audio/opl`, not part of `XSPE_CORE` |
| `audmix.lisp` | multi-source mixing: streams at their own rates resampled into per-source FIFOs and summed saturated at the output rate (`aud-src`, `aud-src-push`, `aud-src-take`) |
| `audwt.lisp` | wavetable voices: up to 64 voices over a sample bank, loops, volume ramps, LFOs, and note/instrument synthesis (`aud-wt`, `aud-wti`, `aud-wt-key-on`, `aud-wt-key-off`); loaded by `src/lib`, not part of `XSPE_CORE` |

The output stage (`host-audio-*`, `aout-*`, `audio-put`) and synthesizer
driver (`synchip.lisp`, `synth.lisp`) remain in [src/lib](../../lib/README.md).

Tests: `core_audio` (`tests/core/audio.lisp`), `core_adpcm` and
`core_adpcm_slips` (`tests/core/adpcm.lisp`, `adpcmslips.lisp`), `core_audrs`
(`tests/core/audrs.lisp`), `lower_audfm` (`tests/core/audfm.lisp`), and
`core_audwt` (`tests/core/audwt.lisp`).
