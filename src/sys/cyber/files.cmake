# SPDX-License-Identifier: GPL-3.0-or-later
# The mainframe of the CDC 6000 and Cyber 170 series (src/sys/cyber/README.md), shared by
# the machines cdc6600 and cy175 (XSPE_MACHINE_BASE sys/cyber): the machine's model file
# (XSPE_CYBER_MODEL: its PP and CP models, counts and channels) after the package, then
# the channels, the equipment, the deadstart, the barrel and the status and control register. Each file is loaded after
# those it calls, but for the equipment's entries, which chan.lisp calls by name.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_COMMANDS}
    ${XSPE_CYBER_MODEL}
    ${CMAKE_CURRENT_LIST_DIR}/chan.lisp
    ${CMAKE_CURRENT_LIST_DIR}/console.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mt679.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mt669.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dd844.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dstart.lisp
    ${CMAKE_CURRENT_LIST_DIR}/loop.lisp
    ${CMAKE_CURRENT_LIST_DIR}/scr.lisp)
