# SPDX-License-Identifier: GPL-3.0-or-later
# A CFI parallel flash with the Intel command set (pflash.lisp): read array, status, program, block erase. A machine lists dev/dev before it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/pflash.lisp)
