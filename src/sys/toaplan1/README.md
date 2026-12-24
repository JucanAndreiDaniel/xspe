<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Toaplan 1 Arcade Board (`src/sys/toaplan1`)

Toaplan 1 dual-CPU arcade hardware (`package :sys.toaplan1`): a 10 MHz Motorola 68000 paired with a Zilog Z80 sound CPU, a Yamaha YM3812 (OPL2) FM chip (`src/dev/audio/opl`) on the Z80's I/O ports, 320×240 4-layer scrolling tilemaps, 128 hardware 16×16 sprites, and 1024-entry RGB555 palette RAM.

## Hardware Map

| Component | Description |
|---|---|
| Main CPU | Motorola 68000 at 10 MHz (`src/isa/m68k`, model `m68000`), Level-4 VBlank autovector IRQ at line 240 |
| Sound CPU | Zilog Z80 (`src/isa/z80`) at 3.5 MHz, ROM `0000h–7FFFh`, 2 KiB shared RAM `8000h–87FFh`; ports `00h`/`10h` players, `20h` coins and start, `30h` coin counters, `40h`/`50h` DIP switches, `60h`/`61h` YM3812, `70h` jumpers |
| Sound Chip | Yamaha YM3812 at 3.5 MHz (48611 samples/s) with its timers' IRQ to the Z80, mono |
| 68000 Memory | `000000h–07FFFFh` 512 KiB Program ROM, `080000h–08FFFFh` 64 KiB Work RAM, `0C0000h–0C07FFh` 2 KiB RGB555 Palette RAM, `100000h–10FFFFh` 4-layer Tilemap RAM, `140000h–1407FFh` 2 KiB Sprite RAM, `180000h–180FFFh` shared RAM on the low bytes, `1C0000h–1C001Fh` scroll regs, `1D0001h` sound reset |
| Video | 320×240: 4 scrolling 64×64 8×8 4-bpp tilemap layers + 128 16×16 4-bpp sprites + 1024-colour RGB555 palette |
| Loader | Flat big-endian 68000 P-ROM or `"TP1!"` multi-ROM bundle (`68K ROM` + `Z80 ROM` + `Tile GFX` + `Sprite GFX`) |

## Source

The sound side is one board's, from [MAME-ARCADE] (BSD-3-Clause, the [MAME] commit of [docs/refs.md](../../../docs/refs.md); facts only), `src/mame/toaplan/toaplan1.cpp`: the 68000 map at line 986 for the shared RAM and the sound reset, the Z80's maps at 1072 and 1078, the chips and clocks from 1893.

Not the board's yet (#4569): the palette, tile and sprite RAM and the scroll registers (it has video controllers at `0C0000h`, `100000h` and `140000h`), the work RAM's size, and the ROM layout. Our scroll registers moved to `1C0000h`, where the board has the controllers' offsets.

## Options

The shared options are in [docs/run.md](../../../docs/run.md#options-of-every-machine).

<!-- modes -->
Modes: `hle` (the first is the default; `-DXSPE_MODE`).

<!-- options -->
| Option | Default | |
|---|---|---|
| `--frame-hash N` | 0: never | print a hash of the screen every N frames |

## Build and Tests

```sh
cmake -B build -DXSPE_MACHINE=toaplan1 -DXSPE_ENABLE_TESTING=ON
ninja -C build
ctest --test-dir build -R "^(toaplan1_|lower_toaplan1_)"
```
