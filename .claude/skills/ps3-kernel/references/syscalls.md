# LV2 system calls

The numbers agree with the syscall table of RPCS3 (`Emu/Cell/lv2/lv2.cpp`, read as facts). They also agree with
xspe's `src/sys/ps3/lv2` (`lv2.lisp`, `proc.lisp`, `thread.lisp`, `sync.lisp`, `event.lisp`, `timer.lisp`,
`fs.lisp`, `fsdir.lisp`). Some argument lists and struct layouts come from memory, where the project does not
implement them yet. These have the mark *(unverified)*. Confirm them before you encode them.

## Contents

1. ABI and conventions
2. Error codes
3. Process (1..30)
4. PPU threads (41..58)
5. Timers, event flags, semaphores, lwmutex, mutex, cond, lwcond, rwlock, event queues and ports (70..148)
6. SPU (150..260)
7. Memory, containers, mmapper (300..362)
8. TTY and console (398..403)
9. PRX and overlays (450..499)
10. RSX (666..677)
11. File system (801..847)
12. The syscalls that xspe implements

## 1. ABI and conventions

- `sc` takes the number in r11 and 8 arguments at most in r3..r10. The result goes in r3, as an s32 with sign
  extension: `CELL_OK` (0) or a `CELL_E*` code.
- Some calls return more values in r4..r7. The important example is `sys_event_queue_receive`.
- Out-parameters are 32-bit guest pointers. A null pointer where the kernel must write gives `CELL_EFAULT`.
- Object ids are opaque u32 values. Games compare them only for equality. A kernel object can have an 8-byte name
  (u64) for debug.
- The sync object attributes share these constants:
  - protocol: `SYS_SYNC_FIFO` 1, `SYS_SYNC_PRIORITY` 2, `SYS_SYNC_PRIORITY_INHERIT` 3, `SYS_SYNC_RETRY` 4 (lwmutex)
  - recursion: `SYS_SYNC_RECURSIVE` 0x10, `SYS_SYNC_NOT_RECURSIVE` 0x20
  - process share: `SYS_SYNC_NOT_PROCESS_SHARED` 0x200
  - adaptive: `0x1000`, not adaptive: `0x2000` *(unverified)*.
- Timeouts are u64 microseconds. 0 means "wait with no limit".
- PPU thread priorities are 0..3071. A lower number is more urgent. Games usually use 1000..1500.

## 2. Error codes (`src/sys/ps3/lv2/error.lisp`)

| Code | Value | Use |
|---|---|---|
| `CELL_EAGAIN` | 0x80010001 | the resource is not available now, for example a trywait on a busy object |
| `EINVAL` | …02 | a bad argument |
| `ENOSYS` | …03 | |
| `ENOMEM` | …04 | |
| `ESRCH` | …05 | no such id |
| `ENOENT` | …06 | |
| `ENOEXEC` | …07 | |
| `EDEADLK` | …08 | a recursive lock of a mutex that is not recursive, or a join of the thread itself |
| `EPERM` | …09 | an unlock by a thread that is not the owner |
| `EBUSY` | …0A | a destroy while the object is in use, or a full queue |
| `ETIMEDOUT` | …0B | |
| `EABORT` | …0C | |
| `EFAULT` | …0D | |
| `ENOCHILD` | …0E | |
| `ESTAT` | …0F | |
| `EALIGN` | …10 | |
| `EKRESOURCE` | …11 | |
| `EISDIR` | …12 | |
| `ECANCELED` | …13 | a destroy stopped the wait |
| `EEXIST` | …14 | |
| `EISCONN` | …15 | |
| `ENOTCONN` | …16 | |
| `ENOTSUP` | …37 | |
| `EOVERFLOW` | …39 | |

`error.lisp` has all the codes from 0x80010001 to 0x80010039. Libraries have their own ranges *(unverified for the
libraries)*:

- `0x8002xxxx`: cellSysutil `0x8002B1xx`
- cellGcm `0x802100xx`
- cellPad `0x801210xx`
- cellAudio `0x803107xx`
- cellFs uses the LV2 codes for most errors.

## 3. Process

