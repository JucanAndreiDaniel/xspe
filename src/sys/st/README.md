<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/st: Atari ST

Motorola 68000 at 8.021 MHz (`src/isa/m68k`, model `m68000` with `XSPE_M68K_BUS`), 512 KiB–4 MiB
ST RAM, optional TOS ROM (`$FC0000` / `$E00000` with `$000000-$000007` reset-vector overlay),
unmapped-address 68000 Bus Errors, ST Shifter planar video (low/medium/high resolutions),
MC68901 MFP timers and vectored IRQs, the YM2149 PSG, MC6850 ACIA stubs, and a GEMDOS `.PRG`/`.TOS`
executable loader with relocation fixups.

## Layout

| File | Role |
|---|---|
| `machine.cmake` | Selects `m68k` (`m68000`), `XSPE_M68K_BUS`, `vk`/`sw` presenter, and binary entry |
| `files.cmake` | Load order for the machine's description |
| `package.lisp` | `:sys.st` package and exports |
| `sched.lisp` | PAL 8.021 MHz timing (512 cycles/line, 313 lines/frame) and guest memory layout |
| `audio.lisp` | The YM2149 on a quarter of the CPU's clock, its samples to the host at 48 kHz |
| `shifter.lisp` | ST Shifter (`$FF8200-$FF8263`): video base, 16-entry 9-bit palette, 320x200x16 / 640x200x4 / 640x400 mono renderer |
| `mfp.lisp` | MC68901 MFP (`$FFFA01-$FFFA2F`): Timers A–D (delay and Timer B HBlank event-count), vectored IPL 6 IRQs |
| `ym2149.lisp` | YM2149 PSG's two places (`$FF8800-$FF88FF`) and MC6850 keyboard/MIDI ACIA (`$FFFC00-$FFFC07`) stubs |
| `mem.lisp` | 24-bit ST memory map, Bus Error generation on unmapped/ROM writes, cycle clock, and `m68k-bus` hooks |
| `prg.lisp` | GEMDOS `.PRG`/`.TOS` loader (basepage + relocation table) and optional `--tos` ROM loader |
| `present.lisp`, `show.lisp` | 640x400 picture hashing and presenter hook |
| `loop.lisp`, `main.lisp` | Power-on reset, frame loop, and CLI options |

## What is described

- **24-bit bus and Bus Errors:** ST RAM (`$000000` up to `--ram`), MMU memory config (`$FF8001`),
  optional TOS ROM at `$FC0000` (192 KiB) or `$E00000` (256 KiB) with `$000000-$000007` reset-vector
  read overlay, and 68000 Bus Error exceptions (vector 2) on unmapped gaps or ROM writes.
- **ST Shifter:** Video base (`$FF8201/$FF8203`), video address counter (`$FF8205/$FF8207/$FF8209`),
  16-colour 9-bit `0RRR0GGG0BBB` palette (`$FF8240-$FF825F`), and scanline rendering of interleaved
  bitplanes for low (320x200, 4-plane), medium (640x200, 2-plane), and high (640x400, 1-plane mono)
  resolutions into a 640x400 output picture.
- **MC68901 MFP and interrupts:** Timers A–D with 2.4576 MHz delay prescalers, Timer B event-count
  mode clocked by active scanlines (for raster splits), IPR/ISR/IMR/IER/VR priority and software/auto
  EOI handling at IPL 6 via `m68k-bus-iack`, plus VBlank (IPL 4) and HBlank (IPL 2) autovectors.
- **YM2149 (`src/dev/audio/ay8910`, `$FF8800-$FF88FF`):** three tone channels, noise and envelope at 2.005 MHz, heard
  at 48 kHz; registers read back, ports A and B are latches (port A holds the drive select lines; no drive reads them
  yet). The chip is on the upper half of the bus: a word or a long write gives it the upper byte of each word, an odd address
  reads FFh. Not verified: the YM2149's 32-step envelope and its volume curve (the description is the AY-3-8910's). The
  STE's DMA sound is not there.
- **GEMDOS `.PRG`/`.TOS` loader:** Parses the 28-byte `$601A` header, populates the 256-byte basepage
  at `$010000`, loads TEXT+DATA at `$010100`, zeroes BSS, and applies relocation fixups.

## Options

The options of every machine are in
[docs/run.md](../../../docs/run.md#options-of-every-machine). This page has
the machine's own.

<!-- modes -->
Modes: `hle` (the default; `-DXSPE_MODE`). Programs run directly from a loaded GEMDOS `.PRG`/`.TOS`
executable (or from an optional local TOS ROM via `--tos`).

<!-- options -->
| Option | Default | |
|---|---|---|
| `--frame-hash N` | 0: never | print a hash of the screen every N frames |
| `--entry ADDR` | 0: from GEMDOS header | override start address in decimal |
| `--ram KIB` | 1024 | ST RAM size in KiB: 512, 1024, 2048 or 4096 |
| `--tos FILE` | none | optional 192 KiB or 256 KiB TOS ROM image |

## Gaps

- The STE's DMA sound, IKBD HD6301 keyboard/mouse protocol, WD1772 floppy controller, ACSI DMA,
  and GEMDOS/BIOS/XBIOS trap HLE are not described yet.
- 68000 timing uses bus-cycle granularity rather than per-instruction cycle tables.

## Inputs

- GEMDOS executables (`.prg`, `.tos`, local only) and optional TOS ROM images (local only). No ROM,
  BIOS, firmware, or disk image goes into git ([docs/tests.md](../../../docs/tests.md)).

## Tests

In an `st` build (`tests/sys/st/tests.cmake`):

- `st_dev`: 24-bit memory map, unmapped-address Bus Error delivery (vector 2), ST Shifter low/med/high
  planar decoding and palette conversion, MC68901 MFP delay timers and Timer B HBlank event-count IRQ,
  YM2149 register R/W, and GEMDOS `.PRG` relocation fixups.
- `st_low` / `lower_st_low`: boots a real 68000 GEMDOS `.PRG` (with relocation fixup) that sets up a
  320x200 4-plane framebuffer, installs an MFP Timer B raster-split handler at vector `$48` (`$0120`)
  and a VBlank handler at vector 28 (`$0070`) to split the palette mid-screen, and checks deterministic
  pixels, sentinel/counters, and frame hash.
- `st_kit`: runs a generated `.prg` file through the `st` kit binary and checks `--peek` and
  `--frame-hash 1`.
