# SPDX-License-Identifier: GPL-3.0-or-later
# What an emulator binary needs around a machine: the command line, settings
# for the platform, pacing to real time. The machine's own entry (its
# XSPE_MACHINE_MAIN, src/sys/<machine>/machine.cmake) loads after it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hosts.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cli.lisp
    ${CMAKE_CURRENT_LIST_DIR}/pace.lisp)