| # | Name | Notes |
|---|---|---|
| 1 | `sys_process_getpid` | xspe returns `0x01000500`, the process id of a game on a retail console |
| 2 | `sys_process_wait_for_child` | |
| 3 | `sys_process_exit3` | |
| 4 | `sys_process_get_status` | |
| 12 | `sys_process_get_number_of_object` | the counts of kernel objects by class |
| 13 | `sys_process_get_id` | the ids of objects by class |
| 14 | `sys_process_is_spu_lock_line_reservation_address` | |
| 18 | `sys_process_getppid` | xspe returns `0x01000300` |
| 22 | `_sys_process_exit` | (status, ...) stops the process. sysPrxForUser's `sys_process_exit` calls it after the atexit handlers. |
| 25 | `sys_process_get_sdk_version` | (pid, version*), from `sys_process_param` |
| 26 | `_sys_process_exit2` | an exit with a spawn request. exitspawn runs a different SELF with argv and envp. |
| 30 | `_sys_process_get_paramsfo` | a summary of the PARAM.SFO of the game, a record of 0x40 bytes *(layout unverified)*. xspe writes 0, then the `TITLE_ID`. |

## 4. PPU threads

| # | Name | Notes |
|---|---|---|
| 41 | `_sys_ppu_thread_exit` | (value u64). The user side releases the TLS and the stack. |
| 43 | `sys_ppu_thread_yield` | |
| 44 | `sys_ppu_thread_join` | (id, value*). `EDEADLK` on the thread itself, `EINVAL` on a detached thread. |
| 45 | `sys_ppu_thread_detach` | |
| 46 | `sys_ppu_thread_get_join_state` | |
| 47 / 48 | `sys_ppu_thread_set_priority` / `get_priority` | |
| 49 | `sys_ppu_thread_get_stack_information` | {address, size} |
| 50 / 51 | `sys_ppu_thread_stop` / `restart` | |
| 52 | `_sys_ppu_thread_create` | (id*, param* {entry OPD, tls}, arg u64, unk, prio, stacksize, flags, name*). The new thread does not run yet. |
| 52 (flags) | | `SYS_PPU_THREAD_CREATE_JOINABLE` 1, `_INTERRUPT` 2 |
| 53 | `sys_ppu_thread_start` | |
| 56 | `sys_ppu_thread_rename` | |

The user function `sys_ppu_thread_create` (sysPrxForUser) does these steps:

1. It allocates the TLS block and rounds the stack size.
2. It calls 52, then 53.
3. The thread starts at a trampoline. The trampoline calls the entry with the argument in r3. When the entry
   returns, it calls `sys_ppu_thread_exit`.

## 5. Synchronization, time and events

| # | Name | # | Name |
|---|---|---|---|
| 70 | `sys_timer_create` | 71 | `sys_timer_destroy` |
| 72 | `sys_timer_get_information` | 73 | `_sys_timer_start` (base time, period) |
| 74 | `sys_timer_stop` | 75 / 76 | `sys_timer_connect_event_queue` / `disconnect` |
| 82 / 83 | `sys_event_flag_create` / `destroy` | 85 / 86 | `sys_event_flag_wait` / `trywait` (bit pattern, AND or OR, clear mode) |
| 87 | `sys_event_flag_set` | 118 | `sys_event_flag_clear` |
| 132 | `sys_event_flag_cancel` | 139 | `sys_event_flag_get` |
| 90 / 91 | `sys_semaphore_create` / `destroy` | 92 / 93 | `sys_semaphore_wait` / `trywait` |
| 94 | `sys_semaphore_post` (count) | 114 | `sys_semaphore_get_value` |
| 95 / 96 | `_sys_lwmutex_create` / `destroy` | 97 / 98 / 99 | `_sys_lwmutex_lock` / `unlock` / `trylock` |
| 117 | `_sys_lwmutex_unlock2` | | |
| 100 / 101 | `sys_mutex_create` / `destroy` | 102 / 103 / 104 | `sys_mutex_lock` / `trylock` / `unlock` |
| 105 / 106 | `sys_cond_create` / `destroy` | 107 | `sys_cond_wait` (it gets the mutex again) |
| 108 / 109 / 110 | `sys_cond_signal` / `signal_all` / `signal_to` | | |
| 111 / 112 | `_sys_lwcond_create` / `destroy` | 113 | `_sys_lwcond_queue_wait` |
| 115 / 116 | `_sys_lwcond_signal` / `signal_all` | | |
| 120 / 121 | `sys_rwlock_create` / `destroy` | 122..124 | `rlock` / `tryrlock` / `runlock` |
| 125..127 | `wlock` / `trywlock` / `wunlock` | 148 | `_sys_rwlock_trywlock` |
| 128 / 129 | `sys_event_queue_create` / `destroy` | 130 | `sys_event_queue_receive` |
| 131 | `sys_event_queue_tryreceive` | 133 | `sys_event_queue_drain` |
| 134 / 135 | `sys_event_port_create` / `destroy` | 136 | `sys_event_port_connect_local` |
| 137 | `sys_event_port_disconnect` | 138 | `sys_event_port_send` (data1..3) |
| 140 | `sys_event_port_connect_ipc` | 141 | `sys_timer_usleep` |
| 142 | `sys_timer_sleep` | 143 / 144 | `sys_time_set_timezone` / `get_timezone` |
| 145 / 146 | `sys_time_get_current_time` (sec*, nsec*) / `set` | 147 | `sys_time_get_timebase_frequency` (79 800 000) |
| 119 | `sys_time_get_rtc` | | |

