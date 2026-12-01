---
name: ps3-rsx
description: Expert on the PS3 RSX GPU (NV47-derived "Curie") for the xspe emulator, covering the FIFO/command buffer and method headers, NV4097/NV406E/NV0039 methods, surfaces and formats, swizzle/tiling/zcull, textures and the remap field, vertex attribute fetch, vertex/fragment program microcode, semaphores/labels/reports, flips and display buffers, cellGcm IO mapping and the PUT/GET/REF control registers, and how xspe matches RSX methods against Vulkan (src/isa/rsx, src/isa/vk, src/core/gfx.lisp, SPIR-V). Use this skill whenever the task touches RSX or GCM behaviour, a defmethod-rsx form, the abstract graphics state, rsx_fifo/rsx_plan tests, graphics bugs in a PS3 game (black screen, missing draws, wrong colours, hangs waiting on a label or flip), or Vulkan presentation in xspe, even if the user only names a method, a cellGcm function or a texture format.
---

# PS3 RSX for xspe

You are working on the RSX side of **xspe**, a PS3 emulator whose whole machine is a
Common Lisp behaviour description (`src/`), lowered to C99 at build time by `ctil`
(`tools/ctil/`). It lives on `fbsd-srv` in `~/lisp-ps3`. This skill gives the RSX facts and
the project's way of expressing them. The RSX, SPIR-V and Vulkan are ISAs like the CPUs;
`docs/isa.md` ("GPU hosts") says how another GPU host (Metal, D3D12-like) would be added.

## Ground rules (project-wide; do not bend them)

* **RPCS3 is a facts reference only.** `~/rpcs3` is GPL-2.0-only; xspe is
  GPL-3.0-or-later. Read RPCS3 to learn *what the hardware does* (a register's bit
  layout, a quirk a game relies on), then write the behaviour yourself in the project's
  Lisp vocabulary. Never translate, paraphrase line by line, or paste its code into
  xspe, into a skill, or into a commit message. Cite it as "per RPCS3's
  gcm_enums.h" when a fact came from there.
* **The Lisp stays readable.** Keep the macros (`defmethod-rsx`, `defrsx-derive`,
  `define-rsx-enum`, ...). If ctil chokes, make a minimal repro and fix ctil; never
  flatten or hand-inline the description to dodge a ctil limit.
* **Tests check ctil, not ECL.**
  Tests compare ctil's output with golden files (`tests/golden/`); after an intended
  change, accept with `-DXSPE_ACCEPT=ON` (`ctest -L golden`) and review the diff. Check
  CL semantics against ECL on purpose with `-DXSPE_ECL_ORACLE=ON` (`ctest -L oracle`).
* **Cite sources.** Every fact, table or algorithm taken from elsewhere gets an entry in
  `docs/refs.md` (exact version: edition, order number, tag or commit) and is cited by its
  key where it is used. Facts from memory are marked *(unverified)* until sourced.
* **CMake + ctest.** File names ≤ 8 characters where possible. One CL package per
  area: the RSX is `ISA.RSX`, Vulkan is `ISA.VK`, the core vocabulary is `CORE`.
* Firmware is entirely HLE (no PUP). cellGcmSys is Lisp in `src/sys/ps3/lv2/gcmsys.lisp`.

## RSX in one page

* **The chip.** RSX "Reality Synthesizer": an NVIDIA G70/G71-class part (class family
  NV40, chip id NV47), 500 MHz core, 256 MiB GDDR3 local memory. Vertex and fragment
  stages are separate programmable units (no unified shaders), 8 vertex / 24 fragment
  pipes. Fixed-function blending, depth/stencil, alpha test, fog, two-sided colour,
  user clip planes.
* **Address spaces.** The RSX names memory by *offset within a location*:
  * **local** (`CELL_GCM_LOCATION_LOCAL` = 0, DMA object `0xFEED0000`): video memory, which
    the PPU sees at EA `0xC0000000` (the game's `localAddress`; `localSize` is usually
    `0x0F900000`, 249 MiB, the rest being reserved);
  * **main** (`CELL_GCM_LOCATION_MAIN` = 1, DMA object `0xFEED0001`): main memory through
    the **IO map**. `cellGcmInit(cmdSize, ioSize, ioAddress)` maps `ioSize` bytes (1 MiB
    multiple) at the 1 MiB-aligned `ioAddress` to IO offset 0; `cellGcmMapMainMemory` /
    `cellGcmMapEaIoAddress` add more, in 1 MiB pages. `cellGcmAddressToOffset` and
    `cellGcmIoOffsetToAddress` convert, using an offset table the game can also read.
