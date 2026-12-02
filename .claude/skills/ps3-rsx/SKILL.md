---
name: ps3-rsx
description: Facts about the PS3 RSX GPU (an NV47, the "Curie" design) for the xspe emulator. It covers the FIFO, the method headers and the NV4097, NV406E and NV0039 methods. It also covers surfaces, formats, swizzle, tiles, zcull, textures and the remap word. Other topics are vertex attributes, the microcode of vertex and fragment programs, semaphores, labels, reports, flips and display buffers. It also tells about the IO map of cellGcm and the PUT, GET and REF registers. It tells how xspe matches RSX methods with Vulkan (src/isa/rsx, src/isa/vk, src/core/gfx.lisp) and translates RSX programs to SPIR-V. Use it when a task touches RSX or GCM behaviour, a defmethod-rsx form or the abstract graphics state. Use it also for the rsx_fifo and rsx_plan tests or the Vulkan presenter of xspe. Use it for a graphics bug in a PS3 game. Examples are a black screen, draws that do not show, wrong colours, and a hang on a label or a flip. Use it also when the user names only a method, a cellGcm function or a texture format.
---

# PS3 RSX for xspe

This skill is for the RSX side of **xspe**, a PS3 emulator. A Common Lisp description of behaviour (`src/`) gives
the whole machine, and `ctil` (`tools/ctil/`) lowers it to C99 at build time. This skill gives the facts of the RSX,
and how the project writes them. The RSX, SPIR-V and Vulkan are ISAs, as the CPUs are. `docs/isa.md` ("GPU hosts")
tells how to add a different GPU host, for example Metal or a host like D3D12.

## Ground rules

These rules apply to the whole project. Do not change them.

* **RPCS3 is a reference for facts only**, because RPCS3 is GPL-2.0-only and xspe is GPL-3.0-or-later. Read a
  checkout of RPCS3 to learn what the hardware does. Examples are the bit layout of a register and a quirk that a
  game needs. Then write the behaviour yourself in the Lisp words of the project.
* Do not translate the code of RPCS3 or copy its lines with new words. Do not paste its code into xspe, a skill or
  a commit message. When a fact comes from RPCS3, cite it, for example "per RPCS3's gcm_enums.h".
* **The Lisp stays easy to read.** Keep the macros (`defmethod-rsx`, `defrsx-derive`, `define-rsx-enum` and the
  others). If ctil fails on a form, make a minimal repro and fix ctil. Do not flatten the description or put its
  code inline by hand to get past a limit of ctil.
* **Tests check ctil, not ECL.** The tests compare the output of ctil with the golden files (`tests/golden/`).
  After an intended change, configure with `-DXSPE_ACCEPT=ON`, run `ctest -L golden`, and examine the diff. To
  compare the CL semantics with ECL, configure with `-DXSPE_ECL_ORACLE=ON` and run `ctest -L oracle`.
* **Cite sources.** Each fact, table or algorithm from a different source gets an entry in `docs/refs.md`. The entry
  gives the exact version (edition, order number, tag or commit). Cite the fact by its key where you use it. Mark a
  fact from memory *(unverified)* until a source confirms it.
* **CMake and ctest.** Keep file names to 8 characters where possible (`docs/design.md`). Each area has one CL
  package: the RSX is `ISA.RSX`, Vulkan is `ISA.VK`, and the core words are `CORE`.
* The firmware is all HLE (no PUP). The cellGcmSys library is Lisp in `src/sys/ps3/lv2/gcmsys.lisp`.

## The RSX in one page

* **The chip.** The RSX ("Reality Synthesizer") is an NVIDIA part of the G70/G71 class (class family NV40, chip ID
  NV47). It has a 500 MHz core and 256 MiB of GDDR3 local memory. The vertex and fragment stages are separate
  programmable units, with no unified shaders: 8 vertex pipes and 24 fragment pipes. Blend, depth and stencil,
  alpha test, fog, two-sided colour and user clip planes are fixed-function units.
