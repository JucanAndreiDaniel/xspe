# SPDX-License-Identifier: GPL-3.0-or-later
# Android / QEMU Goldfish Real Time Clock (goldfish.lisp). A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/goldfish.lisp)
