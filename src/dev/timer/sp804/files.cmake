# SPDX-License-Identifier: GPL-3.0-or-later
# ARM Dual-Timer Module SP804 (sp804.lisp). A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/sp804.lisp)
