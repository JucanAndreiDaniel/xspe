---
name: xspe-build
description: "Configure and build xspe: the machines, the build switches and modes, the Vulkan limits and the cost models. It also covers the Switch build and the traps of a build that belongs to its machine. Use it when you configure, build or change a CMake file or a machine.cmake. Use it also when a build result looks wrong."
---

# Build xspe

A build has two steps. ctil (`tools/ctil/`, C99) lowers the Lisp description to C at build time. The C compiler
then compiles that C with the resolutes into the binary `build/kit`. The binary has the name of the C prefix
(`XSPE_PREFIX`, default `kit`).

## Commands

```sh
cmake -S . -B build -G Ninja                    # configure: the PS3, x86-64 host, Vulkan GPU host
cmake --build build                             # ctil, the tools, kit, and what the tests need
cmake --build build --target kit                # only the binary
cmake -S . -B build-ps1 -G Ninja -DXSPE_MACHINE=ps1
cmake -S . -B build-nx -G Ninja -DXSPE_MACHINE=nx -DXSPE_SCARLETNX_DIR=<a ScarletNX checkout>
```

- Do one build at a time on a machine. A build loads all the cores, and the time tests become noise.
- The lower of the binary takes about 40 s, and the C compile about 20 s (`docs/run.md`). A change to any Lisp
  file of the build lowers the whole binary again.
- Keep one build folder for each machine (`build`, `build-ps1`, `build-ps2`, `build-nx`). `.gitignore` knows these
  names. A second machine in the same folder replaces the cache values of the first.
- Without Vulkan headers and a Vulkan loader, CMake does not make the binary. Configure says it only in one status
  line: `no Vulkan headers or loader: the emulator binary is not built`.
- Without SDL 3, the binary has no window, no pad and no audio. `-DXSPE_WITH_SDL3=OFF` makes that choice on purpose.

## What a build selects

| Variable | Default | What |
| --- | --- | --- |
| `XSPE_MACHINE` | `ps3` | `src/sys/<machine>/machine.cmake`: `ps1`, `ps2`, `ps3`, `ps4`, `ps5`, `nx` |
| `XSPE_HOST` | `x86` | the CPU host ISA, `src/isa/<host>` |
| `XSPE_GPU` | `vk` | the GPU host. Only `vk` has a description |
| `XSPE_MODE` | the first of `XSPE_MACHINE_MODES` | `hle` or `lle`. The PS1, PS2 and PS3 have only `hle` |
| `XSPE_PPC_MODEL` | `cell` | the PowerPC model, `src/isa/ppc/model/<model>.lisp` |
| `XSPE_COST_CPU`, `XSPE_COST_GPU` | `auto` | the cost models (`docs/cost.md`, `cmake/costauto.cmake`) |
| `XSPE_VK_LIMITS` | `device` when `vulkaninfo` works, else `spec` | where the Vulkan limits come from (`cmake/vklimits.cmake`) |
| `XSPE_VK_GPU` | `0` | the GPU (index of `vulkaninfo`) of a `device` build |
| `XSPE_NATIVE_CFLAGS` | `-march=native -mtune=native` | the C flags of each C target |
| `XSPE_PREFIX` | `kit` | the C prefix and the prefix of the settings (`KIT_*`) |
| `XSPE_SCARLETNX_DIR` | empty | a ScarletNX checkout. `nx` needs it, and the Sail targets need it |
| `XSPE_REGEN` | `OFF` | fetch the inputs of the generators, and add the `_regen` tests and the regen targets |

Configure prints the result: `-- Build switches: machine ps1, mode hle, on: :hle :interp :mips-bus`. Read this
line after each configure. It tells you which switches the build really has.

## The build belongs to its machine

The Vulkan limits, the CPU flags and the cost models are constants of the generated code (`docs/design.md`,
"Build-specific"). Thus:

- Do not copy a binary to a machine with another CPU or GPU.
- A golden test does not use these values. The tests pin the limits to `spec` (`xspe_vk_test_limits` in
  `tests/CMakeLists.txt`). If a golden output changes with the GPU, the test reads the wrong limits. Fix the test.
- `-DXSPE_VK_LIMITS=spec` gives a build that each GPU that conforms to the specification can run. Use it to reproduce a report from another
  GPU.

## Switches and machines

A switch is one `xspe_switch(...)` line in `cmake/switch.cmake` and one row in `docs/design.md`, "Build switches".
The value comes from the first of these that gives one:

1. The `-D<variable>=ON|OFF` of the user.
2. The `set(<variable> ON|OFF)` of the machine in its `machine.cmake`.
3. The preset of the mode.
4. The default, which is off.

The Lisp reads the switches at transpile time with `build-case`, `build-has` and `build-value`
(`src/core/model.lisp`, from `<build>/gen/build.lisp`). Never read a switch at run time.

A new machine needs `src/sys/<machine>/machine.cmake` with `XSPE_GUESTS`, `XSPE_MACHINE_AREAS`,
`XSPE_MACHINE_HLE_AREAS`, `XSPE_MACHINE_MODES` and `XSPE_MACHINE_MAIN`. A machine that shares an OS area sets
`XSPE_MACHINE_BASE` (`sys/orbis`, `sys/horizon`). Its loader, CPU, memory map and GPU must not depend on its HLE
areas.

## Dependencies

- `cpmfile.json` pins each input with its version and hash. `cmake/cpmutil` fetches it only with `-DXSPE_REGEN=ON`.
- `CPM_SOURCE_CACHE` can point at a cache that you already have.
- The Switch tables come from `XSPE_SCARLETNX_DIR` at build time (`cmake/horizon.cmake`). Nothing pins that
  checkout, and the output stays in `<build>/gen/`. Do not commit it.
- Do not add a dependency for a small decoder. Write it in Lisp. Put a large library behind a `defhost`, and record
  the decision in `docs/design.md`.

## Checks after a build

- `cmake --build build 2>&1 | grep -i -E 'warning|error' | head`. The C of a test compiles with
  `-Wall -Wextra -Werror`, so a warning in generated C fails a test.
- Look for the configure line `XSPE_HOST=... is incomplete: the emulator binary is not built`. Then the host lacks
  a cost model, an isel pair or a recompiler for a guest of the build (`XSPE_HOST_MISSING` in `src/files.cmake`).
- Run the tests of the area (`xspe-test`). A build is not a test.
