# Cost models

The matcher ([isel.md](isel.md)) picks the cheapest host translation of each
guest operation. A **cost model** gives the price of every host instruction
class on one machine. The build loads one model per host ISA:

| CMake cache variable | Default | Models | Files |
|---|---|---|---|
| `XSPE_COST_CPU` | `auto` | `znver1`..`znver4`, `skl`, `skx`, `glc`, `rpl`, `x86v2`..`x86v4` | `src/isa/x86/cost/<model>.lisp` |
| `XSPE_COST_GPU` | `gt1030` | `gt1030` | `src/isa/spirv/cost/<model>.lisp` |

```sh
cmake -S . -B build -G Ninja -DXSPE_COST_CPU=znver2
```

Only the selected model's file goes into `XSPE_LISP`. Lisp sees the choice as
`*cost-cpu*` and `*cost-gpu*` (symbols, set by the model's `defcostmodel`).

Like the Vulkan limits and `-march=native`, the cost models make a build
specific to the system it is made for (README, [design.md](design.md)).
`auto` takes the model of the building CPU's core: `cmake/hostcpu.cmake` asks
the C compiler what `-march=native` resolves to (clang's `-target-cpu` in
`-###`, gcc's `-march=` in `-Q --help=target`) and maps it to a model:

| `-march=native` resolves to | Model |
|---|---|
| `skylake`, `kabylake`, `coffeelake`, `cometlake`, `whiskeylake`, `amberlake` | `skl` |
| `skylake-avx512`, `cascadelake`, `cooperlake` | `skx` |
| `alderlake`, `sapphirerapids`, `emeraldrapids` | `glc` |
| `raptorlake`, `meteorlake` | `rpl` |
| `znver1` .. `znver4` | the same; `znver5` and later: `znver4` |
| anything else | `znver4` |

Configuring prints the CPU, the core and the model (`-- Build CPU:
GenuineIntel family 6 model 158, -march=native is 'skylake', 22 x86 features
..., cost model skl` on the i5-9400 this was written on). An explicit
`-DXSPE_COST_CPU=<model>` wins. A build directory configured before `auto`
existed keeps its cached `znver4`: `-DXSPE_COST_CPU=auto` resets it. There is
no generic model yet; models per class of machine (mobile, desktop...) come
later.

**Why these models.** `znver4` was the user's first default. It has the best
data: ucas transcribed its rows from AMD's Zen 4 Software Optimization Guide
and uops.info. ucas derives Zen 1 to 3 from those rows plus about ten latencies
measured per core (Ryzen 5 3550H, Ryzen 5 3600 and the Steam Deck, Ryzen 7
5825U), and marks the rest as estimates. `gt1030` is the only GPU model ucas
has measured on the card.

## The build CPU

Which forms exist is a different question from what they cost. The cost model
prices a core; the **build CPU** says which instructions the machine the build
is for can run. `cmake/hostcpu.cmake` compiles and runs `cmake/hostcpu.c` at
configure time: CPUID leaves 1, 7 (sub-leaves 0 and 1) and 80000001H, with
XGETBV for the OS's AVX state (XCR0[2:1] = 11b, without which VEX forms
raise #UD) [SDM], name each feature as the x86
forms' `(:cpuid ...)` keywords do (`:avx2`, `:fma`, `:bmi2`, `:movbe` ...).
It writes `<build>/gen/hostcpu.lisp`, one `(defhostcpu ... :features (...))`
form (`src/isa/x86/hostcpu.lisp`), and `<build>/gen/hostcpu.h` (`KIT_X86_HAS_AVX2`
...). Instruction selection takes a form only when `x86-form-host-p`: every
feature its `:cpuid` lists is the build CPU's; the recompiler's emitters refuse
any other at build time. So the build never emits an instruction the CPU
lacks, whatever the cost model prices (znver4 prices AVX-512 classes an i5
does not have). Like the cost model, it is a transpile-time constant: the
generated code tests nothing at run time.

`XSPE_X86_FEATURES` is `native` by default; `all` (every feature), or a list
of keywords (`sse2;sse4-1;avx;avx2;fma;bmi1;bmi2;movbe`), builds for another
CPU.

**Tests.** Golden tests that print plans or costs (`isel_*`, `rec_enc`,
`x86_cost` ...) pin `znver4` and a CPU with every feature
(`src/isa/x86/hostall.lisp`), so their output does not change with the
machine. The tests that run the recompiled code (`rec_diff`, `rec_bench`,
`rec_disc`) use the build's own selection, as the kit does.

## Where the numbers come from

Both are generated from ucas (the same author's programmer CAS,
GPL-3.0-or-later) by `tools/costgen` (C99), and the output is committed. Each
file's header names its ucas sources and commit.

* **x86-64**: `costgen` is compiled with ucas's `src/x86data.c` and reads
  `xcost_get()`, so it gets the numbers exactly as ucas computes them. Each
  (µarch, class, width) entry has a latency, a reciprocal throughput, uops,
  ports and a source letter (uops.info, Agner Fog, AMD/Intel guides,
  measured, estimated, derived). `cost/xclass.lisp` lists the classes:
  ucas's name for each, ucas's description of the forms it holds, and the
  mnemonic stems of that description.
* **GT 1030**: this model exists only as ucas-language text, the prelude's
  `model gt1030 { ... }` (a C string in ucas's `src/parse.c`). `costgen`
  transliterates it using the class names in `src/model.c` and ucas's rules
  for classes a model does not list. Prices are issue cost per warp
  instruction relative to an fadd, measured at full occupancy (throughput).
  The prelude has no latencies. Where a calibration test
  (`tests/gt1030/results/2026-11-11.md`) is a single operation of one class,
  its measured latency in SM clocks is added. The prelude's fusions (`lop3`,
  `imad`, `ffma`...) and its `folds` are kept under `:props`.

Regenerate with
`cmake -S . -B build -DXSPE_REGEN=ON -DXSPE_UCAS_DIR=$HOME/ucas && cmake --build build --target cost_gen`.
In that mode the test `cost_regen` requires the committed files to match a
fresh run.

## The interface

`src/core/cost.lisp` (package `CORE`) holds the models:

```lisp
(defcostmodel znver4 :isa :x86 :role :cpu :unit :cycle :doc "..." :props (:features (...) ...)
  :rows ((:alu (:x 1 0.25 1 "ALU0 ALU1 ALU2 ALU3" :d)) ...))

(cost-class-entry 'znver4 :valu :y)  ; -> a cost-entry: cost-lat cost-rtp cost-uops cost-ports cost-src
(cost-units entry)                    ; -> the integer the matcher sums
```

**The scalar cost**: `units = round(1000 * reciprocal throughput) + round(latency)`.
Throughput decides. Latency breaks ties at one unit per cycle (a thousandth
of a throughput cycle), so of two forms with the same throughput, the one with
the shorter dependency chain wins. An unknown latency adds 0.

Each target maps its own forms onto classes:

```lisp
(x86-form-cost 'vpaddd.ymm.ymm.ymm/m256)   ; -> entry, :valu, :y   (units 251 on znver4)
(x86-form-cost 'div.r/m64 'znver2)         ; -> entry, :div64, :x  (lat 41, rtp 9)
(spv-op-cost "OpIMul" 'i32)                ; -> entry, :imul, :ucas (cost 3, lat 13.6)
(spv-op-cost "OpFAdd" 'f64)                ; -> 32.375: fadd times the model's f64 factor
(spv-op-cost '(glsl Sqrt) 'v4f32)          ; -> 16: fsqrt times 4 components
(spv-op-cost "OpUDiv" 'u32 :const t)       ; -> idivk, a division by a constant
```

* **x86** (`src/isa/x86/cost.lisp`): ucas has no mnemonic-to-class table,
  only each class's description. The table `*x86-form-classes*` is
  xspe's own. `x86-mnemonic-source` separates the mnemonics that ucas's
  description names from the ones placed here. Operand rules refine the
  class (shift by CL, one-operand IMUL, 64-bit DIV, vector shift by an
  immediate, MOVD to a GPR, a store form). The width is `:y` for 256-bit
  forms. A form with no class costs ucas's `:libm` estimate, 12 cycles of
  throughput on Zen 4, which is dear on purpose. A form that the model's core
  cannot run (a class it lacks, or a CPUID feature missing from its
  `:features`) has no entry.
* **SPIR-V** (`src/isa/spirv/cost.lisp`): the class is ucas's own,
  transliterated from `cost_class()` in ucas's `src/spirv.c`. The price is
  the class's cost, times the factor (3 for `Length`, 2 for a clamp), times
  the result's component count, times `f64` for a 64-bit float. ucas prices
  loads, stores, atomics, barriers, branches and subgroup operations
  elsewhere (by memory kind or control flow). xspe gives them the plain
  class (`:added`). Composites and copies are free, as in ucas. Anything else
  costs `:idiv` (28.5).

## Coverage (znver4, gt1030; printed by the tests `x86_cost` and `spirv_cost`)

* x86: 1489 of 1791 forms have a class, including 869 of the 884 with
  semantics. 536 mnemonics are named by ucas's class descriptions and 207 are
  added here. The forms without a class are x87, system, string, SHA,
  VNNI/IFMA and similar, mostly `:unread`. `x86_costall` prints a sample
  from every model and how many priced forms each cannot run.
* SPIR-V: ucas gives a class to 89 of the 877 core instructions, including 68
  of the 80 with semantics. 25 more get an added class.

## Known gaps (ucas data as it is)

* The Zen 1 and Zen 3 tables keep Zen 4's AVX-512-only classes (`:vmullq`,
  `:vternlog`...), because ucas strips them only for Zen 2 and Raptor Lake.
  No xspe form uses those classes (there are no EVEX forms).
* gt1030 lists no 64-bit integer classes (`iadd64`...), so 64-bit integer
  operations are priced at their 32-bit class, as ucas does. The calibration
  measured `x_i64add` at 2.02 and `x_i64mul` at 15.5, but the model does not
  use them.
