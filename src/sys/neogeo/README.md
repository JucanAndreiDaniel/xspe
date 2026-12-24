<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/neogeo: Neo Geo (MVS / AES)

Motorola 68000 at 12 MHz (`src/isa/m68k`, model `m68000`, `XSPE_M68K_BUS`), Zilog Z80 at 4 MHz
(`src/isa/z80`), LSPC2 video (320x224 fix and sprite layers, 68 KiB VRAM, dual-bank palette RAM),
and a raw P-ROM / single-file `.neo` container loader.

## Layout

| File | Role |
|---|---|
| `machine.cmake` | Selects `m68k` (`m68000`), `z80`, `XSPE_M68K_BUS`, and binary entry |
| `files.cmake` | Load order for the machine's description |
| `package.lisp` | `:sys.neogeo` package and exports |
| `sched.lisp` | 24 MHz master clock, memory layout constants, CPUs, and LSPC event slots |
| `audio.lisp` | The sound output: the YM2610 at 8 MHz, 48 kHz stereo |
| `cart.lisp` | Raw P-ROM and `.neo` (`NEO\x01`) container loader plus optional BIOS/S/M/C ROM loaders |
| `lspc.lisp` | LSPC2 VRAM (SCB1-4 + 40x32 fix map), dual-bank palette RAM, IRQs, and 320x224 scanline renderer |
| `z80bus.lisp` | 4 MHz Z80 bus (banked M1 ROM, 2 KiB RAM, 68000 sound latch/NMI, YM2610 ports and sample ROMs) |
| `mem.lisp` | 68000 24-bit memory map, system control latches, backup RAM, watchdog, controller/DIP registers |
| `present.lisp`, `show.lisp` | 320x224 picture hashing and presenter hook |
| `loop.lisp`, `main.lisp` | Power-on reset, deterministic frame loop, and CLI options |

## What is described

- **68000 memory map:** P-ROM (`000000h-0FFFFFh`, with BIOS/cart vector swap at `000000h-00007Fh`),
  64 KiB Work RAM (`100000h`), bankswitched P-ROM (`200000h`, bank register `2FFFF0h`), controller/DIP
  and watchdog registers (`300000h-38FFFFh`), system latches (`3A0000h`: shadow mode, vector swap,
  backup RAM lock/unlock, palette bank select), LSPC2 registers (`3C0000h`), dual-bank 8 KiB palette RAM
  (`400000h`), 2 KiB memory card (`800000h`), 128 KiB BIOS (`C00000h`), and 64 KiB MVS Backup RAM (`D00000h`).
- **LSPC2 video:** 320x224 scanline renderer supporting backdrop colour (palette entry `FFFh`),
  up to 380 sprites (SCB1/SCB3/SCB4, sticky chaining, H/V flip, 4bpp 16x16 C-ROM tiles), and the 40x28
  Fix layer (4bpp 8x8 S-ROM tiles), plus VBlank (level 1) and raster timer (level 2) autovectored IRQs.
- **Z80 sound CPU:** 4 MHz Z80 with banked M1 ROM, 2 KiB RAM, 68000 command/reply latch (`320000h` <->
  Z80 ports `00h`/`0Ch`) with NMI delivery.
- **Sound:** YM2610 (FM, SSG, ADPCM-A, ADPCM-B), run with the Z80 to the 68000's time, 48 kHz stereo.

## Gaps

- Sound: the YM2610 is heard (FM, SSG, ADPCM-A and ADPCM-B; ports `04h-07h`, its IRQ to the Z80). The ADPCM
  samples are a `.neo` container's V1 and V2: a raw P-ROM has none.
- Sprite horizontal/vertical
  shrinking tables (SCB2), calendar RTC (`uPD4990A`), and 68000 recompiler glue are not described yet.

## Tests

In a `neogeo` build (`tests/sys/neogeo/tests.cmake`):

- `neogeo_dev`: memory map, system latches (palette bank switching, backup RAM lock/unlock, shadow mode),
  watchdog kicks, LSPC2 VRAM auto-increment and raster/VBlank IRQ ack, and 68000 <-> Z80 sound latch.
- `neogeo_low` / `lower_neogeo_low`: runs real 68000 machine code (assembled with `m68k-assemble`) and a
  real Z80 NMI handler together: configures palette RAM, draws Fix and Sprite tiles via LSPC2 VRAM,
  exchanges a command/reply with the Z80, handles VBlank level-1 IRQs, kicks the watchdog, and verifies
  deterministic framebuffer pixels and hash.
- `neogeo_kit`: runs a generated `.neo` container image through the `neogeo` binary with `--peek` and
  `--frame-hash 1`.

<!-- modes -->
Modes: `hle` (`-DXSPE_MODE`).

<!-- options -->
| Option | Default | |
|---|---|---|
| `--frame-hash N` | 0: never | print a hash of the screen every N frames |
| `--aes` | off (MVS) | emulate home AES mode instead of arcade MVS |
| `--bios FILE` | none | optional 128 KiB System BIOS ROM |
| `--srom FILE` | none | optional Fix layer S-ROM |
| `--crom FILE` | none | optional Sprite C-ROM |
| `--mrom FILE` | none | optional Z80 M1 sound ROM |
