<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/horizon/nn: the nn hooks

Package `SYS.HORIZON.NN`. A hook takes a function that a program's module
exports (nn::os's locks, the C library's, the allocators') at its entry,
and does what the function does, on the guest's own data. The
declarations are ScarletNX's `src/nx/nn/hooks.hook` ([SCARLETNX]):
`tools/hookgen` writes them as Lisp forms into `gen/hooks.lisp`, which is
committed (the target `horizon_hook_gen`, the test `horizon_hook_regen`).
The bodies are `defhook` forms here. The area loads inside the kernel's
(src/sys/horizon/kernel/files.cmake), after IPC and before `boot.lisp`,
whose `horizon-boot` installs the hooks.

| File | What |
|---|---|
| `package.lisp` | `SYS.HORIZON.NN` |
| `hook.lisp` | the forms (`defhook-family`, `defhook-struct`, `defhook-decl`, `defhook`), the sites and the threads in a hook, a body's helpers: `hook-tag`, `hook-block`, `hook-block-resume`, `hook-original` |
| `gen/hooks.lisp` | the declarations, from tools/hookgen: do not edit |
| `core.lisp` | os_core: GetCurrentCoreNumber, the thread's core |
| `os.lisp` | os_sync: SleepThread and the yields, InternalCriticalSection and InternalConditionVariable, SdkMutexType, SdkRecursiveMutexType, SdkConditionVariableType: the SDK's words with the kernel's waits (svcArbitrateLock's and Unlock's, svcWaitProcessWideKeyAtomic's, svcSignalProcessWideKey's) |
| `light.lisp` | os_light: LightEvent (both layouts), LightSemaphore, LightMessageQueue: their waiter words with the kernel's address arbiter |
| `alloc.lisp` | alloc: malloc, calloc, realloc, free, aligned_alloc, memalign, posix_memalign, strdup, strndup, every operator delete, and the SDK heap's GetSizeOf, Free, FreeWithSize, Realloc and Shrink for a block of malloc's: a block of a power of two, with a header, in the window `+alloc-lo+` to `+alloc-hi+` (params.lisp). A pointer from outside the window, or with no live header, goes to the function's own code; a second free is refused and counted |
| `libc.lisp` | libc: memcpy and memmove (one body, memmove's: the source's bytes as they were before the copy, also when the ranges overlap), memset (the value's low 8 bits) |
| `libcstr.lisp` | libc_str: the string and memory functions (memcmp, memchr, memset_s, the str* functions, strtok and strtok_r), as the SDK's musl does them in the C locale: a comparison gives the difference of the first bytes that differ |
| `libcnum.lisp` | libc_str: the character classes, tolower and toupper, atoi and its kin, strtol and its kin (errno's cases run the function's own code), abs, div and ldiv, ffs, htonl and htons, rand, srand and rand_r, as musl does them in the C locale |
| `dispatch.lisp` | made from the table and the bodies at transpile time: the lookup of a symbol by its FNV-1a hash, the choice of the variant of a module's version, the run of a body; the SDK version of a module's middleware label; the install; the trap |

## The mechanism

At the install, each function a module exports whose entry is described
(a body, integer types, at most 8 arguments, no pattern) gets `svc #(0x8001 + site)` at its
entry, and its first instruction goes into the site's trampoline in the
hook area (`+hook-base+`, params.lisp). The kernel gives each SVC of
0x8000 or above to the hooks (`os-call`, kernel/thread.lisp): the body runs
with the arguments in X0-X7 ([AAPCS64]), its result goes to X0, and the
thread returns to X30. A body that waits uses the kernel's wait, with no
SVC: `hook-block` returns from the function when the thread is woken,
and `hook-block-resume` runs the body again (`svc #0x8000`, the hook
area's resume word). `hook-retry` calls the function again after the
other threads' turn (a spinlock that the SDK's own code holds). `hook-original` runs the function's own code, through
the trampoline; a function whose first instruction reads the pc has none.

Each refusal is counted, and said once: a symbol none of whose variants
holds for the module's version (`*hook-missed*`), a declared function with
no body here (`*hook-undescribed*`: its own code runs), a second symbol of
a hooked function (`*hook-aliases*`), a site with no original
(`*hook-no-original*`), more than 1024 sites (`*hook-full*`).

Not ported yet: qsort and bsearch (a body cannot call the program's
comparison function yet), operator new and the other declarations with a check line
(they run their own code), the patterns (`*` in a symbol), the hooks with a float
argument or result (the A64 description has no FP registers), the hooks
of a 32-bit program, the families' checks against the module (ScarletNX's
`check` lines and the verify mode), and the hooks of other `.hook` files.
