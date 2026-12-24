# SPDX-License-Identifier: GPL-3.0-or-later
# Xbox 360 hardware and kernel/XAM HLE around its tri-core Xenon CPU (src/sys/x360/README.md):
# clocks and hardware threads (sched.lisp), 512 MiB unified memory map (mem.lisp),
# framebuffer scan-out and picture hashing (present.lisp), the kernel's hooks on this machine
# (krnlhw.lisp, src/os/x360krnl), XEX2 / ELF64 / flat big-endian PPC64 loader (loader.lisp), and reset /
# run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/krnlhw.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