* **Address spaces.** The RSX names memory by an offset in a location.
  * **local** (`CELL_GCM_LOCATION_LOCAL` = 0, DMA object `0xFEED0000`) is video memory. The PPU sees it at EA
    `0xC0000000` (the `localAddress` of the game). `localSize` is usually `0x0F900000` (249 MiB), and the system
    keeps the remainder.
  * **main** (`CELL_GCM_LOCATION_MAIN` = 1, DMA object `0xFEED0001`) is main memory through the **IO map**.
    `cellGcmInit(cmdSize, ioSize, ioAddress)` maps `ioSize` bytes (a multiple of 1 MiB) at `ioAddress` (aligned to
    1 MiB) to IO offset 0. `cellGcmMapMainMemory` and `cellGcmMapEaIoAddress` add more, in pages of 1 MiB.
    `cellGcmAddressToOffset` and `cellGcmIoOffsetToAddress` convert addresses with an offset table. The game can
    also read that table.
* **The command buffer (FIFO).** The PPU writes commands into IO memory and moves **PUT** forward. The RSX follows
  with **GET**. The two are in the `CellGcmControl` block that `cellGcmGetControlRegister()` returns: `put` at +0,
  `get` at +4 and `ref` at +8. The command writers of libgcm are inline in the game code (`libgcm_cmd` is a static
  library). Thus the HLE does not see most commands, and the FIFO is the only true record.
* **Headers.** A header is one 32-bit word, and its arguments come after it.

  | Pattern | Meaning |
  |---|---|
  | bits 31..29 = `000`, `count` in 28..18, `method` in 15..2 | write `count` arguments to `method`, `method+4` and the next addresses (increment) |
  | bit 30 set (`0x40000000`) | no increment: each argument goes to the same method (FIFO uploads, draw ranges) |
  | `(cmd & 0xE0000003) == 0x20000000` | old jump: GET = `cmd & 0x1FFFFFFC` |
  | low bits `01` | new jump: GET = `cmd & 0xFFFFFFFC` |
  | low bits `10` | call (one level of return address only) |
  | `0x00020000` | return |
  | count = 0 | no operation (libgcm pads with zero words) |

  The method field is a byte address in a method space of 64 KiB. Its top three bits are the **subchannel**. The
  libgcm library binds one class to each subchannel, so the address alone names the method:

  * NV4097 (3D) at `0x0000`
  * NV0039 (memory to memory) at `0x2000`
  * NV3062 (2D surfaces) at `0x6000`
  * NV309E (swizzled surface) at `0x8000`
  * NV308A (image from the CPU) at `0xA000`
  * NV3089 (scaled image) at `0xC000`
  * the channel methods (NV406E) at `0x0000..0x00FF`.

  A jump to itself is the idle loop of libgcm at the end of the buffer.
* **Synchronization.** `NV406E_SET_REFERENCE` writes REF when all the commands before it are complete
  (`cellGcmSetReferenceCommand`, `cellGcmFinish`). Labels are 16-byte slots in a label area
  (`cellGcmGetLabelAddress(i)`). Games use the indices 64..255, and the system uses the lower indices.
  `NV406E_SEMAPHORE_ACQUIRE` stops the FIFO until the word is equal to the value.
* `NV406E_SEMAPHORE_RELEASE` writes the value. `NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE` writes after all rendering, **with bytes 0 and 2
  swapped**. `NV4097_TEXTURE_READ_SEMAPHORE_RELEASE` writes after the texture fetches.
* **Reports.** `NV4097_GET_REPORT` writes 16-byte records (a u64 timestamp, a u32 value and a u32 zero). They give
  occlusion counts and zcull statistics.
* **Display.** There are up to 8 display buffers in local memory (`cellGcmSetDisplayBuffer(id, offset, pitch, w,
  h)`). `cellGcmSetFlip` and `cellGcmSetFlipCommand` put a flip into the FIFO. The flip status is 1 after
  `cellGcmResetFlipStatus` (the flip waits), and 0 after the flip. Flip and vblank handlers are guest callbacks, and
  the HLE must call them for the game.

The references give the details. Read only what the task needs:

| Reference | Read it when |
|---|---|
| [references/methods.md](references/methods.md) | you need the address of a method, its argument layout or its state group |
| [references/formats.md](references/formats.md) | the task is about surfaces, depth formats, texture formats, the remap word, swizzle, tiles, zcull or vertex attribute types |
| [references/programs.md](references/programs.md) | the task is about vertex or fragment microcode, uploads, constants, shader control or the translation to SPIR-V |
| [references/memsync.md](references/memsync.md) | the task is about the IO map, labels, reports, flips, vblank, the cellGcm context and its callback, game patterns or known problems |

## How xspe models the RSX

