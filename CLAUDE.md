# xspe

xspe is a meta-recompiler. Each ISA and each machine has one description in Common Lisp (`src/`), from its
specification. At build time, ctil (`tools/ctil/`, C99) lowers the description to C99. From the guest and host
descriptions, ctil and `src/isel` also make a recompiler for each guest and host pair. The binary (`build/kit`)
holds no Lisp runtime.

The default machine is the PS3. The other machines are the PS1, PS2, PS4, PS5 (a stub), N64 and Vita. The Switch
(`nx`) and the Switch 2 (`ounce`) are on Horizon (`src/sys/horizon`).

Read `README.md` for the list of documents. `docs/design.md` gives the decisions and the layout. This file holds the
rules that sessions get wrong, and it points to the skills that hold the procedures.

## Rules

- **Describe the machine, and do not hack it: this is the basis of xspe.** Describe each machine, ISA and API in
  Common Lisp, from its specification. Describe what it does, not how to make it fast. The transpiler (ctil)
  lowers the description, and the matcher finds the host code. When the host does not have an operation, the
  matcher finds an equivalent sequence. Example: a device without push descriptors gets descriptor sets, because
  the planner chooses between both vk commands.
- **A peephole is a mistake in theory: use it only as the last resort.** Do not write a hack, an optimisation, a
  fallback path or a special case. First, fix the description, the cover or a declared rewrite. Write a peephole
  only when no other method gets the result: it is then a joint where the matcher fails. Give it a name and a
  reason, and record the gap.
- **Refuse a thing that you cannot describe yet.** Give the reason a name.
- **Claude files and agent messages use ASD-STE100.** CLAUDE.md, the Markdown files in `.claude/` and the agent
  prompts and reports use Simplified Technical English. The `ste100` skill gives the rules. Its checker runs in
  hooks on each edit, prompt and report, and in the ctest `claude_ste100`.
- **Nothing of a game or of a firmware goes into git or to a place outside this machine.** Disc images, executables,
  keys, shader or microcode programs, textures, frames, and listings or dumps of them stay local
  (`docs/tests.md`, "Game content"). No test needs a game: a game's run is a build target
  `gamerun_<name>` that reads it from a cache variable (`XSPE_TEST_DISC`, `XSPE_TEST_PS1_CUE`). A golden file holds only what the kit
  computed: hashes, counts, the names of HLE functions. A test program is ours, assembled from the description.
  `.claude/hooks/guard.py` blocks the obvious ways.
