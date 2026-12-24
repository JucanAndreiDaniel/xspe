# SPDX-License-Identifier: GPL-3.0-or-later
# CDC Cyber 180 Virtual State machine (src/sys/cy180/README.md):
# package (package.lisp), console/channel I/O and monitor traps (io.lisp),
# segmented PVA MMU and 4 KiB page tables (mem.lisp), hex image loader (loader.lisp),
# and power-on reset / run-until-frame-end loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/io.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