The project translates the RSX as it translates the CPUs: as a **match problem** (`docs/isel.md`). Each method is
an effect on the **abstract graphics state** (`src/core/gfx.lisp`). The Vulkan commands in `src/isa/vk` have their
descriptions on the same state. Thus ctil can find the cheapest Vulkan commands with the same effect. The project
does not emulate Vulkan. The description of Vulkan is there for the matcher and the emitter.

| Where | What |
|---|---|
| `src/isa/rsx/README.md` | The write-up of the area. Read it first. |
| `src/isa/rsx/defrsx.lisp` | `defmethod-rsx`, `defmethods-rsx`, `define-rsx-registers`, `defrsx-derive`, `mreg`, the method table, `define-rsx-enum` with `rsx->gfx`, and `rsx-host-fields` |
| `src/isa/rsx/format.lisp` | The texture, vertex array and surface formats of the RSX as core texel formats (`deftexfmt`, `docs/texfmt.md`) |
| `src/isa/rsx/state.lisp` | `(make-rsx)`: 16384 method registers, `gfx`, the memory windows (`io-base`, `local-base` = `0xC0000000`, `control`, `label-base`) and the IO map. It also holds the FIFO status and the draw that the RSX collects. It holds the transform program (544 × 4 words), the constants (468 × 4 words) and the display buffers. Its functions include `rsx-address`, `rsx-io` and `rsx-event`. |
| `src/isa/rsx/fifo.lisp` | `rsx-command`, `rsx-run` (the statuses `+rsx-idle+ +rsx-spin+ +rsx-blocked+ +rsx-limit+ +rsx-error+`), and `rsx-assemble` for command buffers at compile time |
| `src/isa/rsx/nv4097.lisp` | The 3D class: surfaces, viewport and scissor, depth and stencil, alpha, blend, raster, vertex and index arrays, draws, clears, programs and semaphores |
| `src/isa/rsx/texture.lisp` | The 16 fragment and 4 vertex texture units, decoded into the abstract `texture` and `sampler` groups |
| `src/isa/rsx/vp.lisp`, `src/isa/rsx/fp.lisp` | The vertex and fragment programs as ISAs (`RSX-VPV`, `RSX-VPS`, `RSX-FP`). They hold the encodings, the decoders, the semantics on the machine of `src/core/shade.lisp` and the interpreters. |
| `src/isa/rsx/nv406e.lisp` | The channel: reference and semaphores. Also the flip methods of the GCM driver (`GCM_FLIP_COMMAND` `0xFEAC`, `GCM_FLIP_HEAD`, `GCM_DRIVER_QUEUE`) |
| `src/isa/rsx/xfer.lisp` | NV0039, NV3062 and NV309E, NV308A, NV3089 (scaffold) |
| `src/isa/rsx/dispatch.lisp` | `rsx-method`, which the build makes from the table. It stores the register, then it runs the body. |
| `src/core/gfx.lisp` | `defgfxstate`, `defgfxenum`, `gs`, `gfx-code`, `gfx-draw`, `gfx-clear`, `gfx-clear-masked` |
| `src/isa/vk/` | Vulkan as an ISA. `gen/` comes from `vk.xml`. Do not edit it. Configure with `-DXSPE_REGEN=ON` and build `vk_gen` instead. The `defvk` semantics are in `sem.lisp`, the pipelines in `pipe.lisp` and `vk-state-change-plan` in `cost.lisp`. The formats are in `format.lisp`, and the emitter for run time is in `emit.lisp`. Read its README. |
| `src/isa/spirv/` | SPIR-V as an ISA (encodings and semantics), and the module builder for run time |
| `src/isel/rsxspv.lisp` | The pair of the RSX programs and SPIR-V. At build time, the matcher covers each RSX operation with SPIR-V operations and makes emitters from the covers (`define-rsxspv-emitters`). |
| `src/isel/rsxspvt.lisp` | The translator for run time: operands, writeback, control flow and the stage interfaces. It also has the emitters that a person wrote for the operations that no tile covers. |
| `src/isel/rsxspvshape.lisp` | Many fragment program instructions as one expression for the cover (`fp-shape`) |
| `src/isel/rsxvk*.lisp` | The pair of the RSX and Vulkan (package `RSXVK`). Its parts: draws and flips (`rsxvk.lisp`), programs as shader modules (`rsxvkpg.lisp`), the texture cache (`rsxvktx.lisp`), vertex input (`rsxvkvx.lisp`), surfaces and write-back (`rsxvksf.lisp`) |
| `src/sys/ps3/lv2/gcmsys.lisp` | cellGcmSys. It drives the one machine of the HLE, `*gcm-rsx*`. It has the init, the IO map (pages of 1 MiB), labels and reports, display buffers, flips and the flip status. It also has the handlers, tiles, zcull, the callback of the command buffer, `gcm-service`, `gcm-vblank` and `gcm-next-handler`. |
| `src/present/` | `PRESENT`: it draws the abstract graphics state with Vulkan and shows it in an SDL3 window or offscreen (`present-open`, `KIT_PRESENT_DUMP`). The PS3 defines `rsx-event` again in `src/sys/ps3/present.lisp`, so each clear, draw and flip of the RSX goes to the presenter. Read its README. |

