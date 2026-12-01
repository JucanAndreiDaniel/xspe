# xspe
<p align="center">
  <img src="./dist/mascot.svg" alt="The xspe mascot" width="200"><br>
  <b>The xspe mascot</b>
</p>

A kit for emulators whose whole machine is written down as one large
behaviour description in Common Lisp (`src/`), and lowered to C99 at build
time by **ctil**, the Clisp TranspILer (`tools/ctil/`). Its first machine is
the PlayStation 3 (hence the name); every ISA is described once, from its
specification, and plays guest or host as a build chooses.

```sh
cmake -S . -B build -G Ninja && cmake --build build && ctest --test-dir build
build/kit game.iso            # docs/run.md
```

The tests compare what ctil prints, and what the C it emits prints, with
golden files in `tests/`; `-DXSPE_ACCEPT=ON` rewrites them. ECL, the
reference Common Lisp, is an optional oracle (`-DXSPE_ECL_ORACLE=ON`)
([docs/tests.md](docs/tests.md)).

A build picks a machine (`ps3`, or `ps1`: [src/sys/ps1/README.md](src/sys/ps1/README.md)),
a CPU host and a GPU host, and the CPU models:
`-DXSPE_MACHINE=ps3 -DXSPE_HOST=x86 -DXSPE_GPU=vk -DXSPE_PPC_MODEL=cell
-DXSPE_COST_CPU=znver4` are the defaults ([docs/design.md](docs/design.md)).

### Builds are specific to the building system

A build is made for the machine that builds it, and is of little use
elsewhere (CI builds included):

* **Vulkan limits** are resolved at configure time: by default from
  `vulkaninfo --json` of GPU `XSPE_VK_GPU` (0), checked against the spec;
  `-DXSPE_VK_LIMITS=spec` builds for the spec's minimums instead
  ([src/isa/vk/README.md](src/isa/vk/README.md#limits-limitslisp-genlimitslisp)).
* **Every C target** is compiled with `-march=native -mtune=native`
  (`XSPE_NATIVE_CFLAGS`).
* **The building CPU's x86-64 features** are read at configure time with
  CPUID (`cmake/hostcpu.cmake`, `XSPE_X86_FEATURES=native`): the recompiler
  uses only instruction forms whose CPUID features the CPU has, so it never
  emits an instruction the CPU lacks ([docs/cost.md](docs/cost.md#the-build-cpu)).
* **Cost models** are chosen at build time: `XSPE_COST_CPU` (default `auto`:
  the model of the building CPU's core, from the core the compiler resolves
  `-march=native` to, `skl` for a Skylake to Comet Lake, `znver2` for a Zen 2
  ...; `znver4` when none matches) and `XSPE_COST_GPU` (default `gt1030`).
  The choice is printed at configure time; generic models come later
  ([docs/cost.md](docs/cost.md)).

### Sources are cited

Every fact, algorithm or table taken from elsewhere (a specification, a
paper, another project read for facts, a measurement) is listed in
[docs/refs.md](docs/refs.md) with an exact version, and cited by its key
where it is used. Anything known only from memory is marked
*(unverified)* until a source is found.

## Contents

| Document | What it covers |
|---|---|
| [docs/run.md](docs/run.md) | The emulator binary: building, options, settings (`KIT_*`), keys, time, the pad, dumps, profiling |
| [docs/design.md](docs/design.md) | Goals, decisions, guests, hosts and machines, repository layout |
| [docs/isa.md](docs/isa.md) | Adding an ISA, as a guest or a host: layout, encodings, semantics, generating from a spec, isel tiles, cost models, the recompiler's interface, tests, a checklist (`src/isa/rv64` is the example) |
| [docs/lisp.md](docs/lisp.md) | Writing the description: the static subset, the core vocabulary, ISAs |
| [docs/ctil.md](docs/ctil.md) | The transpiler: reader, evaluator, lowering, resolutes |
| [docs/isel.md](docs/isel.md) | Guest to host translation: the generic matcher, the pairs PowerPC to x86-64 and SPU to SPIR-V |
| [docs/meta.md](docs/meta.md) | The meta-recompiler: how ctil generates a recompiler from the descriptions; rules synthesised and proved (SAT) at build time, an RVSDG per region at run time, the plan |
| [docs/rec.md](docs/rec.md) | The recompiler: x86-64 code from the isel plans, register map, trampolines, code cache |
| [docs/cost.md](docs/cost.md) | Cost models of the host ISAs (from ucas), chosen at build time |
| [docs/gfx.md](docs/gfx.md) | The abstract graphics state: one model of rasterization the RSX, the PS1 GPU, the GS and Vulkan write; combining, texels, formats and layouts, rasterization rules, exactness |
| [docs/shade.md](docs/shade.md) | Shader programs: the abstract programmable pipeline, the RSX's vertex and fragment programs, their translation to SPIR-V |
| [docs/texfmt.md](docs/texfmt.md) | Texture, vertex and surface formats: one vocabulary, derived host formats and conversions, layouts, the texture cache |
| [docs/tests.md](docs/tests.md) | Tests: golden files, accepting output, the ECL oracle, generated files |
| [docs/refs.md](docs/refs.md) | References: specifications, papers and projects the description relies on |
| `src/isa/*/README.md`, `src/sys/ps3/*/README.md`, `src/present/README.md` | Each ISA, the PS3's firmware and loader, the presenter |
| [src/sys/ps1/README.md](src/sys/ps1/README.md) | The PS1 machine (`-DXSPE_MACHINE=ps1`): its hardware, its HLE BIOS, its state |
| [.claude/skills/](.claude/skills/) | Claude Code skills for the RSX (`ps3-rsx`), the PPU (`ps3-ppc`) and LV2/HLE (`ps3-kernel`) |

Licence: GPL-3.0-or-later ([COPYING](COPYING)).
