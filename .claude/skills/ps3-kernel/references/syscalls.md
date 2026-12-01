# LV2 system calls

Numbers checked against RPCS3's syscall table (`rpcs3/Emu/Cell/lv2/lv2.cpp`, read as
facts) and xspe's `src/sys/ps3/lv2` (`lv2.lisp`, `thread.lisp`, `sync.lisp`, `event.lisp`,
`timer.lisp`). Argument lists and
struct layouts are from memory unless the project already implements them; those are
marked *(unverified)*: confirm before encoding them.

## Contents

1. ABI and conventions
2. Error codes
3. Process (1..30)
4. PPU threads (41..58)
5. Timers, event flags, semaphores, lwmutex, mutex, cond, lwcond, rwlock, event queues/ports (70..148)
6. SPU (150..260)
7. Memory, containers, mmapper (300..362)
8. TTY and console (398..403)
9. PRX and overlays (450..499)
10. RSX (666..677)
11. File system (801..847)
12. Where each is implemented in xspe

## 1. ABI and conventions

* `sc` with r11 = number, r3..r10 = arguments (at most 8), result in r3 as a
  sign-extended s32 (`CELL_OK` = 0 or a `CELL_E*` code). Some calls return extra values in
  r4..r7 (notably `sys_event_queue_receive`).
* Out-parameters are 32-bit guest pointers; a null pointer where the kernel must write
  is `CELL_EFAULT`.
* Object ids are opaque u32 values; games compare them only for equality. Kernel objects
  can be named with an 8-byte name (u64) for debugging.
* Sync object attributes share constants: protocol `SYS_SYNC_FIFO` 1,
  `SYS_SYNC_PRIORITY` 2, `SYS_SYNC_PRIORITY_INHERIT` 3, `SYS_SYNC_RETRY` 4 (lwmutex);
  recursion `SYS_SYNC_RECURSIVE` 0x10, `SYS_SYNC_NOT_RECURSIVE` 0x20; process sharing
  `SYS_SYNC_NOT_PROCESS_SHARED` 0x200; adaptive `0x1000` / not `0x2000` *(unverified)*.
* Timeouts are u64 microseconds; 0 means wait forever.
* PPU thread priorities: 0..3071, lower is more urgent; games typically use 1000..1500.

## 2. Error codes (`src/sys/ps3/lv2/error.lisp`)

`CELL_EAGAIN` 0x80010001 (resource temporarily unavailable, e.g. trywait on a busy
object), `EINVAL` …02 (bad argument), `ENOSYS` …03, `ENOMEM` …04, `ESRCH` …05 (no such
id), `ENOENT` …06, `ENOEXEC` …07, `EDEADLK` …08 (recursive lock of a non-recursive mutex,
join self), `EPERM` …09 (unlock by a non-owner), `EBUSY` …0A (destroy while in use, queue
full), `ETIMEDOUT` …0B, `EABORT` …0C, `EFAULT` …0D, `ESTAT` …0F, `EALIGN` …10,
`EKRESOURCE` …11, `EISDIR` …12, `ECANCELED` …13 (wait cancelled by destroy), `EEXIST` …14,
`EISCONN` …15, `ENOTCONN` …16, ... `ENOTSUP` …37, `EOVERFLOW` …39. Libraries have their
own ranges (`0x8002xxxx`: cellSysutil `0x8002B1xx`, cellGcm `0x802100xx`, cellFs mostly uses
the LV2 codes, cellPad `0x801210xx`, cellAudio `0x803107xx` *(library ranges unverified)*).

## 3. Process

| # | Name | Notes |
|---|---|---|
| 1 | `sys_process_getpid` | xspe returns 1 |
| 2 | `sys_process_wait_for_child` | |
| 3 | `sys_process_exit3` | |
| 4 | `sys_process_get_status` | |
| 12 | `sys_process_get_number_of_object` | counts of kernel objects by class |
| 13 | `sys_process_get_id` | ids of objects by class |
| 14 | `sys_process_is_spu_lock_line_reservation_address` | |
| 18 | `sys_process_getppid` | |
| 22 | `_sys_process_exit` | (status, ...) ends the process; sysPrxForUser's `sys_process_exit` calls it after atexit handlers |
| 25 | `sys_process_get_sdk_version` | (pid, version*) from `sys_process_param` |
| 26 | `_sys_process_exit2` | exit with a spawn request (exitspawn: run another SELF with argv/envp) |
| 30 | `_sys_process_get_paramsfo` | the game's PARAM.SFO summary (0x40-byte record) *(layout unverified)* |

## 4. PPU threads

