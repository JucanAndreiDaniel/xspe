<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Intel ICH AC'97 Audio Controller (`src/dev/audio/ac97`)

Reusable description of the Intel ICH AC'97 audio controller and AC'97 2.3
codec mixer, package `:dev.audio.ac97`, from the *Intel Audio Codec '97
Revision 2.3 Specification* (`[AC97-23]`) and *Intel 82801AA/82801AB/82801BA
ICH Programmer's Reference Manual* (`[INTEL-ICH]`).

## Scope

- **NAM (Native Audio Mixer, BAR0, 256 bytes)** (`defdevice ac97-nam` 16-bit):
  `RESET`, Master / Aux Out / Mono / Tone / PC Beep / Phone / Mic / Line In /
  CD / Video / Aux In / PCM Out volumes, Record Select & Gain, General Purpose,
  3D Control, Powerdown Ctrl/Stat (`000Fh` ready), Extended Audio ID (`VRA`) &
  Control, Front/Surround/LFE/ADC/Mic sample rates (default 48 kHz), and Vendor
  IDs (`8384:7600`).
- **NABM (Native Audio Bus Master, BAR1, 64 bytes)** (`defdevice ac97-nabm` 32-bit):
  3 bus-master DMA channels (PCM In `00h`, PCM Out `10h`, Mic In `20h`) each
  with `BDBAR`, `CIV`, `LVI`, `SR` (`DCH`/`CELV`/`LVBCI`/`BCIS`/`FIFOE`),
  `PICB`, `PIV`, and `CR` (`RPBM`/`RR`/`LVBIE`/`FEIE`/`IOCE`), plus global
  `GLOB_CNT` (`2Ch`), `GLOB_STA` (`30h`, `PCR` ready), and `CAS` (`34h`).
- **32-entry BDL DMA Engine** (`ac97-step`): walks 8-byte Buffer Descriptor
  List entries, streams 16-bit stereo PCM with Master + PCM Out mute/attenuation,
  updates `CIV`/`PIV`/`PICB`, and raises `BCIS`/`LVBCI` interrupts.
