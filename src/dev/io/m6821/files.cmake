# SPDX-License-Identifier: GPL-3.0-or-later
# Motorola MC6821 Peripheral Interface Adapter (src/dev/io/m6821, package DEV.IO.M6821).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/m6821.lisp)
