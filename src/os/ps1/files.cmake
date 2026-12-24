# SPDX-License-Identifier: GPL-3.0-or-later
# The PS1 BIOS's calls (README.md): the declarations alone, which a kit that makes them loads too. The HLE that
# answers them is the sub-area bios/.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/../svcdef.lisp
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/svc.lisp)
