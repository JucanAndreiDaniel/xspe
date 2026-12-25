# src/os/orbis: the Orbis OS family (PS4, PS5)

Package `OS.ORBIS`. What the PlayStation 4 and the PlayStation 5 share:
their operating system (Orbis OS, a FreeBSD descendant) loads the same
SELF/ELF executables and PRX modules, binds imports by NID, and offers
the same kernel library (`libkernel`) to games. Both machines load this
area before their own (`XSPE_MACHINE_BASE os/orbis` in their
`machine.cmake`, src/files.cmake).

What differs between the two machines is a build-time constant in the
machine's `params.lisp` (`XSPE_ORBIS_PARAMS`: `src/sys/ps4/params.lisp`),
loaded right after `package.lisp`: the SELF magics it accepts (`*self-magics*`, a list fixed at build time: the PS4 has `4F 15 3D 1D`) and the version, and the
guest address layout. Nothing here tests the machine at run time
(docs/design.md, "Zero cost").

| File | What |
|---|---|
| `files.cmake`, `package.lisp` | the area, `OS.ORBIS` |
| `<machine>/params.lisp` | the machine's constants (not in this directory) |
| `nid.lisp` | NIDs (`orbis-nid`, SHA-1 of the name and a salt, as a 64-bit number), their eleven-character spelling, library and module ids, library name hashes |
| `self.lisp` | SELF (fake SELF: decrypted dumps) and ELF headers, where a program header's bytes are in the file |
| `module.lisp` | loading a module: segments (PT_LOAD, PT_SCE_RELRO), the dynamic section and dynamic library data copied after the image (the PS4's format) or read where the image has them (the PS5's: standard tags relative to the base, the `_1` library tags), TLS, process parameters, the module's import and export libraries |
| `link.lisp` | the export table (library hash + NID), relocations (x86-64 psABI types incl. TLS), imports bound to a loaded module (LLE), the HLE (`hle-resolve`), or an unknown import's thunk; late modules (`link-module`) |
| `cpu.lisp` | the x86 state, HLE thunks, calls into guest code, the main thread's stack and static TLS |
| `display.lisp` | the display: 16 scan-out buffers (address, VideoOut pixel format, tiling, size, pitch), the flip queue, vblanks every 1/60 s of the guest's clock, buffer labels at `+display-labels+`; how a buffer is laid out and shown is the machine's hook `display-show` (src/sys/ps4/display.lisp, src/sys/ps5/display.lisp) |
| `hle/` (its own area) | the HLE: `defhle`, the NID dispatch (`define-orbis-dispatch`), the libraries; detachable: the loader, the CPU, the memory map and the GPU call only its hooks (`hle-resolve`, `hle-call`, `hle-name`, `orbis-exit-thunk`), which do nothing without it |
| `hle/kernel.lisp` | libkernel: the kernel's memory range (one bump allocator in two parts for direct and flexible memory and the heap), the guest's clock (instructions at 1.6 GHz; the time-stamp and process time counters count them), files (`/app0` read-only; the save data mounts `/savedataN` and the user's `/data`, `ps4/data` below --fs-root, host directories written in place; a mount's directory opened to list, getdents's FreeBSD 9 records), `__tls_get_addr`, `sceKernelLoadStartModule` (once per module; the start runs as guest code, returning through `_kit_start_done`), `sceKernelDlsym` (`nid-of`, the NID of a name at run time) |
| `hle/posix.lisp` | libkernel's POSIX calls (open, read, write, mmap, rmdir, ftruncate, getdents, ioctl (ENOTTY), fcntl, _exit, cpuset_getaffinity (the six cores of a game), ... and their `_` system call wrappers: -1 and errno), the process's modules and parameters, debug exceptions |
| `hle/thread.lisp` | the threads: a deterministic scheduler on the one CPU (time slices, blocking calls made again when woken: `thread-block`, `thread-wake`), mutexes, condition variables, rwlocks, semaphores, event flags, TSD, once |
| `hle/libc.lisp` | the C library taking over the shipped `libc.prx`'s functions it defines: atexit and C++ guards, the heap (malloc, memalign, the mspaces, operator new), memory and string functions, formatted output |
| `hle/math.lisp` | `<math.h>`'s functions the game imports (libc.prx computes them on the x87 stack, not modelled): the exact ones with core's IEEE primitives, the transcendental ones the host's; a float parameter or result (`:f32`, `:f64` in its prototype) is in the xmm registers |
| `hle/libcs.lisp` | libc's bounds-checked `_s` functions (strtok_s, wcscpy_s, wcstombs_s, asctime_s, ctime_s) and their runtime-constraint handler (a guest handler called synchronously), localeconv (the console's lconv layout), mbstowcs (UTF-8), _Sinh, __udivti3; libSceAmpr's exports of the same NIDs are these |
| `hle/services.lisp` | the system services a game initializes: UserService (user 1, its login event), AppContent, CommonDialog, Sysmodule (a game's own system modules, `sce_module/libSceNpToolkit.prx`..., load as guest code), SystemService, Ime (a keyboard that types nothing), DiscMap (no bitmap), signals and exception handlers (none delivered), Pad (HOST-HID-SAMPLE, ORBIS-PAD), Move (none), Ajm (a context), Zlib (`lib:inflate` / `lib:deflate`) |
| `hle/audio.lisp` | libSceAudioOut (`sceAudioOutOpen`/`SetVolume`/`Output` pacing and host PCM submission via `aout-host-output`), AudioOut2, AudioIn, Audio3d, Ajm |
| `hle/net.lisp` | libkernel's BSD sockets (`__sys_socketex`, bind, listen, accept, connect, getsockname, sendto, recvfrom, poll; read, write and close of a socket): descriptors of kernel.lisp's table on the network state (src/lib/net.lisp, the run's `--net`, the console's loopback by default), FreeBSD's numbers and errno; a call that would block waits for a change of the state |
| `hle/videoout.lisp` | libSceVideoOut: the main port, buffers, flips, flip and vblank events, statuses (the PS5's version 2 buffers are src/sys/ps5/hle/videoout.lisp's) |
| `hle/npcom.lisp` | libSceNpCommon's C functions: NpId and online id comparisons, title ids, base64, hex, numbers, JSON/XML/URL escapes, UTF-8 counting, JIDs, the mutexes, conds, event flags and semaphores over thread.lisp's, the language codes, sce::np::Time and its comparisons ([ANYPS5]) |
| `hle/npcomx.lisp` | libSceNpCommon's allocators and heaps (the C library's heap), sce::np::Object's new and delete, and its classes: Mutex, Cond, Semaphore, EventFlag, NpTitleId, NpTitleSecret, NpCommId, RefObject, the memory streams, StreamReader/Writer, RingBuf(Memory) (vtables of thunks; a game's allocator or stream guest-called) |
| `hle/npmgr.lisp` | libSceNpManager past np.lisp: its value classes (User, NpId, NpOnlineId, NpTitleToken, NpAccessToken, NpTicket), the internal (Int) getters, IdMapper, Push and Push2, in-game messages, ASM, game presence, signed out ([ANYPS5]) |
| `hle/ces.lisp` | libSceCesCs: Windows-1252 and Shift_JIS's single bytes to and from UTF-8 (profiles, contexts, the codes of [ANYPS5]); Shift_JIS's double bytes refused (no JIS X 0208 table yet) |
| `hle/savedata.lisp` | save data: a directory `ps4/savedata/1/<title id>/<dirName>` below --fs-root mounted at `/savedataN`; the search; the save data dialog, answered at once |
| `hle/font.lisp` | libSceFont and libSceFreeType: memory, libraries, renderers, fonts (their scale and effects), glyphs, text sources, strings and their characters, writing and writing lines, as [KYTYPS5], plus FreeType version and 16.16 fixed-point multiply (`FT_MulFix`); no rasterizer (face loading and glyph rendering remain `defhle-todo`, glyph images and outlines refused) |
| `hle/usbd.lisp` | libSceUsbd with no USB device attached: an empty device list, transfers filled as libusb fills them, events that never come ([KYTYPS5], [ANYPS5]) |
| `hle/devsvc.lisp` | libSceBluetoothHid, the device service (libSceMbus), the input method's keyboard type and libSceKeyboard, with no device attached ([KYTYPS5], [ANYPS5]) |
| `hle/playgo.lisp` | libScePlayGo: the game fully installed, no chunk table read (Open answers NOT_STARTED) ([KYTYPS5]) |
| `hle/gesture.lisp` | libSceSystemGesture: the touch pad opens, recognizers find no gesture ([KYTYPS5], [ANYPS5]) |
| `hle/razor.lisp` | libSceRazorCpu, the profiler's CPU markers with no capture: markers, tags and signals accepted (0), the initialisation, the data-tag storage, a capture that cannot start ([KYTYPS5], [ANYPS5]) |
| `hle/imgcod.lisp` | JpegDec, JpegEnc, PngDec, PngEnc: headers read as data, PNG decoded by src/lib/png.lisp and written with src/lib/deflate.lisp, JPEG decoded by the media host; no JPEG encoder (refused) |
| `hle/tts.lisp` | TextToSpeech: no speech server (each call checks its id and refuses) |
| `hle/vdecsw.lisp` | libSceVdecsw: compute queues and AVC decoders made and fed, no picture (DECODE_PENDING) |
| `hle/voice.lisp` | libSceVoice: 128 ports made, connected, muted and paused; no microphone, nothing read |
| `hle/ult.lisp` | libSceUlt: ulthreads (threads of the scheduler, joined for their status), its mutexes, condition variables, semaphores, reader-writer locks, waiting-queue and queue-data pools and queues (the data in the pool's work area), the info calls; the objects kept by address in a table of 1024 |
| `hle/fios2.lisp` | libSceFios2: ops (each run as it is given, its answer kept until deleted; the Sync calls make one and delete it), file handles over the kernel's descriptors, directory handles listing the host directory, path queries and operations, the op attributes, dates and path normalizing; overlays (`sceFiosResolve`) log and refuse (`+fios-unimplemented+`), and archives / I/O filters remain `defhle-todo` |
| `boot.lisp` | a game: `eboot.bin`, then `sce_module/libc.prx` and `libSceFios2.prx` when shipped, linked; the HLE's state made fresh first (`hle-boot`: the network's) |

