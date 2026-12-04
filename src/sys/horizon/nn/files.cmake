# SPDX-License-Identifier: GPL-3.0-or-later
# Horizon's nn hooks (README.md), in load order, inside the kernel's area
# (kernel/files.cmake includes this file after IPC and before boot.lisp,
# which installs the hooks). The declarations are committed
# (gen/hooks.lisp, from tools/hookgen); the DEFHOOK bodies come next, and
# dispatch.lisp, made from the table and the bodies, stays last.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hook.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/hooks.lisp
    ${CMAKE_CURRENT_LIST_DIR}/core.lisp
    ${CMAKE_CURRENT_LIST_DIR}/os.lisp
    ${CMAKE_CURRENT_LIST_DIR}/light.lisp
    ${CMAKE_CURRENT_LIST_DIR}/alloc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/libc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/libcstr.lisp
    ${CMAKE_CURRENT_LIST_DIR}/libcnum.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dispatch.lisp)
