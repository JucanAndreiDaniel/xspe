# ctil

## Index

* [Memory](#memory)
* [Workers](#workers)
* [Usage](#usage)
* [Lowering](#lowering)
  * [Integers: exact, or trap](#integers-exact-or-trap)
  * [Floats](#floats)
  * [Partial evaluation](#partial-evaluation)
  * [Data and control](#data-and-control)
  * [Weak sections](#weak-sections)
  * [The C prefix](#the-c-prefix)
  * [Resolutes](#resolutes)

ctil (Clisp TranspILer) is the build-time tool that turns the description
into C99. It is C99 itself (`tools/ctil/src`).

| File | Role |
|---|---|
| `lisp.h` | Object model (conses, symbols, 512-bit integers, floats, strings, vectors, structs, hash tables, streams) and the GC interface |
| `ival.c` | Exact 512-bit integer arithmetic for transpile-time constants |
| `obj.c` | Cells, symbols, lists, errors, and the mark-and-sweep garbage collector |
| `reader.c` | The standard CL reader: `#+`/`#-` (feature `:ctil`), radix integers, backquote, `#n=` and `#n#` (no circular object) |
| `print.c` | `prin1` / `princ`, with `*print-circle*` labels and `*print-readably*` (an error for an object that does not read back) |
| `worker.c` | Worker processes for a long search (below) |
| `eval.c` | The evaluator: special operators, non-local exits, lambda lists, multiple values |
| `builtin.c` | Built-in functions: numbers, lists, strings, hash tables, structs, `format`, streams |
| `lower.c` | Lowering of the static subset to C99 |
| `../lisp/prelude.lisp` | The standard CL macros and functions written in Lisp (`setf`, `loop`, `defstruct`, ...) |
| `../resolute/` | C99 implementations of the host interfaces, per platform |

## Memory

Every Lisp object is a cell of a mark-and-sweep heap. The roots are the
symbol table, registered static variables, and a conservative scan of the C
stack and registers. Strings, vectors, struct slots and hash arrays are
malloc'd and freed with their cell. The small integers -256..1023 are shared.
The evaluator caches macro expansions per form, and the cache is cleared at
each collection.

The conses an evaluation needs only while it runs (a call's argument list,
the bindings of a lambda list, LET and MULTIPLE-VALUE-BIND, the entries of
BLOCK and TAGBODY) are not heap cells: they come from the evaluator's stack
and go back when their form returns or is left by a non-local exit. What
could keep one past that copies it to the heap first: a closure (its
environment), a &rest list, LIST and VALUES. A collection that finds one held
by a heap object or a root stops ctil with an internal error.

* `CTIL_GC_STATS=1` prints each collection.
* `CTIL_GC_STRESS=N` collects every N allocations (to test the GC).

## Workers

The evaluator keeps its state in globals with no locks, so a long search
runs on more cores in copies of ctil, not in threads (`worker.c`).
`worker-map` (`src/core/worker.lisp`) forks the workers after the setup.
The items wait in one pipe that every worker reads, so a worker that ends
an item early takes the next. A worker prints each item's result when the
item ends, with `*print-circle*` labels (`#1=`, `#1#`) for what the result
holds more than once, so the result that ctil reads back has the same
sharing; two items' results share nothing, whichever worker took them. A
result must read back (`*print-readably*`): a hash table, a struct or a
function in it is the item's error. ctil puts the results in item order,
writes what each item printed in that order, and adds the counts of
`*worker-counts*`. A worker that fails stops the others, and ctil stops
with the item and the worker's error. A function that leaves the map in a
worker (a `throw` or a `return-from` to a place outside it) is such an
error. When ctil itself ends (killed, a timeout), each worker stops at the
item under way and says so on stderr.

* `CTIL_WORKERS=N` (1 to 256) gives the count. Not set, it is 1: the search
  runs in ctil alone. Where there is no `fork` (MS-DOS, Windows), the count
  is always 1. It is 1 in a worker too: a map inside a map runs in the
  worker that meets it. The build's searches take `XSPE_CTIL_WORKERS`; a
  test takes the variable from the environment of ctest.
* The plans are the same with any count only when a search gives an item
  the same result whatever items it did before it (`isel_workers`).
* A worker repeats the work that a cache of the search shares between
  items (the prices of the plans, the lane tiles), so the time does not
  fall as 1/N.
* A worker is a copy of ctil, and the memory that it fills is its own: about
  0.3 GiB for an SPU or PPU worker, 1.2 GiB for an AArch32 worker.

## Usage

```
ctil --read FILE...                print every form read
ctil --eval [-P PRELUDE] FILE...   evaluate files after the prelude
ctil --emit OUT.c [-P PRELUDE] [-R unix,...] [--prefix NAME] FILE...
                                   evaluate, then lower every function
                                   reachable from the entries to C99;
                                   NAME (default kit) is the C prefix
```

## Lowering

Every function reachable from the `define-entry` entries is lowered to C99,
specialised for the types of its arguments. ctil finds the entries and the host
interfaces (`*ctil-entries*`, `*ctil-hosts*`, `src/core/host.lisp`) in the
package `CORE` (or `CL-USER`).

### Integers: exact, or trap

* Each integer expression has an exact type `(unsigned-byte N)` or
  `(signed-byte N)`.
* Up to 64 bits a value is a C integer. From 65 to 128 bits (either sign) it
  is a `kit_u128` (`<prefix>_u128`), two's complement for signed types. That covers v128
  registers, `(+ u64 u64)`, 64x64 products and soft-float mantissas. From
  129 to 256 bits it is a `kit_u256` (two 128-bit halves): ymm registers,
  128x128 products, the signed 128-bit values of a 64-bit division. The
  helpers of the two wide classes are twins (`add128`, `add256`, ...).
* Under `(ldb (byte N P) ...)`, `(logand MASK ...)`, `wrap` and
  `(the (unsigned-byte N) ...)`, the operands of `+ - * logand logior logxor
  lognot ash` are computed modulo 2^N, in 64, 128 or 256 bits.
* An exact result whose inferred width exceeds its operands' class (128
  bits, or 256 when an operand is 256-bit) is computed with checked
  operations of that class: `(+ u128 u128)` stays checked 128-bit
  arithmetic, and `(wrap 256 (* a b))` is how a 256-bit product of
  narrower values is asked for. A join of values of at most 128 bits stays
  within 128. Narrowing a value into a smaller variable, slot or parameter
  is checked too. Checks trap only on a real overflow, where a safe CL
  signals an error; `CTIL_UNCHECKED` removes them.
* `(the (signed-byte N) x)` and `(the (unsigned-byte N) x)` are trusted, as
  SBCL trusts them at safety 0. This is how `sext` stays cheap.
* Shifts by a run-time count whose type is small (a 5-bit field, say) get
  a bounded result width. `ldb`/`dpb` accept run-time positions and sizes,
  checked to stay within 64, 128 or 256 bits.
* Constants up to 256 bits have a run-time value (`kit_mk256`); a constant
  expression whose steps are wider is folded. CORE's `sext` of more than
  128 bits complements the complement's field instead of subtracting
  2^n, a constant of n + 1 bits.

### Floats

* `single-float`/`double-float` values are C `float`/`double`.
* CORE's IEEE primitives (`fadd`, `fmul`, ... on bit patterns,
  [float.md](float.md)) are recognized by name before they expand: in round
  to nearest even (a constant `:rne`) on `:f32`/`:f64`, the arithmetic, the
  f32/f64 conversions, `int-to-f` and the quiet comparisons lower to the
  host's C float operations (`ctilrt.h`), everything else to their exact
  reference in Lisp. Generated C is compiled with `-ffp-contract=off` (and
  `ctilrt.h` says `#pragma STDC FP_CONTRACT OFF`), and requires
  `FLT_EVAL_METHOD` 0.

### Partial evaluation

* Constant arguments specialise the callee (at most 8 specialisations per
  function). Variables bound to constants and never assigned are
  propagated. Arithmetic on constants is folded. A test known at compile
  time lowers only its live branch.
* Closures remember the package they were defined in, and macros in their
  bodies expand with `*package*` bound to it, as if compiled with their file.

### Data and control

* Struct and array values are pointers to their storage. Struct and array
  slots are embedded, so they cannot be replaced at run time. A struct with
  `:include` embeds its parent as the first member `base`.
* Globals (`defvar`/`defparameter`) become C data initialised from their
  compile-time values (trailing zeros left implicit).
* The types of `let` variables and `block` results grow to a fixpoint. A
  variable that keeps growing is widened to 64 (or 128) bits and frozen.
  Expansions are memoised per form, so each pass sees the same forms.
* `(%slot-offset 'type 'slot)` lowers to `offsetof()` of the slot in the C
  struct, `(%entry-address 'name)` to the address of an entry's C function
  (entry prototypes come before every function); the evaluator gives 0. Use
  them through `slot-offset` and `entry-address` (`src/core/native.lisp`).
* `&optional`/`&key` are resolved at the call site. A function whose value
  is always `nil` becomes `void`.
* Not yet: multiple values, closures as values, `flet`/`labels`, special
  bindings, `catch`/`throw`/`unwind-protect`.

### Weak sections

ctil knows the description's host locks (`deflock`, `src/core/lock.lisp`). A
lock is `:strong` (always taken: the stripes of the 128-byte lines, the guest
hardware's own atomicity) or `:weakenable` (the machine lock of `src/sched`).
A build with the `weak-locks` switch (docs/design.md, "Build switches": on in
hle, off in mle and lle) runs `(weak-section (LOCK) form else)` as FORM
without the lock; any other build lowers ELSE and FORM is not in the program.

* A function is written once. What it does before a `(strongly (LOCK) ...)`
  is its uncontended path; reaching a `strongly` without the lock takes it
  (the lock's `:upgrade` function), and it stays taken to the section's end.
* Before lowering FORM, ctil walks every function it reaches, every branch
  taken, and refuses the program when code outside a `strongly` calls a host
  function that `lock-free-hosts` does not list (the lock's own take,
  release and waits among them), refers to a global that no `weak-globals`
  declares (`:frozen`: changes only while no weak section runs; `:own`: an
  array by thread), or assigns a `:frozen` one. The error names the chain of
  calls and the global or host function (`tests/reject/weak*.lisp`).
* The check is lexical: code after an `if` one of whose branches is a
  `strongly` counts as outside it.
* Not checked, the author's to keep: that an `:own` element is the running
  thread's, that a `:frozen` array is not stored into through `setf`, that
  guest memory is changed by compare-and-swap or in fields a compare-and-swap
  made the thread's own, and that a `strongly` body checks again under the
  lock what was read before it.

### The C prefix

Every name the generated C shares with the resolutes starts with
`<prefix>_` (`--prefix`; the CMake setting `XSPE_PREFIX`; default `kit`):
the helpers and types of `resolute/common/ctilrt.h` (`kit_u128`,
`kit_add128`, `kit_trap`), the host functions (`kit_host_mem_read32`) and the
entries (`(define-entry main "main" ...)` is `kit_main`). The generated file
starts with `#define CTIL_PREFIX kit` and `#define CTIL_ENV_PREFIX "KIT_"`;
the resolutes spell the shared names `CTIL_N(name)` and their environment
variables `CTIL_ENV("FS_ROOT")` (`KIT_FS_ROOT`). A resolute compiled on its
own takes the same `-DCTIL_PREFIX=... -DCTIL_ENV_PREFIX=...` (or the
defaults). Names private to the generated file (`f_core__wrap_3`, `g_...`,
`s_...`) are static or struct tags and carry no prefix.

### Resolutes

A resolute is a directory `tools/ctil/resolute/<name>/` with `<name>.h`,
which declares (or defines inline) every host function it provides as
`CTIL_N(host_<name>)` (a leading `host-` is dropped), and C files with the
rest. The generated C includes `ctilrt.h` and each selected resolute's
header. `unix` provides the console, the guest memory (4 GiB mapped at
start-up), the trap handler and `main`, which calls the entry `kit_main`,
plus, in their own sections, the host interfaces of the machines'
firmware and loaders (`src/sys/ps3/lv2`, `src/sys/ps3/loader`). Nothing
else in ctil or its resolutes knows a machine.
