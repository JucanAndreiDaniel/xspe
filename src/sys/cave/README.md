<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# CAVE 1st-Generation Arcade Board (`src/sys/cave`)

CAVE 1st-Generation 68000 arcade hardware (`package :sys.cave`): a 14 MHz Motorola 68000 paired with an OKI MSM6295 4-channel ADPCM voice chip (`src/dev/audio/msm6295`), 320×240, one scrolling tilemap, 256 hardware 16×16 sprites, and 16384-entry RGB555 palette RAM.

## Hardware Map

| Component | Description |
|---|---|
| Main CPU | Motorola 68000 at 14 MHz (`src/isa/m68k`, model `m68000`), Level-1 VBlank autovector IRQ at line 240 |
| Sound Chip | OKI MSM6295 ADPCM (`src/dev/audio/msm6295`, `800001h`) at 1 MHz, pin 7 high (MAME marks both "not verified"), mono, 48 kHz |
| 68000 Memory | `000000h–07FFFFh` 512 KiB Program ROM, `100000h–10FFFFh` Work RAM, `200000h–20FFFFh` Sprite RAM, `300000h–307FFFh` Layer 0, `400000h–400005h` Layer 0 control, `500000h–50FFFFh` Palette RAM, `600000h`/`600002h` inputs, `800001h` MSM6295 |
| Video | 320×240: one scrolling 64×64 8×8 4-bpp tilemap layer + 256 16×16 4-bpp sprites + 16384-colour RGB555 palette |
| Loader | Flat big-endian 68000 P-ROM or `"CAVE"` multi-ROM bundle (`68K ROM` + `Tile GFX` + `Sprite GFX` + `ADPCM ROM`) |

## Source

The map and the sound chip are one board's, from [MAME-ARCADE] (BSD-3-Clause, the [MAME] commit of [docs/refs.md](../../../docs/refs.md); facts only), `src/mame/atlus/cave.cpp`: the 68000 map at line 1104 and the machine at 2929, which takes its sound from the one at 2905. That board has one tile layer, so the renderer's two other layers are gone, and it has no FM chip.

Not the board's yet (#4569): the formats of the tile, sprite and palette words and the ROM layout. Not modelled: the sprite chip's registers, the interrupt's cause, the watchdog, lamps, hopper and EEPROM.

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
cmake -B build -DXSPE_MACHINE=cave -DXSPE_ENABLE_TESTING=ON
ninja -C build
ctest --test-dir build -R "^(cave_|lower_cave_)"
```