## Writing an HLE function

Each library function is one top-level form, its prototype in the grammar of hooks that the
platforms share (src/core/hook.lisp), then its body:

```lisp
(defhle "libc" "strlen" :ret :usize :args ((s :addr)) (c-strlen s))
(defhle "libc" "sqrtf" :ret :f32 :args ((x :f32)) (fsqrt :f32 :rne x))
(defhle-named "libkernel" "#O9beG7biDAs" "__pthread_cxa_finalize" :ret :void :args ((a :addr)) 0)
(defhle-todo "libSceFoo" "sceFooInit" :ret :i32 :args () "sceFooTerm")
```

- `:ret` and each argument's type are formal types: `:void` (a result), `:bool`, `:u8` `:i8` `:u16` `:i16`
  `:u32` `:i32` `:u64` `:i64`, `:usize` `:isize` (size_t, ssize_t), `:addr` (any pointer, a reference, a
  struct passed by its address, a function pointer), `:f32` `:f64`. Take them from the function's C
  prototype (AnyPS5's `core/libs/prx/*/include/Api.hpp` declarations, KytyPS5's definitions:
  docs/refs.md [ANYPS5-SIGS], [KYTYPS5]); a struct by value has no type yet.
- The ABI is System V x86-64 (`:sysv-x86-64`): integers in RDI RSI RDX RCX R8 R9, floats in XMM0-XMM7, the rest
  on the stack (read only when the body names the argument). In the body an integer argument is a u64: a
  uN zero-extended, an iN sign-extended to 64 bits (compare a negative one with `(wrap 64 -1)` or read
  it with `(sext 32 x)`), a bool 0 or 1; a float is its bits. The body's value is the result: RAX for
  integers and `:void`, XMM0 for floats.