- **Declare the meaning. Do not write a translation by hand.** A special case for one pair or one game, or a
  hand-written selector is wrong (PRs #44, #46, #54). Write the semantics in the core vocabulary, and let the
  matcher find the host code. A case that the cover misses is a gap in the cover or in a declared rewrite.
  Make tiles from the host's own semantics.
- **One mechanism, not one copy for each pair.** A pair or a host declares only what is its own (PRs #10 to #21).
  An identity that is true on all hosts goes in `src/core` or in the generic matcher.
- **Write each ISA in the normalized vocabulary** (`docs/norm.md`). Use the forms of core: `defregs`, `reg`,
  `set-reg`, `branch-to`, `raise`, `defmodel`, `defmem`, the IEEE primitives of `float.lisp`. Do not shadow a symbol
  of core in an ISA package. Bit numbers in core are LSB-0. An MSB-0 ISA converts in its own helpers.
- **The static subset at run time** (`docs/lisp.md`). Run-time bodies have fixed-width integers, floats, structs and
  typed arrays. They have no conses, no strings (except arguments of a host function), no closures and no `flet`.
  Wrap a register result with `wrap`. Every file must also load in ECL. Use `#+ctil` and `#-ctil` only in
  `src/core`.
- **When ctil fails on correct Lisp, fix ctil.** Do not flatten, inline by hand or remove a macro to get past a ctil
  limit. Make a minimal case, fix ctil, and add the case to `tests/eval/`, `tests/reader/` or `tests/reject/`
  (the `xspe-ctil` skill).
- **Know what each mode is for** (`XSPE_MODE`, `docs/design.md`, "HLE, MLE and LLE"):
  - `lle` is full system emulation. xspe models the hardware. The hardware runs the system's own firmware and boot
    chain (on the Switch: Hekate, Atmosphère, Horizon's kernel). Where the system needs it, the emulation is cycle
    accurate.
  - `mle` is a traditional emulator. The CPU runs the program, and xspe answers the system's kernel and services (on
    the Switch: the SwIPC services). xspe models no hardware. It must run homebrew.
  - `hle` uses hooks, as UltraHLE did. xspe replaces known functions of a game (its SDK's) and keeps the services of
    `mle`. It is only for commercial games. Do not add a part to `hle` only for homebrew.
  - Only the Switch has this split now. On the other machines, the areas in `XSPE_MACHINE_HLE_AREAS` are still the
    system's services. They move to `XSPE_MACHINE_SERVICE_AREAS` later.
- **Zero cost.** A choice between builds is a constant of the generated code (`cmake/switch.cmake`, `defmodel`,
  `model-case`, `build-case`). Do not test the machine, the guest, the CPU model or a switch at run time.
- **A golden file is not a proof.** It records what ctil printed when someone accepted it. Before you accept new
  output, check the values against the manual, an independent assembler (`llvm-mc`), `qemu-aarch64` or real
  hardware. Review each line of `git diff tests/`.
- **A fix comes with a test that fails without the fix.** Give the test its own program, not a program of a game.
- **Refuse, count or name what the kit cannot do. Say it one time.** A silent wrong result is a bug (PRs #25, #30,
  #48, #53). Example: "a render target of format 0 is refused, with a message".
- **Golden tests use the limits of the Vulkan specification**, not the limits of one GPU (`xspe_vk_test_limits` is
  `spec`). A feature that the specification does not require gets its own test, with the support forced on (PRs
  #24, #25).
- **Keep the dependencies small.** Put a large external library behind a `defhost` interface. Keep a small exact
  decoder in Lisp (PNG stays in `src/lib`, PR #52). Pin each dependency in `cpmfile.json`, and update
  `docs/design.md` when a dependency changes.
- **Cite each fact** (`docs/refs.md`). Each fact, table or algorithm from another source has an entry with an exact
  version: an edition, a tag or a commit. The code that uses it gives the key, for example `[RPCS3]`. Mark a fact
  from memory *(unverified)*. Never renumber or use a key again.
- **Ask about design, do not decide it alone.** Give the maintainer lettered options in the PR body ("For the
  maintainer: (a) ... (b) ..."). Record the answer in the PR body and in the commit ("the maintainer chose (a)").
- **Settings are environment variables of the platform** (`KIT_*`, `docs/run.md`), which `define-options` declares
  with an option. Read them only in a resolute (`CTIL_ENV`), never in the description.
- File names have 8 characters at most where possible. Each Lisp file starts with `;;;; name.lisp - one line` and
  the SPDX line. Each area has one package (`ISA.PPC`, `SYS.PS3.LV2`), named for what it is.

## Environment

- The Bash tool runs zsh. The scripts in the repo are sh or bash.
- Put temporary files in the session scratchpad, not in the repo. Use `run_in_background` for a long build or test.
- Do one build at a time on a machine. A full ctest takes about 10 minutes with `-j3`. On a shared machine, run
  only the tests that the change touches, and name them in the PR. Compare each failure with main on the same
  machine before you call it new.
- Never use `pkill` or `killall`. List the processes with `pgrep -a NAME`, then `kill PID`.
- Do not use `sudo`, and do not install system packages. Tell the user what you need.
- Never print a whole golden file, a whole log or a whole generated file. Use `grep -n`, `tail` or `diff -u`.
- Change a source file with the `edit` tool, not with a script that finds text by index. A script took a whole section out of
  `src/sys/a2600/tia.lisp`, because its index ran past the form that it meant to change. Count the top-level forms of a
  large file after such an edit. The worktree's last state is in a `t3 checkpoint` commit: `git log --all -- <file>` finds it.

## Build and test

| Task | Command |
| --- | --- |
| Configure and build (ctil, the tools, the binary `build/kit`) | `cmake -S . -B build -G Ninja && cmake --build build` |
| Another machine, in its own build folder | `cmake -S . -B build-ps1 -G Ninja -DXSPE_MACHINE=ps1` |
| The Switch | `cmake -S . -B build-nx -G Ninja -DXSPE_MACHINE=nx` |
| All tests | `ctest --test-dir build -j3` |
| Some tests | `ctest --test-dir build -R 'ppu_\|isel_ppu' --output-on-failure` |
| Accept new golden output | `cmake -B build -DXSPE_ACCEPT=ON && ctest --test-dir build -L golden -R NAME`, then `cmake -B build -DXSPE_ACCEPT=OFF` |
| The ECL oracle | `cmake -B build -DXSPE_ECL_ORACLE=ON && ctest --test-dir build -L oracle -j3` |
| Check the generated Lisp against its generator | `cmake -B build -DXSPE_REGEN=ON && ctest --test-dir build -R _regen` |
| Run a game | `build/kit --headless --deterministic --frames 300 IMAGE` (`docs/run.md`) |

The `xspe-build` and `xspe-test` skills give the details: the switches, the labels, what each slow test checks, and
the tests that skip with no message.

## Where things are

| Area | Files |
| --- | --- |
| The core vocabulary | `src/core/`: `types`, `bits`, `float`, `vec`, `mem`, `regs`, `exc`, `flow`, `model`, `isa`, `host`, `native`, `gfx`, `texfmt`, `shade`, `cost` (`docs/lisp.md`, `docs/norm.md`) |
| ISAs | `src/isa/<isa>/`, one package each, a `README.md` each. Guests and hosts are roles of a build. Generated encodings are in `gen/`, with their generator in `tools/<x>gen/` or `tools/sailscaf/` (`docs/isa.md`) |
| Instruction selection | `src/isel/`: `symexec`, `tile`, `match`, `search`, `egraph`, `synth` (CEGIS), `prove` (SAT), `verify`, and one front end for each pair (`ppcx86*.lisp`, `spuspv*.lisp`, `rsxspv*.lisp`, `rv64rv64*.lisp`, `m65m65.lisp`) (`docs/isel.md`, `docs/meta.md`) |
| The recompiler | `src/rec/`: `block`, `emit`, `gen`, `regmap`, and the pair glue `ppcx86*.lisp` (`docs/rec.md`) |
| Cost models | `src/isa/x86/cost/`, `src/isa/spirv/cost/`, `src/core/cost/` from ucas through `tools/costgen` (`docs/cost.md`) |
| Machines | `src/sys/<machine>/`: `machine.cmake`, `main.lisp`, the HLE areas. `ps3/lv2` and `ps3/loader`, `ps1/bios`, `ps2`, `n64`, `orbis` (shared by `ps4` and `ps5`), `horizon` (shared by `nx` and `ounce`) |
| The presenter | `src/present/`: the abstract graphics state as Vulkan commands, in a window (SDL 3) or headless (`docs/gfx.md`, `docs/shade.md`, `docs/texfmt.md`) |
| Around a machine | `src/run/`: the command line (`define-options`), the pace to real time, the machine interface. `src/lib/`: ELF, ISO 9660, AES, inflate, PNG, SHA-1, guest structs |
| ctil | `tools/ctil/src/` (`reader.c`, `eval.c`, `builtin.c`, `lower.c`, `sat.c`), `tools/ctil/lisp/prelude.lisp`, the resolutes `tools/ctil/resolute/{common,unix,vulkan,sdl3}` (`docs/ctil.md`) |
| Build | `CMakeLists.txt`, `src/files.cmake` (the areas of a build), `cmake/switch.cmake` (the switches), `cmake/kit.cmake` (the binary), `cmake/vklimits.cmake`, `cmake/horizon.cmake`, `cpmfile.json` |
| Tests | `tests/` mirrors `src/`. Each area has a `tests.cmake`. The golden files are in `tests/golden/` (`docs/tests.md`) |
| References | `docs/refs.md`: the specifications, papers, projects and measurements, each with a key |

## Skills and agents

The skills in `.claude/skills/`:

- `xspe-build`: configure and build, the machines, the switches and modes, the Vulkan limits, and the traps of a
  build that is specific to its machine.
- `xspe-test`: choose and run tests, accept golden output, the ECL oracle, the regen tests, and the tests that
  need a game, a GPU or `qemu-aarch64`.
- `xspe-ctil`: from a ctil failure to a minimal case, a fix in ctil and a test of ctil.
- `xspe-isa`: add an ISA or an instruction, as a guest or a host, in the normalized vocabulary.
- `xspe-sail`: get an ISA from the Sail with `tools/sailscaf`, and write the stubs as semantics.
- `xspe-isel`: add or extend a pair: tiles, the cover, the e-graph, CEGIS, the proofs and the recompiler.
- `xspe-hle`: add or fix an HLE function of a system (LV2, Orbis, Horizon, the PS1 and PS2 BIOS).
- `xspe-port-scarletnx`: port the HLE of the Switch from ScarletNX, with its tables and its licenses.
- `xspe-profile`: measure the binary, ctil and the recompiler before and after a change for speed.
- `xspe-pr`: the commit and the pull request as the maintainers want them.
- `ps3-kernel`, `ps3-ppc`, `ps3-rsx`: the facts of LV2, the Cell PPU and the RSX, and how xspe models them.
- `record-lesson`: where a lesson goes, so that the next session finds it.
- `ste100`: the ASD-STE100 rules and the checker.

The agents in `.claude/agents/`:

- `facts-scout` (read-only) finds a fact in a reference project: a layout, an error code or an encoding. It gives
  the file, the commit and the license, and never code.
- The experts in `experts/` give advice, a design or an implementation:
  - `xspe-lisp-expert`: Common Lisp, ctil and the static subset.
  - `xspe-isa-expert`: ISA semantics, the manuals and the Sail.
  - `xspe-isel-expert`: the matcher, the proofs, the costs and the recompiler.
  - `xspe-gpu-expert`: the graphics state, the GPU ISAs, SPIR-V and Vulkan.
- The reviewers in `review/` read a change and report findings. They do not edit.
  - `xspe-ctil-reviewer`, `xspe-isa-reviewer`, `xspe-isel-reviewer` and `xspe-gpu-reviewer`.
  - `xspe-ps3-reviewer`, `xspe-psx-reviewer` (the PS1 and the PS2), `xspe-orbis-reviewer` (the PS4 and the PS5)
    and `xspe-horizon-reviewer` (the Switch).

Only one agent at a time can build and run tests.

## Git and pull requests

- `origin` is `github.com/scarletnx/xspe`. Never push to `main`. Push a branch and open a pull request. The
  maintainer merges each pull request by rebase.
- Never force-push a pushed branch. Fix it with a new commit.
- Do not merge `main` into a branch. A merge commit stops the rebase (PR #1). Rebase on `main` before you push for
  the first time.
- A stacked pull request must reach `main`. When its base merges, change its base to `main` (PR #9).
- The subject is `area: phrase`. The phrase tells the state after the change, not a command:
  `lv2: a path's "." and ".." resolved, as LV2 does`. Two areas join with a comma. Use the British forms of words
  (colour, licence), as the docs do.
- The body wraps at 72 columns. It tells the problem, the mechanism, the change, and the tests that ran, with
  numbers. The `xspe-pr` skill gives the PR body.
- Stage files by name. Run `git diff --cached --stat` before each commit.

## License

xspe is GPL-3.0-or-later (`COPYING`). Each new file starts with the line `SPDX-License-Identifier:
GPL-3.0-or-later`.

- You can port code under GPL-3.0, GPL-2.0-or-later (Eden and the yuzu family), LGPL, MIT, BSD, ISC, zlib or
  Apache 2.0. Keep its copyright lines, and name where it came from. ScarletNX is GPL-3.0-or-later.
- You cannot port GPL-2.0-only code. RPCS3, AnyPS5 and Atmosphère are GPL-2.0-only. Read them for facts only: a
  layout, a number, an error code, a behavior. Then write the behavior in our own Lisp. Never translate their code,
  also not in a skill or a commit message.
- shadPS4 is GPL-2.0-or-later, but xspe uses it as a facts reference only, as `docs/refs.md` says.
- Cite each source in `docs/refs.md`, with its license.
