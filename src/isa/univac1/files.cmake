# SPDX-License-Identifier: GPL-3.0-or-later
# The UNIVAC I (src/isa/univac1/README.md, package ISA.UNIVAC1): one machine, one ISA.
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
set(xspe_univac1_d ${CMAKE_CURRENT_LIST_DIR})
set(XSPE_UNIVAC1_FILES ${xspe_univac1_d}/package.lisp ${xspe_univac1_d}/state.lisp ${xspe_univac1_d}/word.lisp
    ${xspe_univac1_d}/sys.lisp ${xspe_univac1_d}/sem.lisp ${xspe_univac1_d}/exec.lisp ${xspe_univac1_d}/enc.lisp)
list(APPEND XSPE_LISP ${XSPE_UNIVAC1_FILES})
