# SPDX-License-Identifier: GPL-3.0-or-later
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sched.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/hw.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vip.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vsu.lisp
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/bus.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp)