- `:variadic 1` for a function that takes `...`; the body reads the rest with `hle-arg` / `stack-arg`.
- The defaults are the platform's and are not written: `:via :import` (the NID thunks; `:via :none`
  declares a function and installs nothing), `:install :thunk`, `:effects :any` (pessimistic: the call may
  read and write any guest memory).
- `defhle-todo` names functions with no behaviour yet (logged once, 0); a name may carry its prototype.
- One form per function, its name and prototype literal: `tools/ipclist/ipclist.py --hle` reads them
  without Lisp, and the test `orbis_hookdecl` reads every file with ctil and compares (a malformed
  prototype fails there, at its file and line, in about a minute and a half, no kit).
- The older `(defhle LIB NAME (PARAMS) BODY...)` still works (every parameter a u64 in the integer
  registers) for the macros that make defhle forms; write new functions in the typed form.

## The loader

`(orbis-load-game path len)` reads a game's directory in place (the
files are read whole into lib's staging area, one at a time; nothing is
copied to disk). It loads the executable as module 0 at its own
addresses or at `+module-base+`, then the modules the kernel loads before
the executable runs, links them, and says what it found:

```
orbis: module 0 eboot.bin at 00400000-0176C000 entry 004000A0 type FE10 tls 18
orbis: module 1 libc.prx at 01800000-01920000 entry 01800000 type FE18 tls 490
orbis: module 2 libSceFios2.prx at 01A00000-01B94000 entry 01A00000 type FE18 tls 40
orbis: 3 modules, 2632 exports; imports: 2722 from modules, 0 HLE, 614 unknown (543 functions)
```