The semantics to know:

- **lwmutex.** `sys_lwmutex_t` is in guest memory. It holds a pair of owner and waiter words, then the attribute and
  the recursion count. Then it holds the id of the kernel sleep queue (from syscall 95) and padding (24 bytes in
  all *(unverified)*).
- The path with no contention is atomic operations in user space (sysPrxForUser). The code enters the kernel only to
  sleep or to wake a thread.
- `_sys_lwmutex_create` takes (id*, protocol, control*, has-name flag word `0x80000001`, name u64). A comment in
  xspe tells that `has_name` is a flag word, not a count.
- **lwcond.** An lwcond has a bound lwmutex. `_sys_lwcond_queue_wait` releases the lwmutex in the kernel, and must
  give it back on wake. The signal modes select if the thread that wakes gets the mutex directly.
- **cond.** A wait releases the mutex atomically and gets it again before it returns. Games do not expect spurious
  wakeups.
- **Event queues** have a size of 1..127, and the type `SYS_PPU_QUEUE` 1 or `SYS_SPU_QUEUE` 2. An event is
  `{u64 source, data1, data2, data3}`.
- **`sys_event_queue_receive` returns the event in r4..r7**, not through the pointer argument. Old SDKs ignore that
  argument.
- A port of type `SYS_EVENT_PORT_LOCAL` 1 connects to one queue. `send` on a full queue gives `EBUSY`. `send` on a
  port with no connection gives `ENOTCONN`. The source of the events of a port is the name of the port.
- A destroy of a queue with waiters (`SYS_EVENT_QUEUE_DESTROY_FORCE`) wakes them with `ECANCELED`.
- **Event flags.** The wait mode is AND (`SYS_EVENT_FLAG_WAIT_AND` 1) or OR (2). The clear modes are `CLEAR` 0x10
  and `CLEAR_ALL` 0x20. The result pattern goes to an out pointer.
- **Timers** send events `{source, data1, data2, time}` to a connected queue at the end of each period.
- `sys_timer_usleep` is the usual sleep for the frame pace. In xspe it moves the virtual clock, not the host time.

## 6. SPU