### How to write a method

```lisp
(defmethod-rsx NV4097_SET_DEPTH_FUNC #x0A6C (value)
  (setf (gs depth compare) (rsx->gfx compare-op value)))

;; arrayed: (base count stride); the body gets the element index I
(defmethod-rsx NV4097_SET_VERTEX_DATA_ARRAY_OFFSET (#x1680 16 4) (value i) ...)

;; registers with no effect of their own, read later with (mreg NAME [i])
(define-rsx-registers (NV4097_SET_SURFACE_PITCH_Z #x022C))

;; a field made of several registers: one derive helper, called by each method
(defrsx-derive rsx-derive-cull ()
  (setf (gs raster cull-mode)
        (if (= (mreg NV4097_SET_CULL_FACE_ENABLE) 0)
            (gfx-code cull-mode none)
            (rsx->gfx cull-mode (mreg NV4097_SET_CULL_FACE)))))
(defmethods-rsx ((NV4097_SET_CULL_FACE_ENABLE #x183C) (NV4097_SET_CULL_FACE #x1830)) (value)
  (rsx-derive-cull rsx))
```

The parameters of a `defrsx-derive` helper are `((arg type) ...)`, for example `((i u8))`.

The important conventions:

* The name is the GCM name (`NV4097_...`), and its prefix is the class. Addresses are byte addresses. An overlap is
  an error at compile time.
* The RSX stores each write in its register **before** the body runs. A body reads other registers with
  `(mreg NAME [i])`. Put a value that comes from many registers in a `defrsx-derive` helper, so that each abstract
  field has one writer. `rsx-writes` gives the `(group field)` pairs that a method sets, with those of its helpers.
  The matcher needs this.
* Enumerants go through `define-rsx-enum` (the GL-style RSX values for each canonical name) and `rsx->gfx`.
  Formats are core texel formats (`format.lisp`, `deftexfmt`). A host makes its own formats from them
  (`src/isa/vk/format.lisp`, `docs/texfmt.md`). `rsx_plan` prints the Vulkan plan of each format. `rsx_fmtdiff`
  checks each plan against the meaning of the format primitives.
* In the abstract state, guest-memory objects are **addresses** (`attachment address/pitch`, `depth-attachment`,
  `vertex-buffer address`, `index address`). A cache at run time changes them into host objects. `rsx-host-fields`
  tells which host fields a changed address gives.
* Draws: `SET_BEGIN_END(prim)` sets the topology. Each argument of `DRAW_ARRAYS` or `DRAW_INDEX_ARRAY` is a range
  (`first` in bits 0..23, `count - 1` in 24..31). The RSX merges adjacent ranges, and it makes one `gfx-draw` at a
  gap or at `SET_BEGIN_END(0)`. An indexed draw uses `SET_VERTEX_DATA_BASE_INDEX` as the vertex offset.
* Bodies use the static subset (`docs/lisp.md`): fixed-width integers, floats, structs, typed arrays, `wrap` and
  `ldb` for register widths, and no conses at run time.
* Vulkan does not have some RSX concepts: alpha test, quads, polygon, line loop, separate front and back polygon
  modes, and a programmable restart index. Such a concept still gets an abstract field. The plan then sends it to a
  pipeline switch, a shader key, an index rewrite or a fallback. Do not drop the meaning of the RSX to fit Vulkan.

### The Vulkan side