**LLE or HLE.** The modules a game ships (`sce_module/*.prx`: its libc,
Fios2, ...; Unity's `Media/Modules/*.prx`) are part of the game and run
as guest code (LLE), as the console runs them; the system's modules
(libkernel, libSceVideoOut, libSceGnmDriver, ...) are not in a game, and
are HLE by NID. An import is bound to a loaded module's export first, so
a shipped module always wins over an HLE function of the same NID.
Reasons: the shipped modules are the game's own code (its libc is the
one it was built against, with its own allocator and stdio), they are
present wherever the game is, and they need nothing but the kernel's
HLE below them; HLE'ing them would replace game code with ours. The
system's modules are firmware, which no game carries and the kit never
reads (docs/design.md, "Firmware"). One exception, by decision: in hle mode
the HLE's C library (`hle/libc.lisp`) takes over only the essential exports
of the shipped `libc.prx` (`hle-patch-module` gated by `*libc-patch-nids*`:
shared heap/mspace/new/delete allocators, C++ runtime guards/exit, console
I/O/time, base inline memory/string ops, and base x87 math), so the game's
calls and `libc.prx`'s own reach the same heap. All other `libc` / `libcs`
helpers are fallback-only (used only when no loaded guest module exports
the symbol), and the rest of `libc.prx` (stdio over the kernel's files, the
conversions, setjmp, math, `rand`/`strtok`, Dinkumware's C++ library, whose
objects the game's inline code lays out) runs as guest code. In lle mode
every shipped module loads as it is.

Modules start with their DT_INIT, or with none their entry
(`libSceFios2.prx` has none; shadPS4's `Module::Start` then calls the
image's base, where the entry is).

**Late modules.** A module loaded while the game runs is linked with
`link-module`: its exports, its relocations, and the imports of the
modules already loaded that it now provides (those still bound to an
unknown thunk are bound again).

## Sources

* shadPS4 [SHADPS4] (GPL-2.0-or-later): a reference for facts and
  behaviour only (the SELF and ELF structures of
  `src/core/loader/elf.h`, the module loading of `src/core/module.cpp`
  and `src/core/linker.cpp`); no code is translated from it.
* KytyPS5 [KYTYPS5] (GPL-2.0-only): facts only, the PS5's format of the
  dynamic section (`src/loader/elf.h`, `src/loader/runtimeLinker.cpp`);
  no code is translated from it.
