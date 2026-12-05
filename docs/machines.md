<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Machines

Every machine of `src/sys`, and how far it is. A **skeleton** is future planning work: a
README that says what the machine is, what xspe has for it and where work can start, and a
`machine.cmake` that stops a build of it and names what is missing (`tests/sys/skeleton.cmake`
checks that it does). Replace both when the machine's first area is written.

## Machines with code

| Machine | `XSPE_MACHINE` | Where |
|---|---|---|
| PlayStation | `ps1` | `src/sys/ps1` |
| PlayStation 2 | `ps2` | `src/sys/ps2` |
| PlayStation 3 | `ps3` | `src/sys/ps3` |
| PlayStation 4 | `ps4` | `src/sys/ps4` |
| PlayStation 5 (a stub) | `ps5` | `src/sys/ps5` |
| PlayStation Vita | `vita` | `src/sys/vita` |
| Nintendo Switch | `nx` | `src/sys/nx` |
| Nintendo 64 | `n64` | `src/sys/n64` |
| Nintendo DS | `nds` | `src/sys/nds` |
| Nintendo 3DS | `ctr` | `src/sys/ctr` |
| Atari 2600 | `a2600` | `src/sys/a2600` |
| Java (JVM) | `jvm` | `src/sys/jvm` |

## Skeletons

| Machine | `XSPE_MACHINE` | CPU family | CPU status |
|---|---|---|---|
| Panasonic 3DO Interactive Multiplayer | `threedo` | ARM | the ISA is in xspe, this CPU's model is not |
| Zeebo | `zeebo` | ARM | the ISA is in xspe, this CPU's model is not |
| Nintendo Game Boy Advance | `gba` | ARM | the ISA is in xspe, this CPU's model is not |
| Nokia N-Gage | `ngage` | ARM | the ISA is in xspe, this CPU's model is not |
| Generic Android arm64 phone | `android` | ARM | the CPU is in xspe |
| Samsung Galaxy S20+ 5G (Snapdragon 865) | `s20p` | ARM | the CPU is in xspe |
| Nintendo GameCube | `gc` | PowerPC | the ISA is in xspe, this CPU's model is not |
| Nintendo Wii | `wii` | PowerPC | the ISA is in xspe, this CPU's model is not |
| Nintendo Wii U | `wiiu` | PowerPC | the ISA is in xspe, this CPU's model is not |
| Microsoft Xbox 360 | `x360` | PowerPC | the ISA is in xspe, this CPU's model is not |
| Microsoft Xbox | `xbox` | x86 | the CPU is in xspe |
| Fujitsu FM Towns Marty | `towns` | x86 | the ISA is in xspe, this CPU's model is not |
| Generic Q35 machine | `q35` | x86 | the CPU is in xspe |
| Microsoft Xbox One | `xone` | x86 | the CPU is in xspe |
| Microsoft Xbox Series X | `xsx` | x86 | the CPU is in xspe |
| Atari ST | `st` | 68k | the CPU is in xspe |
| Commodore Amiga (500, OCS) | `amiga` | 68k | the CPU is in xspe |
| Apple Macintosh Quadra 800 | `quadra800` | 68k | the CPU is in xspe |
| Atari Jaguar | `jaguar` | 68k | the CPU's ISA is not in xspe |
| SNK Neo Geo (MVS / AES) | `neogeo` | 68k | the CPU's ISA is not in xspe |
| Sega Saturn | `saturn` | SH | the CPU is in xspe |
| Sega Dreamcast | `dc` | SH | the CPU is in xspe |
| Sony PlayStation Portable | `psp` | MIPS | the ISA is in xspe, this CPU's model is not |
| Commodore 64 | `c64` | 8-bit | the CPU is in xspe |
| NEC TurboGrafx-16 / PC Engine | `pce` | 8-bit | the ISA is in xspe, this CPU's model is not |
| Nintendo Game Boy | `gb` | 8-bit | the CPU's ISA is not in xspe |
| Nintendo Game Boy Color | `gbc` | 8-bit | the CPU's ISA is not in xspe |
| NEC PC-FX | `pcfx` | V810 | the CPU's ISA is not in xspe |

## Shared work across the skeletons

Work that more than one skeleton waits on, so it is worth doing once:

- **ARM models of `src/isa/a32`:** ARMv3 (3DO, the Dreamcast's AICA), ARMv4T (GBA, DS's ARM7, N-Gage),
  ARMv5TE (DS's ARM9, 3DS's ARM9, Wii's Starlet), ARMv6/ARMv6K (Zeebo, 3DS's ARM11).
- **A 32-bit PowerPC 750 model of `src/isa/ppc`** with paired singles: GameCube, Wii, Wii U.
- **The x86's system level** (real mode, segments, paging, interrupts): FM Towns Marty, Q35, the Xbox's LLE.
- **New ISAs:** Z80 (Neo Geo) and SM83 (Game Boy, Color) are cousins; V810 (PC-FX); the Jaguar's RISC;
  HuC6280 is a model of `src/isa/m6502`, not a new ISA; Allegrex and its VFPU a model of `src/isa/mips`.
- **OS HLE:** BREW (Zeebo), Symbian (N-Gage), bionic (Android), the 3DS's Horizon, IOS and Cafe OS,
  the Xbox kernels; the Vita's NID machinery (`src/sys/vita/hle`) is the pattern for the PSP.