| # | Name | Notes |
|---|---|---|
| 41 | `_sys_ppu_thread_exit` | (value u64); the TLS and stack are released by the user side |
| 43 | `sys_ppu_thread_yield` | |
| 44 | `sys_ppu_thread_join` | (id, value*); `EDEADLK` on self, `EINVAL` if detached |
| 45 | `sys_ppu_thread_detach` | |
| 46 | `sys_ppu_thread_get_join_state` | |
| 47 / 48 | `sys_ppu_thread_set_priority` / `get_priority` | |
| 49 | `sys_ppu_thread_get_stack_information` | {address, size} |
| 50 / 51 | `sys_ppu_thread_stop` / `restart` | |
| 52 | `_sys_ppu_thread_create` | (id*, param* {entry OPD, tls}, arg u64, unk, prio, stacksize, flags, name*); flags `SYS_PPU_THREAD_CREATE_JOINABLE` 1, `_INTERRUPT` 2. The thread is created stopped |
| 53 | `sys_ppu_thread_start` | |
| 56 | `sys_ppu_thread_rename` | |

The user-facing `sys_ppu_thread_create` (sysPrxForUser) allocates the TLS block, rounds
the stack size, calls 52 then 53, and starts the thread at a trampoline that calls the
entry with the argument in r3 and `sys_ppu_thread_exit` on return.

## 5. Synchronisation, time and events

| # | Name | # | Name |
|---|---|---|---|
| 70 | `sys_timer_create` | 71 | `sys_timer_destroy` |
| 72 | `sys_timer_get_information` | 73 | `_sys_timer_start` (base time, period) |
| 74 | `sys_timer_stop` | 75 / 76 | `sys_timer_connect_event_queue` / `disconnect` |
| 82 / 83 | `sys_event_flag_create` / `destroy` | 85 / 86 | `sys_event_flag_wait` / `trywait` (bit pattern, AND/OR, clear mode) |
| 87 | `sys_event_flag_set` | 118 | `sys_event_flag_clear` |
| 132 | `sys_event_flag_cancel` | 139 | `sys_event_flag_get` |
| 90 / 91 | `sys_semaphore_create` / `destroy` | 92 / 93 | `sys_semaphore_wait` / `trywait` |
| 94 | `sys_semaphore_post` (count) | 114 | `sys_semaphore_get_value` |
| 95 / 96 | `_sys_lwmutex_create` / `destroy` | 97 / 98 / 99 | `_sys_lwmutex_lock` / `unlock` / `trylock` |
| 117 | `_sys_lwmutex_unlock2` | | |
| 100 / 101 | `sys_mutex_create` / `destroy` | 102 / 103 / 104 | `sys_mutex_lock` / `trylock` / `unlock` |
| 105 / 106 | `sys_cond_create` / `destroy` | 107 | `sys_cond_wait` (re-acquires the mutex) |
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

Semantics worth knowing:

* **lwmutex.** `sys_lwmutex_t` lives in guest memory: an owner/waiter word pair, then
  attribute, recursion count, the kernel sleep-queue id (from syscall 95) and padding
  (24 bytes *(unverified)*). The uncontended path is atomic operations in user space
  (sysPrxForUser); the kernel is entered only to sleep or wake. `_sys_lwmutex_create`
  takes (id*, protocol, control*, has-name flag word `0x80000001`, name u64): the
  xspe comment notes `has_name` is a flag word, not a count.
* **lwcond.** Bound to an lwmutex; `_sys_lwcond_queue_wait` releases the lwmutex in the
  kernel and must hand it back on wake. Signal modes select whether the woken thread gets
  the mutex directly.
* **cond** waits release the associated mutex atomically and re-acquire it before
  returning; spurious wakeups are not expected by games.
* **Event queues** (size 1..127, type `SYS_PPU_QUEUE` 1 or `SYS_SPU_QUEUE` 2): an event
  is `{u64 source, data1, data2, data3}`. **`sys_event_queue_receive` returns the event in
  r4..r7**, not through the pointer argument (which old SDKs ignore). A port of type
  `SYS_EVENT_PORT_LOCAL` 1 connects to one queue; `send` on a full queue gives `EBUSY`,
  on an unconnected port `ENOTCONN`. The source of a port's events is the port's name.
  Destroying a queue with waiters (`SYS_EVENT_QUEUE_DESTROY_FORCE`) wakes them with
  `ECANCELED`.
* **Event flags**: wait mode AND (`SYS_EVENT_FLAG_WAIT_AND` 1) or OR (2), clear modes
  `CLEAR` 0x10 / `CLEAR_ALL` 0x20; the result pattern goes to an out pointer.
* **Timers** send events `{source, data1, data2, time}` to a connected queue at period
  boundaries; `sys_timer_usleep` is the common frame-pacing sleep; in xspe it advances the
  virtual clock, not host time.

## 6. SPU

| # | Name | # | Name |
|---|---|---|---|
| 150..154 | raw SPU interrupt tags/masks/stats | 155 | `_sys_spu_image_get_information` |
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
| 193 / 194 | `sys_spu_thread_bind_queue` / `unbind` | 250..254 | group cooperative victims, connect event all threads, log |
| 260 | `sys_spu_image_open_by_fd` | 230..240 | isolated SPU (not used by games) |

