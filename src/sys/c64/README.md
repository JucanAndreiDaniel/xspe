<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/c64: Commodore 64

MOS 6510 (`src/isa/m6502`, model `mos6510`, cycle-by-cycle `XSPE_M6502_BUS` and built-in `$0000`/`$0001`
I/O port for PLA banking), 64 KiB Main RAM, 1 KiB Color RAM, PAL VIC-II (`6569`), dual MOS 6526 CIAs
(CIA1 IRQ + CIA2 NMI & VIC bank select), the SID, and a `.prg` loader.

## Layout

| File | Role |
|---|---|
| `machine.cmake` | Selects `m6502` (`mos6510`), `XSPE_M6502_BUS`, `vk`/`sw` presenter, and binary entry |
| `files.cmake` | Load order for the machine's description |
| `package.lisp` | `:sys.c64` package and exports |
| `sched.lisp` | PAL 985,248 Hz timing (63 cycles/line, 312 lines/frame) and guest memory layout |
| `audio.lisp` | The SID on the CPU's clock, its samples to the host at 48 kHz |
| `font.lisp` | Original 8x8 fallback screen-code font when no external character ROM is loaded |
| `cia.lisp` | MOS 6526 CIA1 (`$DC00`, CPU IRQ, joystick ports) and CIA2 (`$DD00`, CPU NMI, VIC bank) |
| `vic.lisp` | VIC-II 6569: 16-colour palette, text/multicolour/bitmap/sprite scanline renderer, raster IRQ |
| `mem.lisp` | 6510 `$0000`/`$0001` PLA banking, the SID, Color RAM, and `m6502-bus` callbacks |
| `prg.lisp` | `.prg` loader (with BASIC `SYS` stub auto-detection) and optional `--basic`/`--kernal`/`--chargen` loaders |
| `present.lisp`, `show.lisp` | 384x272 picture hashing and presenter hook |
| `loop.lisp`, `main.lisp` | Power-on reset, frame loop, and CLI options |

## What is described

- **MOS 6510 & PLA banking:** 64 KiB RAM with `$0000`/`$0001` (`LORAM`, `HIRAM`, `CHAREN`) banking
  of BASIC (`$A000-$BFFF`), I/O vs Character ROM (`$D000-$DFFF`), and KERNAL (`$E000-$FFFF`), with writes
  to ROM windows passing through to underlying RAM.
- **VIC-II (PAL 6569):** 384x272 frame (320x200 active area + `$D020` border), Standard Text,
  Multicolour Text, Standard Bitmap, Multicolour Bitmap, 8 hardware sprites (24x21, hires/multicolour,
  X/Y expand), and 9-bit raster compare IRQ (`$D011`/`$D012`/`$D019`/`$D01A`).
- **CIA1 & CIA2 (6526):** Timers A & B (continuous, one-shot, and Timer B cascading Timer A underflows),
  ICR flag/mask logic driving CPU IRQ (CIA1) and falling-edge NMI (CIA2), joystick ports, and CIA2 PRA
  bits 1..0 VIC-II 16 KiB bank selection.
- **SID (`src/dev/audio/sid`, `$D400-$D7FF`):** three voices, their envelopes and the filter, a step a CPU cycle
  (985,248 Hz), heard at 48 kHz; OSC3 and ENV3 read voice 3, the paddle inputs read FFh. Not verified: the 6581's and
  the 8580's analogue filter curves (the chip's description has one linear filter); a resonance can pass full scale.
  Missing: samples played by writes to the volume (D418h) are silent, for a real chip's mix has an offset and ours is 0.
- **PRG loader:** Loads 2-byte little-endian load-address `.prg` executables directly into RAM and
  auto-detects BASIC `SYS nnnn` stubs at `$0801`.

## Gaps

- VIC-II bad-line cycle stealing (`RDY` stalls), keyboard matrix scanning, and
  1541 disk drive (`IEC` serial bus) are not described yet.

## Tests

In a `c64` build (`tests/sys/c64/tests.cmake`):

- `c64_dev`: 6510 `$0000`/`$0001` PLA banking (BASIC/KERNAL/CHAR/I/O/all-RAM and write-through),
  CIA1/CIA2 timers and IRQ/NMI generation, VIC-II bank switching via CIA2 PRA, and text/bitmap rendering.
- `c64_low` / `lower_c64_low`: boots a real 6502 `.prg` (with a `$0801` BASIC `SYS 2064` stub!) that
  configures border/background colours, writes text to `$0400` + Color RAM `$D800`, installs a VIC-II
  raster IRQ handler at `$FFFE/$FFFF` that changes `$D020` mid-frame for a raster split and counts IRQs,
  and verifies deterministic screen pixels and frame hash.
- `c64_kit`: runs a generated `.prg` file through the `c64` binary and checks `--peek` and `--frame-hash 1`.

<!-- modes -->
Modes: `hle` (`-DXSPE_MODE`).

<!-- options -->
| Option | Default | |
|---|---|---|
| `--frame-hash N` | 0: never | print a hash of the screen every N frames |
| `--entry ADDR` | 0: auto from SYS or load address | override PRG start address in decimal |
| `--basic FILE` | none | optional 8 KiB BASIC ROM |
| `--kernal FILE` | none | optional 8 KiB KERNAL ROM |
| `--chargen FILE` | none | optional 4 KiB Character ROM |