`(vk-state-change-plan fields :dynamic states :pipeline-cached t)` takes the fields that change between draws and
the dynamic states of the bound pipeline. It returns the cheapest commands, or `:switch` or `:create` for a
pipeline. The costs are dynamic 1, bind 2, draw 4, other 4, pipeline 25, pass 60 and create 100000
(`src/isa/vk/cost.lisp`). `*vk-cost-hook*` can change them for a driver.

The build derives the fields of a dynamic state from the `defvk` body of its command, and never from a table that a
person wrote. A `defvk` body tells what a Vulkan command does to `gfx`. Keep it true to the specification, because
the matcher trusts it.

## Work in this area

1. Read `src/isa/rsx/README.md`. For Vulkan work, read `src/isa/vk/README.md` too. For programs, read
   `docs/shade.md`.
2. Find the method in `nv4097.lisp` (search for the GCM name). Check the facts in the references of this skill.
   When necessary, read a checkout of RPCS3 as a source of facts only. Its files `rpcs3/Emu/RSX/gcm_enums.h`,
   `RSXTexture.cpp` and `NV47/HW/*.cpp` are a good start.
3. Write or change the method. Add a step to `tests/isa/rsx/fifo.lisp` or to `tests/isa/rsx/plan.lisp`. A step in
   `fifo.lisp` is a command buffer from `rsx-assemble`, with the state and the events that it checks. A step in
   `plan.lisp` checks Vulkan plans. Put a new file in `src/isa/rsx/files.cmake`, before `dispatch.lisp`.
4. Build and run the tests:

   ```sh
   cmake -S . -B build -G Ninja && cmake --build build
   ctest --test-dir build -R 'rsx_|lower_rsx|isel_rsx|vk_|hle_gcm|lower_gcm|present_' --output-on-failure
   ```

   | Test | What it checks |
   |---|---|
   | `rsx_fifo` | Command buffers through the FIFO, with `ctil --eval` against `tests/golden/` |
   | `rsx_plan` | The method table, the format tables against the Vulkan registry, and the Vulkan plans of each method and each draw |
   | `rsx_plan_forced`, `rsx_fmtdiff` | The plans with BC and D24S8 support forced on, and each format plan against the meaning of the format primitives |
   | `rsx_vp`, `rsx_fp` | The decoders of the vertex and fragment programs, the programs of one game (`tests/isa/rsx/gta.lisp`) and the interpreters |
   | `lower_rsx` | The FIFO and the methods compiled to C, with the output against `tests/golden/lower_rsx.out` |
   | `isel_rsxspv`, `isel_rsxspv_val`, `isel_rsxshape`, `isel_rsxspvlane`, `lower_rsxspv`, `isel_rsxspv_gpu` | The translation of RSX programs to SPIR-V (`tests/isel/tests.cmake`). `isel_rsxspv_val` validates each module with `spirv-val`. `isel_rsxspv_gpu` needs a Vulkan device. |
   | `vk_*` | The Vulkan description |
   | `hle_gcm`, `lower_gcm` | cellGcmSys: init, the IO map, labels, the command buffer and its wrap, flips, the flip status, handlers and tiles |
   | `present_trace`, `present_gpu`, `present_texgpu` and the other `present_` tests | A frame through the presenter (`tests/present/tests.cmake`). The tests with `gpu` in the name need a Vulkan device. |

   The tests of cellGcmSys and the RSX frame tests of the presenter are in the build only when `XSPE_MACHINE` is
   `ps3` (the default). On a mismatch, a golden test writes `build/tests/golden/<name>.out.got`. It also prints the
   `diff -u` command to run. Run the full `ctest --test-dir build` before you say that the work is complete.

## The current state

This skill does not record the state of the main branch. Read these files for it:

* `src/isa/rsx/README.md`, "Coverage and TODO": the methods with semantics and the open work. Its section "How the
  HLE drives it" tells about `gcm-service`, `gcm-vblank`, `gcm-next-handler` and `*gcm-trace*`.
* `src/present/README.md`: what the presenter draws, and how.
* `docs/shade.md`: the translation of the RSX programs to SPIR-V.
* `docs/gfx.md`: the abstract graphics state.
* `docs/texfmt.md`: the texture, vertex and surface formats, and how a host gets its formats from them.

## When you are not sure

Say so. The references mark some bit layouts *(unverified)*, because they come from memory. Before you use one,
confirm it in a checkout of RPCS3 (facts only) or with a real command stream.
