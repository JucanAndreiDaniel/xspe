# SPDX-License-Identifier: GPL-3.0-or-later
# Apple Desktop Bus (ADB) host controller & keyboard/mouse (src/dev/input/adb/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/adb.lisp)
