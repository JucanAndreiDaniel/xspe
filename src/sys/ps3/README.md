# src/sys/ps3 - the PlayStation 3

The kit's first machine ([docs/design.md](../../../docs/design.md), "Guests,
hosts and machines").

| File | Contents |
|---|---|
| `machine.cmake` | the machine for `src/files.cmake` (`XSPE_MACHINE=ps3`): its guest ISAs (`ppc`, the Cell PPU as the PowerPC model `cell`; `spu`; `rsx`) and its areas, in load order |
| `files.cmake`, `present.lisp` | the machine's glue to generic areas: the RSX's events (`rsx-event`) to the presenter (`src/present`) |
| `lv2/` | the HLE firmware: LV2 syscalls, the scheduler, the sce/cell libraries (`SYS.PS3.LV2`, [lv2/README.md](lv2/README.md)) |
| `loader/` | SELF/NPDRM, the key tables, PARAM.SFO, the PPU ELF's parameters and imports, the disc's region table and decryption, boot (`SYS.PS3.LOADER`, [loader/README.md](loader/README.md)) |

The file formats it shares with other machines (ELF64, ISO 9660, AES,
inflate, SHA-1) are `src/lib`'s; its CPUs and GPU are `src/isa`'s. Tests:
`tests/sys/ps3/{lv2,loader,auto}`.

## The command line

`kit [options] IMAGE`. The options and settings of every machine, what the
command line refuses and what a run says first are in
[docs/run.md](../../../docs/run.md#options-of-every-machine). This page has
the machine's own.

<!-- modes -->
Modes: `hle` (the first is the default; `-DXSPE_MODE`).

<!-- options -->
| Option | Default | |
|---|---|---|
| `--dump-programs DIR` | none written | write each RSX vertex/fragment program a draw uses, once ("Dumps for debugging") |
| `--interp` | off: the PPU and the SPUs recompiled | interpret every instruction (no recompiler) |
| `--spu-interp` | off: both recompiled | interpret the SPUs' instructions, the PPU's recompiled |
| `--spu-lockstep` | off | check every recompiled SPU block against the interpreter, every slot of its state; refused with `--interp` or `--spu-interp` (they leave no recompiled block), and in a build with host threads |
| `--quantum N` | 10000 | instructions a thread runs before the next one gets the PPU, 1 or more |
| `--dkey KEY` | looked for ("Keys") | the disc key of an encrypted image: 32 hex digits, or a `.dkey` file |
| `--keys DIR` | `keys/` beside the image | where `<image name>.dkey` is looked for |
| `--app-home DIR` | `FS-ROOT/app_home` | the guest's `/app_home` |
| `--tty FILE` | stdout | append the guest's TTY to FILE |
| `--profile` | off | at the end: HLE function and syscall call counts, and where threads spend their slices |
| `--flip-log` | off | a line per flip: `flip N wall_us W virtual_us V draws D clears C transfers T blits B ppu_us P spu_us S plat_us R`, the host's and the virtual microseconds, the RSX's counts since the previous flip, and the host's microseconds since then in PPU slices, SPU runs and the platform's turns (the RSX and the presenter) |
| `--watch ADDR[,LEN]` | none | log each write to LEN bytes (4 by default, 1 to 64) from ADDR: the bytes, the writer (a PPU thread, an SPU, the platform), the pc of its instruction or call, before and after; the PPU runs interpreted (recompiled blocks store straight to memory); needs the deterministic scheduler, so it is refused without `--deterministic` in a build with host threads |

Its own settings (environment variables; the Option cell has the option that sets one):

<!-- settings -->
| Variable | Option | |
|---|---|---|
| `KIT_RSX_DUMP` | `--dump-programs` | the directory RSX programs go to (default: none written) |
| `KIT_DISC_KEY` | `--dkey` | the disc key (hex, or a `.dkey` file; "Keys") |
| `KIT_KEYS_DIR` | `--keys` | where `<image name>.dkey` is looked for ("Keys") |
| `KIT_APP_HOME` | `--app-home` | `/app_home` (default `FS-ROOT/app_home`) |
| `KIT_TTY_OUT` | `--tty` | a file the TTY is appended to (default: stdout) |
| `KIT_BDVD` |  | `/dev_bdvd` as a host directory, when booting an executable rather than an image |
| `KIT_RAP_DIR` |  | where an NPDRM content's `<content id>.rap` is looked for (`src/sys/ps3/loader/README.md`) |
| `KIT_KLICENSEE` |  | an NPDRM klicensee, 32 hex digits (`src/sys/ps3/loader/README.md`) |
