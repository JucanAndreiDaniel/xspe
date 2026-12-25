<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Intel High Definition Audio Controller (`src/dev/audio/hda`)

Reusable description of an Intel High Definition Audio (HDA) controller and
built-in audio codec (CAD 0), package `:dev.audio.hda`, from the *Intel High
Definition Audio Specification, Revision 1.0a* (`[INTEL-HDA]`).

## Scope

- **Controller registers** (`defdevice hda`, 8 KiB BAR0 with `:parts`):
  `GCAP`/`VMIN`/`VMAJ` (`4401h` = 4 ISS, 4 OSS, 64OK), `OUTPAY`/`INPAY`,
  `GCTL` (`CRST`), `WAKEEN`/`STATESTS`, `GSTS`, `INTCTL`/`INTSTS`, `WALCLK`,
  `SSYNC`, `CORBLBASE`/`CORBUBASE`/`CORBWP`/`CORBRP`/`CORBCTL`/`CORBSTS`/
  `CORBSIZE`, `RIRBLBASE`/`RIRBUBASE`/`RIRBWP`/`RINTCNT`/`RIRBCTL`/`RIRBSTS`/
  `RIRBSIZE`, `ICOI`/`ICII`/`ICIS` immediate command interface, `DPLBASE`/
  `DPUBASE`, and 8 Stream Descriptors (`80h..17Ch`: `SDnCTL`/`SDnSTS`/`SDnLPIB`/
  `SDnCBL`/`SDnLVI`/`SDnFIFOW`/`SDnFIFOS`/`SDnFMT`/`SDnBDPL`/`SDnBDPU`).
- **Codec verb responder (CAD 0)**: Root (NID 0), Audio Function Group (NID 1),
  Output DAC (NID 2), Line Out Pin (NID 3), Input ADC (NID 4), and Line In Pin
  (NID 5), answering parameters, stream format, channel/stream ID, amp gain/mute,
  pin widget control, pin sense, config default, power state, and function reset.
- **Stream DMA engine** (`hda-step`): walks 16-byte BDL entries, renders 16-bit
  stereo PCM output, updates `SDnLPIB`, optional DMA Position Buffer, `WALCLK`,
  `SDnSTS.BCIS`, `INTSTS`, and `dev-irq`.
