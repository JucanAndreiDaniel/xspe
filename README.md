# xspe
<p align="center">
  <img src="./dist/mascot.svg" alt="The xspe mascot" width="200"><br>
  <b>The xspe mascot</b>
</p>

A meta-recompiler: a program that makes recompilers. Each ISA and machine is
described once, from its specification, as a behaviour description in Common
Lisp (`src/`). At build time **ctil**, the Clisp TranspILer (`tools/ctil/`),
lowers the descriptions to C99 and generates from them a recompiler for the
chosen guest/host pair, so every ISA can play guest or host. The first
machine built this way is the PlayStation 3 (hence the name), followed by
the PS1.

## Contents

| Document | What it covers |
|---|---|
| [docs/run.md](docs/run.md) | The emulator binary: building, the mode (`hle`, `mle`, `lle`), time and guest threads a run says first, the options of every machine and of each one, what the command line refuses, settings (`KIT_*`), keys, the pad, save states, dumps, profiling |
| [docs/machines.md](docs/machines.md) | Every machine of `src/sys`: the ones with code, the skeletons, the work they share |
| [docs/design.md](docs/design.md) | Goals, decisions, guests, hosts and machines, repository layout |
| [docs/isa.md](docs/isa.md) | Adding an ISA, as a guest or a host: layout, encodings, semantics, generating from a spec, isel tiles, cost models, the recompiler's interface, tests, a checklist (`src/isa/rv64` is the example) |
| [docs/lisp.md](docs/lisp.md) | Writing the description: the static subset, the core vocabulary, ISAs |
| [docs/norm.md](docs/norm.md) | The normalized vocabulary: the one set of core forms every ISA is described in |
| [docs/float.md](docs/float.md) | Floating point: the IEEE primitives every ISA's float semantics is written with |
| [docs/a64-from-sail.md](docs/a64-from-sail.md), [docs/a32-from-sail.md](docs/a32-from-sail.md) | The ISAs taken from Sail models: SM53, SM86 and A64 from ScarletNX's, AArch32's A32, T32 and T16 |
| [docs/ctil.md](docs/ctil.md) | The transpiler: reader, evaluator, lowering, resolutes |
| [docs/isel.md](docs/isel.md) | Guest to host translation: the generic matcher, the pairs PowerPC to x86-64 and SPU to SPIR-V |
| [docs/meta.md](docs/meta.md) | The meta-recompiler: how ctil generates a recompiler from the descriptions; rules synthesised and proved (SAT) at build time, an RVSDG per region at run time, the plan |
| [docs/rec.md](docs/rec.md) | The recompiler: x86-64 code from the isel plans, register map, trampolines, code cache |
| [docs/cost.md](docs/cost.md) | Cost models of the host ISAs (from ucas), chosen at build time |
| [docs/gfx.md](docs/gfx.md) | The abstract graphics state: one model of rasterization the RSX, the PS1 GPU, the GS and Vulkan write; combining, texels, formats and layouts, rasterization rules, exactness |
| [docs/shade.md](docs/shade.md) | Shader programs: the abstract programmable pipeline, the RSX's vertex and fragment programs, their translation to SPIR-V |
| [docs/texfmt.md](docs/texfmt.md) | Texture, vertex and surface formats: one vocabulary, derived host formats and conversions, layouts, the texture cache |
| [docs/tests.md](docs/tests.md) | Tests: golden files, accepting output, the ECL oracle, generated files, the documentation's check |
| [docs/refs.md](docs/refs.md) | References: specifications, papers and projects the description relies on |
| `src/isa/*/README.md`, `src/sys/ps3/*/README.md`, `src/present/README.md` | Each ISA, the PS3's firmware and loader, the presenter |
| [src/sys/ps1/README.md](src/sys/ps1/README.md) | The PS1 machine (`-DXSPE_MACHINE=ps1`): its hardware, its HLE BIOS, its state |
| [src/sys/n64/README.md](src/sys/n64/README.md) | The N64 machine (`-DXSPE_MACHINE=n64`): its hardware around the VR4300, RSP and RDP, the HLE boot, the areas' contracts |
| [src/sys/ps4/README.md](src/sys/ps4/README.md) | The PS4 machine (`-DXSPE_MACHINE=ps4`): x86-64 as a guest, its address space, the game |
| [src/sys/orbis/README.md](src/sys/orbis/README.md) | The Orbis OS family's shared area (PS4, PS5): SELF/ELF and PRX loading, NIDs, the kernel HLE |
| [src/sys/ps5/README.md](src/sys/ps5/README.md) | The PS5 machine (`-DXSPE_MACHINE=ps5`), a stub: its hardware, its system software and how it relates to the PS4's, what is stubbed, the plan |
| [CLAUDE.md](CLAUDE.md), [.claude/](.claude/) | Claude Code: the rules sessions get wrong, the skills (building, testing, ctil, ISAs, the Sail, isel pairs, HLE, the PS3's LV2, PPU and RSX, ...), the experts and reviewers, and the hooks (the command guard, the ASD-STE100 checker) |

Licence: GPL-3.0-or-later ([COPYING](COPYING)).
