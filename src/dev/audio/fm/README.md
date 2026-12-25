<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/dev/audio/fm: shared Yamaha FM synthesis core

Shared Data-Oriented FM synthesis primitives (`:dev.audio.fm`) reused across Yamaha OPM/OPN/OPLL/OPNB/OPN2
chips (`src/dev/audio/ym2151`, `ym2203`, `ym2413`, `ym2610`, `ym2612`):

- **`deffm`:** a voice of operators as lines (pitch, levels, envelopes, feedback, algorithm), from which its function is made and
  `fm-facts` reads what an OPL needs. The form's manual is above it in `fm.lisp`; the YM2151 is the example.
- **Tables:** 64-entry quarter-sine (`*fm-qsin*`), 64-entry exponential attenuation (`*fm-exp64*`),
  10-bit 14-bit sine/exp (`*fm-sin10*`, `*fm-exp10*`), OPN detune (`*fm-detune-tab*`), OPN LFO (`*fm-lfo-div*`, `*fm-pm-tab*`),
  and OPM/OPN register-slot permutation (`*fm-slot-from-reg*`).
- **Operator maths:** `fm-sin-eval`, `fm-wave10`, `fm-sine`, `fm-atten`, `fm-feedback`, `fm-mul-inc`,
  `fm-keycode`, `fm-ksr`, `fm-detune`, `fm-opn-phase-inc`, `fm-lfo-am`, `fm-lfo-am-atten`, `fm-lfo-pm-delta`, `fm-clamp16`.
- **Envelope:** `fm-eg-rate` and `fm-eg-inc`, what a rate moves the level by at a clock; `fm-eg-next` and `fm-step-op-eg`,
  one clock of the OPM's and OPN's envelope; `fm-ssg-eg-level`, `fm-eg-next-ssg`, and `fm-step-op-eg-ssg` for OPN2 SSG-EG.
  `deffm` makes the key function from the same rates.
- **Connections:** `fm-eval-4op-alg` (all 8 OPM/OPN 4-operator algorithms).
- **Timers (`fm-timers`):** shared OPM/OPN Timer A (10-bit) and Timer B (8-bit, /16 prescaler)
  register control, stepping, overflow flags, and IRQ predicate.