| # | Name | # | Name |
|---|---|---|---|
| 150..154 | raw SPU interrupt tags, masks and stats | 155 | `_sys_spu_image_get_information` |
| 156 | `sys_spu_image_open` (img*, path) | 157 / 158 | `_sys_spu_image_import` / `close` |
| 159 | `_sys_spu_image_get_segments` | 160 / 161 | `sys_raw_spu_create` / `destroy` |
| 163 | `sys_raw_spu_read_puint_mb` | 165 | `sys_spu_thread_get_exit_status` |
| 166 | `sys_spu_thread_set_argument` | 169 | `sys_spu_initialize` (max usable, max raw) |
| 170 / 171 | `sys_spu_thread_group_create` (id*, num, prio, attr*) / `destroy` | 172 | `sys_spu_thread_initialize` (thread*, group, spu index, image*, attr*, args*) |
| 173 | `sys_spu_thread_group_start` | 174 / 175 | `suspend` / `resume` |
| 176 | `sys_spu_thread_group_yield` | 177 | `sys_spu_thread_group_terminate` |
| 178 | `sys_spu_thread_group_join` (id, cause*, status*) | 179 / 180 | `set_priority` / `get_priority` |
| 181 / 182 | `sys_spu_thread_write_ls` / `read_ls` | 184 | `sys_spu_thread_write_snr` |
| 185 / 186 | `sys_spu_thread_group_connect_event` / `disconnect` | 187 / 188 | `sys_spu_thread_set_spu_cfg` / `get` |
| 190 | `sys_spu_thread_write_spu_mb` | 191 / 192 | `sys_spu_thread_connect_event` / `disconnect` |
| 193 / 194 | `sys_spu_thread_bind_queue` / `unbind` | 250..254 | group cooperative victims, connect event to all threads, log |
| 260 | `sys_spu_image_open_by_fd` | 230..240 | isolated SPU (games do not use it) |

- Games get **6 SPUs**. A group holds 6 threads at most, with a priority of 16..255.
- The raw SPUs are MMIO at `0xE0000000 + 0x100000·n`. The local store is at +0, and the problem-state registers are
  at +0x40000 *(unverified offsets)*.
- SPU threads communicate through mailboxes, signal notification registers and DMA. They also use event ports with
  a bond to PPU queues (`bind_queue`, `connect_event`).
- DMA has atomic updates of 128-byte lines, which interact with PPU reservations.

## 7. Memory

| # | Name | Notes |
|---|---|---|
| 300..313 | `sys_vm_*` | virtual memory with a store behind it (rare) |
| 324 / 325, 341 / 342 | `sys_memory_container_create` / `destroy` | |
| 326 | `sys_mmapper_allocate_fixed_address` | |
| 330 / 331 | `sys_mmapper_allocate_address` / `free_address` | reserves a VA range (size, flags, alignment, addr*) |
| 332 | `sys_mmapper_allocate_shared_memory` | physical memory with an id |
| 334 / 335 | `sys_mmapper_map_shared_memory` / `unmap` | |
| 337 | `sys_mmapper_search_and_map` | |
| 343 | `sys_memory_container_get_size` | |
| 348 | `sys_memory_allocate` | (size, flags, addr*). The flags are `SYS_MEMORY_PAGE_SIZE_1M` 0x400 and `_64K` 0x200. The size is a multiple of the page size. |
| 349 | `sys_memory_free` | |
| 350 | `sys_memory_allocate_from_container` | |
| 351 | `sys_memory_get_page_attribute` | |
| 352 | `sys_memory_get_user_memory_size` | {total, available} |
| 353 | `sys_memory_get_user_memory_stat` | |

User memory is 213 MiB in the xspe arena at `0x30000000`, with 64 KiB granules. This agrees with what games see on
retail hardware (the `total` of 352). Games use the answer of 352 to size their heaps. Report a total and an
available value that agree.

## 8. TTY and console

- `402 sys_tty_read` and `403 sys_tty_write` (ch, buf, len, written*). Channel 0 is stdout. Debug builds of the SDK
  print through it.
- `398 sys_console_write`.
- In many games, `printf` gets to the host through `sys_tty_write`.

## 9. PRX and overlays

