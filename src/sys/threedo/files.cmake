# SPDX-License-Identifier: GPL-3.0-or-later
# The 3DO's hardware around its ARM60 (src/sys/threedo/README.md): clocks and memory
# layout (sched.lisp), picture hashing (present.lisp), MADAM ASIC & SPORT (madam.lisp),
# CLIO timers & interrupts (clio.lisp), VDL RGB555 display scan-out (vdl.lisp),
# 32-bit bus map & ARM bus callbacks (mem.lisp), AIF/Opera/BIOS loaders (loader.lisp),
# Portfolio's hooks on this machine (portfolio.lisp, src/os/portfolio),
# and reset / run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/madam.lisp
    ${CMAKE_CURRENT_LIST_DIR}/clio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vdl.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/portfolio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
