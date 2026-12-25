<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Ensoniq AudioPCI ES1370 (`src/dev/audio/es1370`)

Reusable description of the Ensoniq AudioPCI ES1370 PCI sound card and AK4531
mixer codec, package `:dev.audio.es1370`, from the *Ensoniq ES1370 / AudioPCI
Hardware Specification* *(unverified where register details follow Linux ALSA
`ens1370.c` / QEMU `es1370.c` conventions)* (`[ES1370]`).

## Scope

- **Registers** (`defdevice es1370`, 64-byte PCI I/O BAR0 with `:parts`):
  `CONTROL` (`00h`), `STATUS` (`04h`), `UART` data/status/control (`08h..0Bh`),
  `MEMPAGE` (`0Ch`), `CODEC` AK4531 serial write (`10h`), `SCTRL` (`20h`),
  `DAC1_SCOUNT` (`24h`), `DAC2_SCOUNT` (`28h`), `ADC_SCOUNT` (`2Ch`), and
  page-multiplexed PCI DMA frame address/size registers at `30h..3Fh` (Page
  `0Ch` = DAC1/DAC2, Page `0Dh` = ADC).
- **AK4531 Codec**: 26 internal 8-bit mixer/volume registers (`00h..19h`).
- **DMA Audio Engine** (`es1370-step`): renders 8-bit unsigned / 16-bit signed
  mono or stereo PCM from DAC1 and DAC2, mixes with AK4531 Master/Voice
  attenuation, advances ADC DMA, tracks sample countdowns (`SCOUNT`) and loop
  modes, and raises/clears `STATUS.DAC1`/`DAC2`/`ADC` and `dev-irq`.
