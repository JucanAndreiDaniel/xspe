# SPDX-License-Identifier: GPL-3.0-or-later
include(${CMAKE_CURRENT_LIST_DIR}/../../core/isaframe.cmake)
set(dex_dir ${CMAKE_CURRENT_LIST_DIR})
list(APPEND XSPE_LISP ${dex_dir}/package.lisp ${dex_dir}/state.lisp ${dex_dir}/binary.lisp ${dex_dir}/gen/opcodes.lisp
    ${dex_dir}/number.lisp ${dex_dir}/object.lisp ${dex_dir}/flow.lisp
    ${dex_dir}/exec.lisp)
