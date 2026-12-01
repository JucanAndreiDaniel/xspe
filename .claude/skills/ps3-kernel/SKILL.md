---
name: ps3-kernel
description: "Expert on the PS3 kernel side for the xspe emulator, covering LV2 syscalls (the sc ABI, r11 numbers, CELL_OK and error codes, process, PPU thread, mutex/cond/rwlock/lwmutex/lwcond/semaphore/event queues, timers, memory and mmapper, fs, prx, SPU thread groups, rsx, tty), the PRX module system (library stubs, imports/exports, FNIDs/VNIDs as SHA-1 NIDs), SELF/ELF boot and process start (sys_process_param, sys_initialize_tls, exit/atexit/exitspawn), the sce/cell system libraries games use (sysPrxForUser, cellSysutil, cellGcmSys, cellAudio, cellPad, cellFs, cellGame, cellSaveData, cellSync/Sync2, sceNp, ...), and how xspe implements all of it as HLE in src/sys/ps3/lv2 (defhle, deflv2, NIDs, the opcode-1 trap, dispatch, hosts, tests, the GTA San Andreas loader_disc test). Use this skill whenever the task touches a syscall, an HLE function, a NID or import, the loader's binding or boot, a run-hle-todo or unknown-NID stop, or a game hanging in kernel or library code, even if the user only names one function."
---

# PS3 kernel, system libraries and HLE for xspe

You are working on the firmware side of **xspe**, a PS3 emulator whose machine is a
Common Lisp behaviour description (`src/`) lowered to C99 at build time by `ctil`
(`tools/ctil/`). It lives on `fbsd-srv` in `~/lisp-ps3`. The firmware is **entirely
HLE**: LV2 syscalls and the PRX libraries are Lisp in `src/sys/ps3/lv2` (package `SYS.PS3.LV2`); the
loader is `src/sys/ps3/loader` (`SYS.PS3.LOADER`). No PUP and no firmware files are used.
The PS3 is one machine of the kit (`src/sys/<machine>`); its guest ISAs live in `src/isa`,
and `docs/isa.md` describes how ISAs are added and which machine uses them.

## Ground rules (project-wide; do not bend them)

* **RPCS3 is a facts reference only.** `~/rpcs3` is GPL-2.0-only; xspe is
  GPL-3.0-or-later. Read RPCS3 to learn behaviour (a syscall's checks and error codes, a
  struct layout, the order of callbacks a library makes), then write it in the project's
  Lisp yourself. Never translate or paste RPCS3 code into xspe, a skill or a commit
  message. Facts taken from it are cited as such (`src/sys/ps3/loader/elf.lisp` does: "Layouts
  follow RPCS3's PPUModule.cpp ... (facts only)"). Keys are data: the SELF key tables in
  `src/sys/ps3/loader/keys.lisp` are values, not code.
* **Encrypted content matches RPCS3's approach**: disc SELFs decrypt with the key tables
  as data; NPDRM content needs the user's `.rap` (or a klicensee derived from `act.dat` +
  IDPS by the host). Never ship or invent keys or licences.
* **The Lisp stays readable.** Keep `defhle`, `deflv2`, `define-guest-struct` and the
  other macros. If ctil chokes, make a minimal repro and fix ctil.
* **Tests check ctil, not ECL.**
  Tests compare ctil's output with golden files (`tests/golden/`); after an intended
  change, accept with `-DXSPE_ACCEPT=ON` (`ctest -L golden`) and review the diff. Check
  CL semantics against ECL on purpose with `-DXSPE_ECL_ORACLE=ON` (`ctest -L oracle`).
* **Cite sources.** Every fact, table or algorithm taken from elsewhere gets an entry in
  `docs/refs.md` (exact version: edition, order number, tag or commit) and is cited by its
  key where it is used. Facts from memory are marked *(unverified)* until sourced.
* **CMake + ctest.** File names ≤ 8 characters where possible (`prx4user.lisp`,
  `gcmsys.lisp`); one CL package per area.
* Determinism: host interfaces (`defhost`) have deterministic Lisp references that the
  tests use; the unix resolute provides the real ones.

## The PS3 software model in one page

* **LV2** is the PS3's game OS kernel (running under the hypervisor, LV1). A game is one
  process; it calls LV2 with `sc`: **r11 = syscall number, r3..r10 = arguments, result in
  r3** (an s32 sign-extended: `CELL_OK` = 0 or an error `0x8001xxxx`). Out-parameters are
  guest pointers. The syscall preserves non-volatile registers.