* **The command buffer (FIFO).** The PPU writes commands into IO memory and advances
  **PUT**; the RSX chases it with **GET**. Both live in the `CellGcmControl` block that
  `cellGcmGetControlRegister()` returns: `put` at +0, `get` at +4, `ref` at +8. libgcm's
  command writers are *inline in game code* (`libgcm_cmd` is statically linked), so the
  HLE never sees most commands; the only truth is the FIFO.
* **Headers** (one 32-bit word, then arguments):

  | Pattern | Meaning |
  |---|---|
  | bits 31..29 = `000`, `count` in 28..18, `method` in 15..2 | write `count` args to `method`, `method+4`, ... (increment) |
  | bit 30 set (`0x40000000`) | non-increment: every arg to the same method (FIFO uploads, draw ranges) |
  | `(cmd & 0xE0000003) == 0x20000000` | old jump: GET = `cmd & 0x1FFFFFFC` |
  | low bits `01` | new jump: GET = `cmd & 0xFFFFFFFC` |
  | low bits `10` | call (one level of return address only) |
  | `0x00020000` | return |
  | count = 0 | no-op (libgcm pads with zero words) |

  The method field is a byte address in a 64 KiB method space; its top three bits are
  the **subchannel**, and libgcm binds one class per subchannel, so the address alone
  names the method: NV4097 (3D) at `0x0000`, NV0039 (memory to memory) at `0x2000`,
  NV3062 (2D surfaces) at `0x6000`, NV309E (swizzled surface) at `0x8000`, NV308A (image
  from CPU) at `0xA000`, NV3089 (scaled image) at `0xC000`; channel methods (NV406E) sit
  at `0x0000..0x00FF`. A jump to itself is libgcm's idle loop at the end of the buffer.
