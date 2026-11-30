# Writing the description

The description is Common Lisp in two layers.

* **Compile time**: macros, `eval-when`, tables, generators. Any Common Lisp
  that ctil's evaluator supports (lists, hash tables, closures, `loop`,
  `format`, structs). This code runs only inside ctil (and in ECL, when the
  tests' optional oracle checks it).
* **Run time**: the bodies that become C, such as instruction semantics, HLE
  functions and device logic. These must stay inside the **static subset**
  below.

Every file must load and behave identically in ECL and in `ctil --eval`:
the tests compare ctil with golden files, and `-DLPS3_ECL_ORACLE=ON`
checks the same files against ECL ([tests.md](tests.md)).
Use `#+ctil` / `#-ctil` only inside `src/core`.

## The static subset

* Values: integers of a known width, `single-float` / `double-float`,
  booleans (`t` / `nil` as truth values), structs (`defstruct` with a
  `:type` on every slot) and fixed-size typed arrays
  (`(simple-array u32 (128))`).
* No conses, lists, strings, closures or symbols as runtime values. String
  literals are allowed only as arguments of host functions.
* Integers keep their exact CL meaning. Wrap register-width results
  explicitly: `(wrap 64 (+ a b))`. An exact result that does not fit 64 bits
  outside a `wrap`/`ldb`/`logand mask` traps at run time, as a safe CL
  signals an error. A value that may be `nil` cannot be used as a number.
* Declare parameter and slot types with `(declare (type u32 x))` or the
  `deftype`s of `src/core/types.lisp`.
* Control: `let`, `let*`, `setq`/`setf`, `if`/`when`/`unless`/`cond`/`case`,
  `block`/`return-from`, `tagbody`/`go`, `dotimes`, `loop` without
  accumulation, calls to other runtime functions, `defhost` calls.
* `defvar`/`defparameter` globals hold static state. Their initial value
  is computed at compile time and emitted as C data; declare their type with
  `(declaim (type ...))`.

## The core vocabulary (`src/core`)

Every semantics body (guest ISAs **and** host helper ISAs) uses the same
forms, so ctil can match the meaning of a guest operation against host
operations. One meaning gets one spelling.

| File | Forms |
|---|---|
| `types.lisp` | `u1`..`u128`, `s8`..`s64`, `f32`, `f64` |
| `bits.lisp` | `wrap`, `sext`, `bit-field`, `bit-at`, `b2i`, `rotl`, `rotr`, `bswap`, `clz`, `ctz`, `popcnt`, `ones`, `carry-out`, `add-overflow`, `saturate` |
| `float.lisp` | `f32-bits`, `bits-f32`, `f64-bits`, `bits-f64` |
| `vec.lisp` | `v128`, `lane`, `set-lane`, `vlanes`, `vmap`, `vsplat`: lanes numbered big-endian, lane 0 most significant |
| `mem.lisp` | `mem-read`, `mem-write` (big-endian guest main memory, a host interface) |
| `host.lisp` | `defhost`, `define-entry` |
| `native.lisp` | `slot-offset`, `entry-address`: a C struct slot's offset and an entry's address, for code that writes machine code (0 in a Lisp, which runs none) |
| `isa.lisp` | `defisa`, `definsn`, `define-executor`, `define-decoder`, `isa-encode`, `isa-fields-of` |
| `gfx.lisp` | the abstract graphics state: `defgfxstate`, `defgfxenum`, `gs`, `gfx-draw`, `gfx-clear` (RSX and Vulkan) |
| `cost.lisp` | cost models (compile time, not semantics): `defcostmodel`, `cost-class-entry`, `cost-units`, `*cost-cpu*`, `*cost-gpu*` ([cost.md](cost.md)) |

Bit positions in the core are LSB-0. An ISA whose manuals number bits MSB-0
(PowerPC, SPU) converts inside its own helpers, and its encoding strings are
written MSB first anyway.

## Instruction sets

```lisp
(defisa ppu :width 32 :endian :big :state ppu)

(definsn ppu addi "001110 rt:5 ra:5 si:16"
  (:asm "addi" rt ra si)
  (:doc "Add Immediate")
  (setf (gpr rt) (wrap 64 (+ (if (= ra 0) 0 (gpr ra)) (sext 16 si)))))

(define-executor ppu-execute ppu :illegal ppu-illegal)
(define-decoder ppu-decode ppu)
```

An encoding string lists the instruction word MSB first: `0`/`1` fixed bits,
`.` or `-` bits not decoded, `name:width` a field. In the body, `cpu` is the
state (the ISA's `:state` struct), `insn` the word, and each field is bound as
`(unsigned-byte width)`. The semantics function is `ISA/NAME`, for example
`PPU/ADDI`. Decoders are decision trees generated at compile time.

## Host interfaces

```lisp
(defhost host-mem-read32 ((ea u32)) u32
  ...reference implementation in CL...)
```

A `defhost` is the only way to reach the platform. ctil resolves each call to
the selected resolute's C. The Lisp body is the reference that ECL runs and
that every resolute must match.

## Packages

Each area is a Common Lisp package, named for what it is, never for a
machine unless it is one:

| Package | Area |
|---|---|
| `CORE` | `src/core`: the whole vocabulary, including `cpu` and `insn`, the variables of every `definsn` body |
| `LIB` | `src/lib`: file formats and codecs, guest structs |
| `ISA.PPC`, `ISA.SPU`, `ISA.RSX`, `ISA.X86`, `ISA.SPIRV`, `ISA.VK`, `ISA.RV64`, `ISA.MIPS` | `src/isa/<isa>`: one per ISA, whatever its role in a build |
| `SYS.PS3.LV2`, `SYS.PS3.LOADER` | `src/sys/ps3/lv2`, `src/sys/ps3/loader`: the PS3's firmware and loader |
| `PRESENT`, `ISEL`, `REC` | the presenter, instruction selection, the recompiler |

Every package uses `CL` and `CORE`. An area that needs another uses it:
`SYS.PS3.LV2` uses `ISA.PPC` for the PPU state contract and imports SHA-1
and the guest structs from `LIB`; `SYS.PS3.LOADER` uses `LIB`. A pair's
front-end works in its generic area's package (`ISEL`, `REC`) and exports
its own entry points; `src/rec/ppcx86.lisp` makes `REC` use `ISA.PPC`.

* Each area's first file is `package.lisp`, with its `defpackage` and
  `:export` list. Export only what other areas use, plus the public entry
  points.
* Every other file, tests included, starts with `(in-package :<package>)`.
* ctil gives C names of description symbols the last component of their
  package: `ISA.PPC::GPR` becomes `ppc__gpr`, `CORE::WRAP` `core__wrap`.
* A function that another file defines again (a machine's version of a
  generic hook, such as `iso-read` or `rsx-event`) is declared
  `(declaim (notinline ...))` in its own file: a compiler may call a
  function of the same file directly.

## Variants chosen at build time

What differs between builds is decided at transpile time, never tested at
run time. The selected file is loaded (`model/<name>.lisp`, `cost/<name>.lisp`),
and macros expand to the selected branch:

```lisp
(ppc-model-feature-case
  (:estimate-tables (fres-estimate cpu b))          ; the Cell
  (t (fp-div-op cpu 1 #x3FF0000000000000 b)))       ; another PowerPC model
(ppc-model-case ((:gekko :broadway) ...) (t ...))
(ppc-model-value :cache-line)                       ; a constant
```

## File conventions

* ISAs live in `src/isa/<isa>`, machines in `src/sys/<machine>`, file
  formats in `src/lib`. Each area has a `files.cmake` that appends its
  files, in load order, to `LPS3_LISP` (`package.lisp` first);
  `src/files.cmake` picks the areas of the build (docs/design.md).
* Generated Lisp lives in `<area>/gen/` with a header naming its generator
  and input (with version). It is committed.
* Each file starts with `;;;; name.lisp - one line` and the SPDX line.
