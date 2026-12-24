<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Taito F2 System Arcade Board (`src/sys/taitof2`)

Taito F2 16-bit dual-CPU arcade board (`package :sys.taitof2`): a 12 MHz Motorola 68000 paired with a 4 MHz Zilog Z80 sound CPU, Yamaha YM2610 OPNB FM/SSG/ADPCM synthesizer (`src/dev/audio/ym2610`), TC0100SCN 320×224 multi-layer tilemap controller, TC0200OBJ 16×16 sprite controller, and 4096-entry RGB555 palette RAM.

## Hardware Map

| Component | Description |
|---|---|
| Main CPU | Motorola 68000 at 12 MHz (`src/isa/m68k`, model `m68000`), Level-4 VBlank autovector IRQ at line 224 |
| Sound CPU | Zilog Z80 at 4 MHz (`src/isa/z80`), 8 KiB Sound RAM, banked Sound ROM, YM2610 Timer IRQ |
| Sound Chip | Yamaha YM2610 OPNB (`src/dev/audio/ym2610` + `src/dev/audio/ay8910` SSG): 4-ch 4-op FM + 3-ch SSG + 6-ch ADPCM-A + 1-ch ADPCM-B, at 8 MHz (24 MHz / 3, [MAME] in docs/refs.md), stereo frames at 48 kHz |
| 68000 Memory | `000000h–0FFFFFh` 1 MiB Program ROM, `100000h–10FFFFh` 64 KiB Work RAM, `200000h–201FFFh` 8 KiB RGB555 Palette RAM, `300000h–30FFFFh` TC0100SCN Tilemap RAM, `320000h–32000Fh` TC0100SCN scroll/control regs, `400000h–403FFFh` TC0200OBJ Sprite RAM, `500000h–500007h` TC0140SYT sound latch, `600000h–60000Fh` JAMMA inputs |
| Video | 320×224: TC0100SCN BG0 + BG1 (64×64 8×8 4-bpp scrolling layers) + FG0 (64×64 text layer) + TC0200OBJ 16×16 4-bpp sprites |
| Loader | Flat big-endian 68000 P-ROM or `"TF2!"` bundle (`68K ROM` + `Z80 ROM` + `Tile GFX` + `Sprite GFX` + `ADPCM-A` + `ADPCM-B`) |

## Build and Tests

```sh
cmake -B build -DXSPE_MACHINE=taitof2 -DXSPE_ENABLE_TESTING=ON
ninja -C build
ctest --test-dir build -R "^(taitof2_|lower_taitof2_)"
```

<!-- modes -->
Modes: `hle` (`-DXSPE_MODE`).

<!-- options -->
| Option | Default | |
|---|---|---|
| `--frame-hash N` | 0: never | print a hash of the screen every N frames |