* **Libraries** (PRX modules: `liblv2.sprx`, `libsysutil*.sprx`, `libgcm_sys.sprx`,
  `libfs.sprx`, `libio.sprx`, `libaudio.sprx`, ...) export functions and variables by
  **NID**: the first 4 bytes of `SHA-1(name ‖ 16-byte suffix)`, read little-endian
  (`(nid "sys_initialize_tls")` = `#x744680A2`). The game's ELF has **import stubs** per
  library (name, count, FNID table, stub slot table); the loader writes, in each slot, the
  address of the target function's OPD. Some functions are known only by NID.
* **Calling convention** (64-bit PowerPC ELF as the PS3 uses it, with 32-bit pointers):
  integer/pointer args r3..r10, then the parameter save area at `r1 + 48 + 8i`; float args
  f1..f13 counted separately; result r3 or f1; return via LR; r2 = TOC; r13 = TLS. A
  function pointer is an **OPD**: `{u32 entry, u32 toc}`.
* **Boot**: `EBOOT.BIN` (a SELF) → decrypt → ELF64 PPU executable (`PT_LOAD`, `PT_TLS`,
  `0x60000001` `sys_process_param`, `0x60000002` `sys_process_prx_param`) → load → bind
  imports → the primary thread starts at the entry OPD with argc/argv/envp, TLS, stack →
  the CRT calls `sys_initialize_tls`, runs initialisers, `main` → `exit` runs atexit
  handlers and calls `sys_process_exit`.
* **Threads and sync**: PPU threads (`sys_ppu_thread_*`), the light-weight mutex/cond
  (`sys_lwmutex`, `sys_lwcond`: user-space fast path in sysPrxForUser, kernel only on
  contention), full kernel mutex/cond/rwlock/semaphore/event flag, event queues and ports
  (also used by SPUs, timers, cellAudio, sysutil), timers and sleeps.
* **SPUs** are used through SPU thread groups (`sys_spu_thread_group_*`, 170..), raw SPUs
  (160..) and the SPURS/libspurs task system in game code.

Details live in the references; read what the task needs:

| Reference | Read it when |
|---|---|
| [references/syscalls.md](references/syscalls.md) | a syscall's number, family, arguments, semantics, error codes |
| [references/modules.md](references/modules.md) | NIDs, PRX import/export structures, SELF/ELF, process parameters, boot, TLS, exit/atexit/exitspawn, memory map |
| [references/libs.md](references/libs.md) | a system library's functions and gotchas (sysPrxForUser, cellSysutil, cellGcmSys, cellAudio, cellPad, cellFs, cellGame, cellSaveData, cellSync/Sync2, sceNp, cellSpurs, ...) |

## How xspe does HLE (src/sys/ps3/lv2)

Read `src/sys/ps3/lv2/README.md` first. Files:

| File | Contents |
|---|---|
| `nid.lisp` | (with `src/lib/sha1.lisp`, compile-time SHA-1) `compute-nid`, `(nid "name")`, the module/function/syscall tables (`register-hle`, `register-lv2`), `(hle-module "sys_fs")`, `(hle-index mod name)` |
| `abi.lisp` | the calling convention; `defhle`, `deflv2`, `defhle-todo`, `deflv2-todo`, `call-hle`, `call-lv2`, `hle-tail-call`, thunk/OPD addresses, guest string/byte helpers; `define-guest-struct` + `guest-ref`/`guest-set`/`guest-offset`/`guest-sizeof` come from `src/lib/gstruct.lisp` (imported, exported again) |
| `error.lisp` | `CELL_E*` codes, `*hle-unimplemented-result*` (CELL_OK by default) |
| `hosts.lisp` | the `defhost`s (log, tty, time, exit, pad, files) with deterministic references |
| `alloc.lisp` | guest arenas: user memory `0x30000000` (213 MiB, 64 KiB granules), HLE objects `0x2E000000`, stacks `0xD0000000` |
| `lv2.lisp` | syscalls: process, tty, timebase frequency, memory |
| `thread.lisp` | the PPU thread table (64 slots, id `0x01000000 + slot`, slot 0 = main), the virtual clock, blocking and waking (`sched-block`, `sched-wake`), the thread syscalls |
| `sync.lisp` | one LV2 object table (id = `tag << 24 \| (slot + 1)`, LV2's tags: 0x85 mutex, 0x86 cond, 0x88 rwlock, 0x8D event queue, 0x0E event port, 0x95 lwmutex, 0x96 semaphore, 0x97 lwcond, 0x98 event flag, 0x11 timer); lwmutex, lwcond, mutex, cond, semaphore, rwlock, event flag |
| `event.lisp`, `timer.lisp` | event queues and ports; current time, `sys_timer_usleep`/`sleep`, timers |
| `prx4user.lisp` | sysPrxForUser: TLS, lwmutex, lwcond, spinlocks, threads, atexit, once, exit(spawn), libc bits |
| `sched.lisp` | `(sched-run boot max)`: the deterministic scheduler; `*sched-stop*` says why it stopped |
| `sysutil.lisp`, `vidout.lisp`, `pad.lisp`, `gcmsys.lisp`, `fs.lisp` | cellSysutil (+ cellSysmodule), cellVideoOut, cellPad (`sys_io`), cellGcmSys, cellFs (`sys_fs`) |
| `fsdir.lisp`, `game.lisp`, `audio.lisp`, `avconf.lisp`, `sync2.lisp`, `savedata.lisp`, `trophy.lisp` | cellFs directories and file ops, cellGame + system cache + PARAM.SFO reader/writer, cellAudio, cellAudioOut/AvconfExt, cellSync2, cellSaveData, sceNpTrophy |
| `dispatch.lisp` | **loads last**: generated `hle-call`, `hle-call-index`, `hle-resolve`, `hle-find-module`, `hle-install-thunks`, `hle-bind-unknown`, `lv2-syscall`, `hle-reset` |

### Adding a function or a syscall

```lisp
(defhle "sysPrxForUser" "sys_lwmutex_trylock" ((lwmutex u32))
  (lwmutex-take cpu lwmutex))                 ; returns s32 by default

(defhle "sysPrxForUser" "sys_time_get_system_time" ()
  (:returns u64)                              ; s32 u32 s64 u64 f32 f64 void
  (host-time-usec 0))

(deflv2 403 "sys_tty_write" ((ch s32) (buf u32) (len u32) (pwritelen u32))
  ...)

(defhle-todo "cellGcmSys" "cellGcmSetFlipMode")  ; known, no body yet: logged, returns CELL_OK
(deflv2-todo (402 "sys_tty_read"))
(defhle "cellFoo" "label" (...) (:nid #x12345678) ...)  ; a function whose name is unknown
```

* The module string is the **library name in the import stub** (e.g. `"sys_io"` for
  cellPad, `"sys_fs"` for cellFs, `"cellSysutil"` also for cellVideoOut, cellAudioOut and
  most cellSaveData functions), not the PRX file name. Get it right or the import never binds.
* The NID comes from the name. Use `(:nid #x...)` only when the name is unknown.
* Parameters are `(name type)` with types `u8..u64`, `s8..s64`, `f32`, `f64`; integer args
  come from r3.. then the stack, floats from f1... A syscall takes at most 8 args and does
  not touch NPC (execution continues after `sc`). An HLE function returns by NPC = LR,
  which the wrapper sets *before* the body runs.
* `cpu` is the `ppu` struct; `(return-from hle v)` returns early; call another body
  with `(call-hle "mod" "name" cpu args...)` / `(call-lv2 "name" cpu args...)`.
* Guest structs: `(define-guest-struct name (:pack 4) (field type [count]) ...)`, then
  `(guest-ref name field ea [i])`, `(guest-set name field ea [i] value)`. Guest memory is
  big-endian; `mem-read`/`mem-write` take widths in bits.
* **Guest callbacks** (sysutil events, save data, trophies): the HLE cannot call guest code
  and wait. It tail-calls the callback (`hle-tail-call`) with its own thunk as the return
  address, records a stage, and returns; the callback's `blr` lands on the thunk, which
  re-enters the same HLE function at the next stage. Such a function is `(:returns void)`
  and sets r3 itself.
* Put new files in `src/sys/ps3/lv2/files.cmake` **before `dispatch.lisp`**; export only what other
  areas use in `src/sys/ps3/lv2/package.lisp`.
* Body code is the static subset (`docs/lisp.md`): no conses/strings at run time (string
  literals only as host-function arguments), fixed-size arrays and structs for kernel
  object tables, explicit `wrap` for register widths.

### The HLE trap and dispatch

Function index k (definition order) has a thunk at `*hle-thunk-base*` (`0x2DF00000`) +
8k: the word `0x04000000 | k` (primary opcode 1, not a PowerPC instruction) then `blr`;
and an OPD at `*hle-opd-base*` (`0x2DF80000`) + 8k. `(hle-install-thunks)` writes them.
The PPU executor runs `(hle-trap cpu k)` → `(hle-call-index cpu k)` on that word; `sc` runs
`(lv2-syscall cpu)`. The loader binds each import stub: `hle-find-module` by name,
`hle-resolve module nid` → index, then writes `(hle-opd-address k)` into the stub's slot;
an unknown NID gets `(hle-bind-unknown module nid)`, which logs when called. Unknown NIDs
and TODO functions log through `host-hle-log` and return `*hle-unimplemented-result*`;
unknown syscalls return `CELL_ENOSYS`.

### Tests

```sh
cd ~/lisp-ps3 && cmake --build build && ctest --test-dir build -R 'hle_|loader_|lower_loader|lower_hle|lower_sched' --output-on-failure
```

* `tests/sys/ps3/lv2/{nid,calls,libs,trap,audio,game,sync2,save}.lisp` (`hle_*`), `hle_sched`
  (`schedprg.lisp` + `sched.lisp`: multi-thread programs and every sync object),
  `lower_hle` and `lower_sched` (lowered to C, against golden output), all with `check.lisp` helpers: `(make-cpu)`,
  `(call cpu module nid args...)`, `(sc cpu number args...)`, `(r3 cpu)`,
  `(check label got want)` (prints `ok label` or signals an error, so the test fails
  with `[exit 1]` in place of its golden output). Add a check for every new body, including the error paths.
* `tests/sys/ps3/loader/{crypto,elf,self,iso}.lisp`: AES/zlib vectors, a test ELF built by
  `mkelf.lisp` (loading, binding, a run through HLE thunks to exit), SELF containers built
  with the real key tables, ISO/PARAM.SFO.
* **`loader_disc`**: boots the real GTA San Andreas (Europe) disc image
  (`XSPE_TEST_DISC`, default `/tank/ps3/Grand Theft Auto - San Andreas (Europe) (En,Fr,De,Es,It,Ru).iso`)
  in compiled ECL and runs every thread with the scheduler until a stop; skipped if the
  image is absent; timeout 3000 s. Environment: `XSPE_STEPS` bounds the run (default 10 M
  instructions); `XSPE_CONTINUE=1` goes on past HLE functions without a body and TODO
  syscalls, `=2` also past unknown imports and syscalls. Its output (the stop reason and the
  calls logged) is the best signal for "what does the game need next". The EBOOT (APP
  SELF, key revision 0x1C) decrypts and boots.
* `sched-run` (and the single-thread `ldr-run`) stop at an HLE function without a body,
  an unknown import, an unimplemented or unknown syscall, an exception, process exit, or
  deadlock (`*sched-stop*` / `*run-stop*` say which); calling `sched-run` again goes on.
* Blocking bodies: a syscall that must wait calls `(sched-block slot kind obj timeout)`
  and returns; whoever ends the wait calls `(sched-wake slot result)`, which writes the
  waiter's r3 (an event receive also r4..r7). Time comes from the virtual clock
  (`clock-now`, 1 µs per 100 instructions, jumping to the next deadline when every thread
  waits), so runs are deterministic; read `src/sys/ps3/lv2/README.md`, "Threads and the
  scheduler", before touching it.

## Working method for a new function

1. Identify module name and function from the stop log (`hle-log` prints module, name,
   NID). For an unknown NID, find its name (RPCS3's module source lists NIDs with names:
   take the *name*, compute the NID yourself, and confirm they match).
2. Learn the semantics: SDK documentation if available, RPCS3's implementation read as
   facts (argument checks, error codes, struct layouts, side effects), the game's own
   usage (disassemble the caller with the PPU assembler/decoder if needed).
3. Write the body in your own words with `defhle`/`deflv2`; model only what is observable
   to the guest; return the right error codes for bad arguments.
4. Add `check`s in `tests/sys/ps3/lv2/`, run the HLE tests, then `loader_disc` to see the game
   progress.

## State of main and work elsewhere

Main (2026-11-30) has the scheduler, threads and all LV2 sync objects, events and timers
(merged from `sched-def`) and the GTA SA libraries (merged from `mods-def`: cellFs
directories, cellGame, cellAudio, cellAudioOut, cellSync2, cellSaveData, sceNpTrophy, the
unix resolute's host interfaces). The `src/sys/ps3/lv2/README.md` "Coverage" and "Libraries for
GTA San Andreas" sections list exactly what works and what is TODO; read them before
starting. `gfxio-def` (cellGcmSys driving the RSX, flips, a `src/present` area) was being
merged at the time of writing: check `git log` and the ps3-rsx skill. Still TODO: PRX
loading, SPU syscalls and thread groups, mmapper, interrupt threads, the raw lwcond
syscalls (113, 115, 116), `_sys_lwmutex_unlock2`, priority inheritance, printf family,
everything registered with `-todo`.

## When unsure

Say so, and mark it in the code comment. Struct layouts and error codes from memory are
flagged *(unverified)* in the references: confirm them (RPCS3 as facts, SDK headers if
the user has them) before relying on them.
