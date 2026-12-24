# SPDX-License-Identifier: GPL-3.0-or-later
# An i8042 keyboard controller with a PS/2 keyboard and mouse (ps2.lisp), fed from the host's pad and pointer.
# The machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/ps2.lisp
    ${CMAKE_CURRENT_LIST_DIR}/feed.lisp)
