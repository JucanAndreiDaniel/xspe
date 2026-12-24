# SPDX-License-Identifier: GPL-3.0-or-later
# Towns OS / Phar Lap and TBIOS (README.md), in load order: the package, every service declared once and the
# services that are implemented. The board gives its hooks after them (src/sys/towns/doshw.lisp).
# DOS's INT 21h numbers and error codes (src/os/dos), which the extender keeps
include(${CMAKE_CURRENT_LIST_DIR}/../dos/decls.cmake)
list(APPEND XSPE_LISP
    ${XSPE_DOS_DECLS}
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/svc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hle.lisp)
