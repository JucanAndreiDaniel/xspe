# SPDX-License-Identifier: GPL-3.0-or-later
# CDC Cyber 200 Model 205 machine (src/sys/cy205/README.md):
# package (package.lisp), station processor channel/console I/O and monitor EXJ (io.lisp),
# bit-addressed 64-bit word memory and 4 KiB page table (mem.lisp), hex parcel/word loader
# (loader.lisp), and reset / run-until-frame-end loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/io.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
