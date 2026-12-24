<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/os/android: Android OS and bionic HLE layer

ISA-parametric Android OS, Linux `asm-generic/unistd.h` syscall HLE, AOSP bionic TLS/libc/liblog
HLE, ELF64 `ET_EXEC`/`ET_DYN` dynamic loader, and display surface scan-out layer, following the
[src/os/README.md](../README.md) contract.

## Scope

- **Shapes of the tables:** `define-tables` (typed arrays of one size and element type) and
  `define-ids` (IDs that the layer chooses, in sequence) in `mem.lisp`; `define-name-lookup` (a hook
  ID by the guest's symbol name) in `svc.lisp`. Values that a specification gives stay written out.
- **Package:** `:os.android` (`(:use :cl :core :lib)` — no guest CPU ISA or host GPU/CPU backend
  dependency).
- **Memory & bionic TLS (`mem.lisp`):** 39-bit wide guest virtual address space
  (`host-wmem-reserve`), AOSP bionic TLS slot layout (`TLS_SLOT_SELF`, `TLS_SLOT_THREAD_ID`,
  `TLS_SLOT_ERRNO`, `TLS_SLOT_BIONIC_TLS`, `TLS_SLOT_DTV`, `TLS_SLOT_STACK_GUARD`), `sys_brk`
  heap, bionic `malloc`/`calloc`/`free` heap, and anonymous `mmap`/`munmap` arena.
- **Display surface (`present.lisp`):** Linear `RGBA8888` and `RGB565` surface scan-out, frame
  hashing (`android-frame-hash`), and `android-show` presenter hook.
- **Linux syscall & bionic HLE core (`svc.lisp`):**
  - `android-linux-syscall` dispatches Linux `asm-generic/unistd.h` syscalls (`openat`, `close`,
    `read`, `write`, `writev`, `exit`, `exit_group`, `set_tid_address`, `futex`, `nanosleep`,
    `clock_gettime`, `sched_yield`, `uname`, `getpid`/`getppid`/`getuid`..`getegid`/`gettid`,
    `brk`, `munmap`, `mmap`, `mprotect`, `getrandom`).
  - `android-bionic-call` dispatches bionic HLE hooks (`__android_log_print`, `__android_log_write`,
    `malloc`, `calloc`, `free`, `memcpy`, `memmove`, `memset`, `strlen`, `puts`, `exit`, `_exit`,
    `abort`, `__errno`, `__cxa_atexit`, `android_present_frame`), with FNV-1a symbol binding
    (`bionic-lookup-name`) and thunk slot addressing (`bionic-thunk-addr`).
- **ELF64 / `ET_DYN` dynamic loader (`loader.lisp`):** Maps `PT_LOAD` segments, zeroes BSS, parses
  `PT_DYNAMIC` (`DT_STRTAB`, `DT_SYMTAB`, `DT_RELA`, `DT_JMPREL`, `DT_INIT`), applies relocations,
  and binds undefined external symbols to bionic HLE thunk addresses.
- **DEX (`dex.lisp`):** reads a program's `classes.dex` ([DEXFMT]) into tables of classes and methods, found
  by the hash of their names, and runs the 32-bit integer, move and branch instructions of [DEX039]
  for JNI's `Call*IntMethod`. What it cannot run it refuses by name and stops the machine: any other
  instruction, a division by 0 (nothing can be thrown yet), more than 64 registers, 3 argument
  words or 65536 instructions, a long, float or double in the descriptor, a method with no
  bytecode. A malformed file, or one past the tables (65536 classes and methods), is not loaded.
- **Java classes (`java/`):** ScarletNX's Android framework ([SCARLETNX-ANDROID]: its `android.*`,
  `org.*` and `snx.*`, 1044 Java files) translated by `tools/dexpar`, one file a
  top-level library (`snx.lisp`, `org-apache.lisp`, ...), `android.*` one file a second package
  (`android-app.lisp`, `android-view.lisp`, ...). Each class is one `java-class` form
  (`defjava.lisp`): its fields and methods by name and DEX descriptor, a method's body in the Dalvik
  instructions its compiled form has ([DEX039]: `dex-iget`, `dex-invoke-virtual`,
  `dex-check-cast`, `dex-invoke-custom` for a lambda made a synthetic method,
  `dex-invoke-polymorphic` with the method's descriptor and then the call's own), over DEX values (a
  reference's 0 is null, a boolean is 0 or 1, a float is its bits). What javac or d8 makes several
  instructions of is one `java-*` macro: `java-new`, `java-string`, `java-array`, `java-field` and
  `java-set-field` (a field of this), `java-instance`, `java-loop`, `java-for-each`, `java-return`;
  `:self` is the class's own descriptor. A repeated shape is said once: a file's imported classes are
  in its `java-imports` form and are `~Name;` in descriptors; a member can be `:get`, `:set`,
  `:super-init`, `:delegate`, `:delegate-i`, `:stub`, `:const`, `:consts`, `:sconsts`, `:fields`,
  `:enums`, `:enum-methods`, `:bridge` or `:bridge-i`; and `java-self`, `java-static`, `java-sget` and `java-sput` take the
  signature or type of a member from the class (`java-field` too). A `java-class` expands to a `defjava-class`,
  `defjava-field`s, `defjava`s and `defjava-todo`s (`dex.lisp`); the last are stubs for the hooks:
  the native methods, and those the framework only calls (the JDK's). No kit loads these files yet:
  the test `android_java_read` reads them, `android_java_load` registers their classes,
  `android_java_short` compares short forms with their long ones, `android_java_run` runs a few of
  their methods, and `android_dexpar` runs `tools/dexpar` on sources the test writes.
- **The generator (`tools/dexpar`)** is Lisp that ctil runs: it parses Java (`lex.lisp`, `parse.lisp`),
  attributes each name and type as a compiler does (`enter.lisp`, `attr.lisp`, [JLS21]), lowers each body
  (`lower.lisp`), adds the same bridge methods as javac (`bridge.lisp`) and writes the short forms
  (`emit.lisp`). It needs no JDK: the declarations of the Java SE
  API that the sources use are in `jdk.lisp` (compared with javac's own for Java SE 21; a wrong one added
  later, or an overload left out, is not noticed, see its head). It takes for granted that the sources
  compile: an ill-typed one is translated without a word. A class or a member's name that is not there, or
  a construct that it does not parse, is refused by name. A call that it cannot translate becomes a
  `dex-todo` and is counted. The files of `java/` are written again by it, never by hand, from
  `SRC` = ScarletNX's `src/android/framework` and `LIST`, a file with one `.java` path under `SRC` a line.
  Before a source is added or changed, read #4540: a member that `jdk.lisp` lacks is not always refused.

  ```sh
  D=$PWD/tools/dexpar
  build/tools/ctil/ctil --set src=SRC --set files=LIST --set out=$PWD/src/os/android/java \
    --set "source=ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID]" \
    --eval $D/{package,lex,parse,types,enter,jdk,attr,emit,bridge,lower,main,run}.lisp
  ```

  `--set form=long` writes each method without the shapes and `--set keep=1` says every refusal of a run.
  `same.lisp` compares two outputs form for form and `shapes.lisp` counts the shapes that an output says
  again; the head of each gives its command.

## Supported guest ISAs and composition interface

Boards under `src/sys/android/<board>/` (such as
[src/sys/android/arm64](../../sys/android/arm64/README.md)) compose declaratively via
`machine.cmake`:

```cmake
set(XSPE_MACHINE_OS android)
```

Each board provides its guest CPU/ISA wiring by overriding these `notinline` hooks and ELF
parameters exported by `:os.android`:

| Hook / Parameter | Default in `src/os/android` | Board responsibility |
|---|---|---|
| `android-clock-usec`, `android-sleep-cycles` | `0`, no-op | Virtual elapsed microseconds and sleep cycle advance from the board's CPU clock |
| `android-write-uname-machine` | `"generic"` | Write guest architecture string into `struct utsname.machine` |
| `bionic-install-thunks` | no-op | Emit guest ISA trap+return thunk words at `(bionic-thunk-addr id)` |
| `android-show` | no-op | Presenter hook (`define-picture-show` in board `show.lisp`) |
| `*android-elf-machine*`, `*android-reloc-*` | AArch64 (`EM_AARCH64`, `R_AARCH64_*`) | Guest `e_machine` and relocation type IDs for `load-elf64` |

## References

Cited in [docs/refs.md](../../../docs/refs.md#android-arm64-hle-srcosandroid-srcsysandroidarm64)
(`[BIONIC-TLS]`, `[LINUX-A64-ABI]`, `[AAELF64]`, `[AAPCS64]`).