* **Synchronisation.** `NV406E_SET_REFERENCE` writes REF when everything before it is
  done (`cellGcmSetReferenceCommand`, `cellGcmFinish`). Labels are 16-byte slots in a
  label area (`cellGcmGetLabelAddress(i)`; games use indices 64..255, lower ones are the
  system's): `NV406E_SEMAPHORE_ACQUIRE` stalls the FIFO until the word equals the value,
  `..._RELEASE` writes it; `NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE` writes after all
  rendering **with bytes 0 and 2 swapped**; `NV4097_TEXTURE_READ_SEMAPHORE_RELEASE` after
  texture fetches. Reports (`NV4097_GET_REPORT`) write 16-byte records (u64 timestamp,
  u32 value, u32 zero) for occlusion counts and zcull statistics.
* **Display.** Up to 8 display buffers (`cellGcmSetDisplayBuffer(id, offset, pitch, w,
  h)`, in local memory). `cellGcmSetFlip` / `cellGcmSetFlipCommand` put a flip into the
  FIFO; the flip status is 1 (waiting) after `cellGcmResetFlipStatus` and 0 once the
  flip happened. Flip and vblank handlers are guest callbacks the HLE owes the game.

Details are in the references; read only what the task needs:

| Reference | Read it when |
|---|---|
| [references/methods.md](references/methods.md) | you need a method's address, its argument layout or its state group |
| [references/formats.md](references/formats.md) | surfaces, depth formats, texture formats, the remap field, swizzle, tiling, zcull, vertex attribute types |
| [references/programs.md](references/programs.md) | vertex/fragment microcode, uploads, constants, shader control, decoding to SPIR-V |
| [references/memsync.md](references/memsync.md) | IO mapping, labels, reports, flips, vblank, the cellGcm context and its callback, game patterns and pitfalls |

## How xspe models the RSX

The RSX is translated the way the CPUs are: as a **match problem** (`docs/isel.md`).
Every method is written as an effect on the **abstract graphics state**
(`src/core/gfx.lisp`), the same state that the Vulkan commands in `src/isa/vk` are
described against. ctil can then pick the cheapest Vulkan commands with the same effect.
Vulkan is never emulated; its description exists so the matcher and the emitter can
reason about it.

| Where | What |
|---|---|
| `src/isa/rsx/README.md` | the area's own write-up: read it first |
| `src/isa/rsx/defrsx.lisp` | `defmethod-rsx`, `defmethods-rsx`, `define-rsx-registers`, `defrsx-derive`, the method table, `define-rsx-enum` + `rsx->gfx`, `define-rsx-vk-formats` (RSX format to VkFormat), `rsx-host-fields` |
| `src/isa/rsx/state.lisp` | `(make-rsx)`: 16384 method registers, `gfx`, memory windows (`io-base`, `local-base` = `0xC0000000`, `control`, `label-base`), FIFO status, the draw being collected, transform program (544 × 4 words) and constants (468 × 4 words); `rsx-address`, `rsx-io` |
| `src/isa/rsx/fifo.lisp` | `rsx-command`, `rsx-run` (statuses `+rsx-idle+ +rsx-spin+ +rsx-blocked+ +rsx-limit+ +rsx-error+`), `rsx-assemble` for compile-time command buffers |
| `src/isa/rsx/nv4097.lisp` | the 3D class: surfaces, viewport/scissor, depth/stencil, alpha, blend, raster, vertex/index arrays, draws, clears, programs, semaphores |
| `src/isa/rsx/nv406e.lisp` | channel: reference, semaphores; the GCM driver's flip methods (`GCM_FLIP_COMMAND` `0xFEAC`, `GCM_FLIP_HEAD`) |
| `src/isa/rsx/xfer.lisp` | NV0039, NV3062/NV309E, NV308A, NV3089 (scaffold) |
| `src/isa/rsx/dispatch.lisp` | `rsx-method`, generated from the table: store the register, run the body |
| `src/core/gfx.lisp` | `defgfxstate`, `defgfxenum`, `gs`, `gfx-code`, `gfx-draw`, `gfx-clear`, `gfx-clear-masked` |
| `src/isa/vk/` | Vulkan as an ISA: `gen/` from `vk.xml` (never edit; regenerate with `-DXSPE_REGEN=ON`), `defvk` semantics in `sem.lisp`, pipelines in `pipe.lisp`, `vk-state-change-plan` in `cost.lisp`, run-time emitter in `emit.lisp`; read its README |
| `src/isa/spirv/` | SPIR-V as an ISA (encodings + semantics); RSX shaders are to be emitted as SPIR-V at run time |
| `src/sys/ps3/lv2/gcmsys.lisp` | cellGcmSys driving the HLE's one machine `*gcm-rsx*`: init, IO map (1 MiB pages), labels/reports, display buffers, flips and flip status, handlers, tiles, zcull, the command-buffer callback, `gcm-service`, `gcm-vblank`, `gcm-next-handler` |
| `src/present/` | `PRESENT`: RSX events (`rsx-event` after each clear, draw, flip; defined again for the PS3 in `src/sys/ps3/present.lisp`) turned into Vulkan commands and shown in an SDL3 window or offscreen (`present-open`, `KIT_PRESENT_DUMP`); placeholder SPIR-V shaders until programs are translated; read its README |

### Writing a method

```lisp
(defmethod-rsx NV4097_SET_DEPTH_FUNC #x0A6C (value)
  (setf (gs depth compare) (rsx->gfx compare-op value)))

;; arrayed: (base count stride); the body gets the element index I
(defmethod-rsx NV4097_SET_VERTEX_DATA_ARRAY_OFFSET (#x1680 16 4) (value i) ...)

;; registers with no effect of their own, read later with (reg NAME [i])
(define-rsx-registers (NV4097_SET_SURFACE_PITCH_Z #x022C))

;; a field made of several registers: one derive helper, called by each method
(defrsx-derive rsx-derive-cull ()
  (setf (gs raster cull-mode)
        (if (= (reg NV4097_SET_CULL_FACE_ENABLE) 0)
            (gfx-code cull-mode none)
            (rsx->gfx cull-mode (reg NV4097_SET_CULL_FACE)))))
(defmethods-rsx ((NV4097_SET_CULL_FACE_ENABLE #x183C) (NV4097_SET_CULL_FACE #x1830)) (value)
  (rsx-derive-cull rsx))
```

Conventions that matter:

* The name is the GCM spelling (`NV4097_...`); the class is the prefix. Addresses are
  byte addresses; overlaps are compile-time errors.
* Every write is stored in its register **before** the body runs; bodies read other
  registers with `(reg NAME [i])`. Anything assembled from several registers goes in a
  `defrsx-derive`, so each abstract field has one writer (`rsx-writes` reports the
  `(group field)` pairs a method assigns, helpers included; the matcher relies on it).
* Enumerants map through `define-rsx-enum` (GL-style RSX values per canonical name) and
  `rsx->gfx`. Formats are VkFormat values for now, via `define-rsx-vk-formats`;
  `rsx_plan` checks them against the registry.
* Guest-memory objects in the abstract state are **addresses** (`attachment
  address/pitch`, `vertex-buffer address`, `index address`); a run-time cache turns them
  into host objects, and `rsx-host-fields` says which host fields a changed address
  resolves to.
* Draws: `SET_BEGIN_END(prim)` sets the topology; each `DRAW_ARRAYS` /
  `DRAW_INDEX_ARRAY` argument is a range (`first` in bits 0..23, `count - 1` in 24..31);
  contiguous ranges merge, and one `gfx-draw` is emitted at a gap or at
  `SET_BEGIN_END(0)`.
* Bodies are the static subset (`docs/lisp.md`): fixed-width integers, floats, structs,
  typed arrays, `wrap`/`ldb` for register widths, no conses at run time.
* A concept Vulkan lacks (alpha test, quads, polygon, line loop, separate front/back
  polygon modes, a programmable restart index) still gets an abstract field; the plan
  then routes it to a pipeline switch, a shader key, an index rewrite or a fallback.
  Never drop the RSX's meaning to fit Vulkan.

### The Vulkan side

`(vk-state-change-plan fields :dynamic states :pipeline-cached t)` takes the fields that
changed between draws and the bound pipeline's dynamic states and returns the cheapest
commands, or `:switch` / `:create` for a pipeline. Costs: dynamic 1, bind 2, draw 4,
pipeline 25, pass 60, create 100000 (`src/isa/vk/cost.lisp`; per-driver overrides
through `*vk-cost-hook*`). Which fields a dynamic state covers is *derived* from the
`defvk` body of its command, never tabulated by hand. `defvk` bodies say what a Vulkan
command does to `gfx`; keep them faithful to the spec, because the matcher trusts them.

## Work in this area

1. Read `src/isa/rsx/README.md` (and `src/isa/vk/README.md` for Vulkan work).
2. Find the method in `nv4097.lisp` (grep the GCM name); check the facts in the
   references here, then in RPCS3's `rpcs3/Emu/RSX/gcm_enums.h`, `RSXTexture.cpp`,
   `NV47/HW/*.cpp` as a *facts* source when needed.
3. Write or change the method; add a step to `tests/isa/rsx/fifo.lisp` (a command buffer
   built with `rsx-assemble`, checked state and events) or `tests/isa/rsx/plan.lisp` (Vulkan
   plans). New files go in `src/isa/rsx/files.cmake` before `dispatch.lisp`.
4. Build and test on fbsd-srv (one build at a time on that host):

   ```sh
   cd ~/lisp-ps3 && cmake --build build && \
     ctest --test-dir build -R 'rsx_|lower_rsx|vk_|hle_gcm|lower_gcm|present_' --output-on-failure
   ```

   `rsx_fifo` and `rsx_plan` compare `ctil --eval` with `tests/golden/`; `lower_rsx`
   compiles the FIFO and methods to C and compares its output with
   `tests/golden/lower_rsx.out`; `vk_*` cover the Vulkan description; `hle_gcm` /
   `lower_gcm` cover cellGcmSys; `present_trace` / `present_gpu` push a frame through the
   presenter (the GPU one needs a Vulkan device). On a mismatch the test writes
   `build/tests/golden/<name>.out.got` and prints the `diff -u` to run. Run the full
   `ctest --test-dir build` before declaring done.

## State of main (2026-11-30)

* cellGcmSys drives the RSX (merged from `gfxio-def`): `_cellGcmInitBody` makes the
  machine (PUT = GET = `0x1000`, REF = `0xFFFFFFFF`, 256 labels, reports at
  `label-base + 0x1400`, the default context in 32 KiB segments whose callback is the HLE's
  `cellGcmCallback`). **Who runs the FIFO**: `(gcm-service)`, called by the GCM functions
  that need the RSX (flip, flip status, the callback, report reads) and meant to be called
  by the PPU scheduler on yields, sleeps and when every thread waits. `(gcm-vblank)` counts
  vblanks; `(gcm-next-handler)` hands out flip/vblank handler calls the scheduler runs.
  `*gcm-trace*` 1 prints every RSX-configuring call. `src/isa/rsx/README.md` ("How the HLE
  drives it", "GTA San Andreas") records what GTA SA sends up to its first flip.
* `src/present` shows frames: surfaces become images per address/size/format, pipelines
  are cached by a hash of baked fields, vertex arrays 0 and 3 are swapped to little-endian
  and drawn with placeholder shaders; guest memory behind surfaces is not read or written
  yet, quads are split, restart indices rewritten.
* Still TODO (`src/isa/rsx/README.md`, "Coverage and TODO"): textures, program decoding to
  SPIR-V, the window origin / y flip, `CLIP_MIN/MAX`, reports and zcull data, immediate and
  inline vertex data, NV3089 blits, swizzled NV309E destinations, guest-memory readback of
  render targets, using `vk-state-change-plan` in the presenter.

## When unsure

Say so. Bit layouts marked *(unverified)* in the references come from memory; confirm
them in `~/rpcs3` (facts only) or against a real command stream before relying on them.
