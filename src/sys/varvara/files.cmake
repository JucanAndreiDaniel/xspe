# SPDX-License-Identifier: GPL-3.0-or-later
# The Varvara computer's devices around its Uxn CPU (src/sys/varvara/README.md): the
# machine's state (state.lisp), the System, Console and Datetime devices (system.lisp),
# the Screen (screen.lisp), the File devices (file.lisp), the Controller and the Mouse
# (input.lisp), the device page's dispatch (dev.lisp) and the run loop (loop.lisp).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/system.lisp
    ${CMAKE_CURRENT_LIST_DIR}/screen.lisp
    ${CMAKE_CURRENT_LIST_DIR}/file.lisp
    ${CMAKE_CURRENT_LIST_DIR}/input.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dev.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