| # | Name |
|---|---|
| 450 / 451 / 454 | `sys_overlay_load_module` / `unload` / `load_module_by_fd` |
| 461 | `_sys_prx_get_module_id_by_address` |
| 463 / 464 | `_sys_prx_load_module_by_fd` / `on_memcontainer_by_fd` |
| 465 / 466 | `_sys_prx_load_module_list` / `on_memcontainer` |
| 480 | `_sys_prx_load_module` (path, flags, opt*) |
| 481 / 482 | `_sys_prx_start_module` / `stop` |
| 483 | `_sys_prx_unload_module` |
| 484 | `_sys_prx_register_module` |
| 485 | `_sys_prx_query_module` |
| 486 / 487 | `_sys_prx_register_library` / `unregister` |
| 488 / 489 | `_sys_prx_link_library` / `unlink` |
| 490 | `_sys_prx_query_library` |
| 494 / 495 / 496 | `_sys_prx_get_module_list` / `get_module_info` / `get_module_id_by_name` |
| 497 | `_sys_prx_load_module_on_memcontainer` |
| 498 / 499 | `_sys_prx_start` / `_sys_prx_stop` |

- Games load their *own* PRXs (from `/dev_bdvd` or `/app_home`) with these syscalls.
- Games request firmware PRXs with `cellSysmoduleLoadModule`. xspe answers `CELL_OK`, because each firmware
  library is HLE and is always there.
- The load of a game PRX (relocations, exports, module start) is TODO in the loader.

## 10. RSX

- The syscalls: `666 sys_rsx_device_open`, `667 close`, `668 sys_rsx_memory_allocate`, `669 free`,
  `670 sys_rsx_context_allocate`, `671 free`, `672 sys_rsx_context_iomap`, `673 iounmap`.
- Also `674 sys_rsx_context_attribute` (a package id and arguments for flips, display buffers, tiles, zcull and
  more), `675 sys_rsx_device_map`, `676 unmap` and `677 sys_rsx_attribute`.
- These syscalls are the interface **below cellGcmSys**. xspe implements cellGcmSys as HLE, thus games never get to
  them. They are important only for an LLE `libgcm_sys`.

## 11. File system

- The syscalls: `801 sys_fs_open`, `802 read`, `803 write`, `804 close`, `805 opendir`, `806 readdir`,
  `807 closedir`, `808 stat`, `809 fstat`, `810 link`, `811 mkdir`, `812 rename`, `813 rmdir`, `814 unlink`.
- Also `815 utime`, `816 access`, `817 fcntl`, `818 lseek`, `819 fdatasync`, `820 fsync`, `821 fget_block_size`,
  `822 get_block_size`, `831 truncate`, `832 ftruncate`, `834 chmod`.
- Also `837 mount`, `838 unmount`, `840 disk_free` and `841/842 get_mount_info`.
- `sys_fs_open` takes (path, flags, fd*, mode, arg, size u64).
- Games call the **cellFs** functions (library `sys_fs`). On hardware, these are thin wrappers of the syscalls. The
  libc of the SDK (`fopen`, `fwrite` and others) calls the syscalls directly.
- xspe implements the syscalls in `fs.lisp` and `fsdir.lisp`, and the cellFs functions over them.

## 12. The syscalls that xspe implements

For the current state, read `src/sys/ps3/lv2/README.md` ("Coverage"). The definitive list is in the source:
`grep -n '(deflv2 ' src/sys/ps3/lv2/*.lisp`. At the time of this text, these syscalls have a body:

- process: 1, 12, 18, 22, 25, 30, and 383 (`sys_game_get_temperature`)
- threads: 41, 43..49, 52, 53, 56
- timers: 70..76
- event flags: 82, 83, 85..87, 118, 132, 139
- semaphores: 90..94, 114
- lwmutex and lwcond: 95..99, 111, 112
- mutex and cond: 100..110
- rwlock: 120..127
- event queues and ports: 128..131, 133..138, 140
- time: 141, 142, 144, 145, 147
- memory: 348, 349, 352
- tty: 403
- file system: 801..809, 811..814, 818, 831, 832

`deflv2-todo` registers the known TODO syscalls: 3, 26, 50, 51, 57, 58, 113, 115, 116, 117, 148, 324, 325, 330,
350, 351, 353 and 402. A TODO syscall logs and returns `*hle-unimplemented-result*`. Each other number returns
`CELL_ENOSYS`.

`sched-run` stops at a TODO or unknown syscall. The emulator binary counts the call and goes on. These have no
implementation yet: the raw lwcond syscalls (113, 115, 116), 117, interrupt threads, SPU, PRX and mmapper.
