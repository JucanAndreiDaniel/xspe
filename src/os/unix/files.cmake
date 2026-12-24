# SPDX-License-Identifier: GPL-3.0-or-later
# What the Unix and POSIX systems share (README.md), after src/os/svcdef.lisp; a system's files.cmake includes this.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/../svcdef.lisp
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/model.lisp
    ${CMAKE_CURRENT_LIST_DIR}/calls.lisp)
# the host's files (HOST-FS-*), which another area of the build may have listed
if(NOT "${CMAKE_CURRENT_LIST_DIR}/../../lib/savefile.lisp" IN_LIST XSPE_LISP)
    list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/../../lib/savefile.lisp)
endif()
list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/serve.lisp)