Games get **6 SPUs**; a group holds up to 6 threads, priority 16..255. Raw SPUs are
mapped as MMIO at `0xE0000000 + 0x100000·n` (local store at +0, problem-state registers at
+0x40000) *(unverified offsets)*. SPU threads communicate through mailboxes, signal
notification registers, event ports bound to PPU queues (`bind_queue`,
`connect_event`) and DMA (atomic 128-byte lines interacting with PPU reservations).

## 7. Memory

| # | Name | Notes |
|---|---|---|
| 300..313 | `sys_vm_*` | virtual memory with backing store (rare) |
| 324 / 325, 341 / 342 | `sys_memory_container_create` / `destroy` | 
| 326 | `sys_mmapper_allocate_fixed_address` | |
| 330 / 331 | `sys_mmapper_allocate_address` / `free_address` | reserve a VA range (size, flags, alignment, addr*) |
| 332 | `sys_mmapper_allocate_shared_memory` | physical memory with an id |
| 334 / 335 | `sys_mmapper_map_shared_memory` / `unmap` | |
| 337 | `sys_mmapper_search_and_map` | |
| 343 | `sys_memory_container_get_size` | |
| 348 | `sys_memory_allocate` | (size, flags, addr*): flags `SYS_MEMORY_PAGE_SIZE_1M` 0x400, `_64K` 0x200; size a multiple of the page size |
| 349 | `sys_memory_free` | |
| 350 | `sys_memory_allocate_from_container` | |
| 351 | `sys_memory_get_page_attribute` | |
| 352 | `sys_memory_get_user_memory_size` | {total, available} |
| 353 | `sys_memory_get_user_memory_stat` | |

User memory is 213 MiB in xspe's arena at `0x30000000` (64 KiB granules), matching
what games see on retail hardware (`total` reported by 352). Games size their heaps from
352's answer: report a consistent total/available pair.

## 8. TTY and console

`402 sys_tty_read`, `403 sys_tty_write` (ch, buf, len, written*): channel 0 is stdout,
debug builds of the SDK print through it; `398 sys_console_write`. `sys_tty_write` is how
`printf` reaches the host in many games.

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

Games load their *own* PRXs (from `/dev_bdvd` or `/app_home`) with these; firmware PRXs
are requested with `cellSysmoduleLoadModule`, which xspe answers with `CELL_OK`
because every firmware library is HLE and always present. Loading a game PRX (relocations,
exports, module start) is TODO in the loader.

## 10. RSX

`666 sys_rsx_device_open`, `667 close`, `668 sys_rsx_memory_allocate`, `669 free`,
`670 sys_rsx_context_allocate`, `671 free`, `672 sys_rsx_context_iomap`, `673 iounmap`,
`674 sys_rsx_context_attribute` (package id + arguments: flips, display buffers, tiles,
zcull, ...), `675 sys_rsx_device_map`, `676 unmap`, `677 sys_rsx_attribute`. These are the
interface **below cellGcmSys**; with cellGcmSys implemented as HLE (xspe), games never
reach them. They matter only for an LLE `libgcm_sys`.

## 11. File system

`801 sys_fs_open`, `802 read`, `803 write`, `804 close`, `805 opendir`, `806 readdir`,
`807 closedir`, `808 stat`, `809 fstat`, `810 link`, `811 mkdir`, `812 rename`,
`813 rmdir`, `814 unlink`, `815 utime`, `816 access`, `817 fcntl`, `818 lseek`,
`819 fdatasync`, `820 fsync`, `821 fget_block_size`, `822 get_block_size`, `831 truncate`,
`832 ftruncate`, `834 chmod`, `837 mount`, `838 unmount`, `840 disk_free`,
`841/842 get_mount_info`. Games call **cellFs** functions (library `sys_fs`), which on
hardware are thin wrappers over these; xspe implements cellFs directly (`fs.lisp`)
and does not need the syscalls unless a game calls them itself.

## 12. In xspe

Main (`src/sys/ps3/lv2/README.md`, "Coverage"): 1, 22, 41, 43..49, 52, 53, 56 (threads), 70..76
(timers), 82, 83, 85..87, 118, 132, 139 (event flags), 90..94, 114 (semaphores), 95..99,
111, 112 (lwmutex, lwcond), 100..110 (mutex, cond), 120..127 (rwlock), 128..131, 133..138,
140 (event queues and ports), 141, 142, 144, 145, 147 (time), 348, 349, 352, 403. Known
TODOs are registered with `deflv2-todo` (log + `*hle-unimplemented-result*`); every other
number returns `CELL_ENOSYS` and stops the run loop. Not implemented: the raw lwcond
syscalls 113/115/116, 117, interrupt threads, SPU, PRX, mmapper and fs syscalls.
