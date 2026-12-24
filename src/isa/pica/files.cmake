# SPDX-License-Identifier: GPL-3.0-or-later
# The PICA200 (the 3DS's GPU): its shader units (the state, the float formats, the operand model, the encodings
# from ScarletNX's pica.decode written as committed Lisp, the semantics, the guest role, the assembler) and its
# command processor (the register command lists as GPU state) (README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/state.lisp
    ${CMAKE_CURRENT_LIST_DIR}/float.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ops.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/exec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/asm.lisp
    ${CMAKE_CURRENT_LIST_DIR}/regs.lisp
    ${CMAKE_CURRENT_LIST_DIR}/format.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/cmd.lisp
    ${CMAKE_CURRENT_LIST_DIR}/draw.lisp
    ${CMAKE_CURRENT_LIST_DIR}/derive.lisp
    ${CMAKE_CURRENT_LIST_DIR}/proctex.lisp
    ${CMAKE_CURRENT_LIST_DIR}/frag.lisp
    ${CMAKE_CURRENT_LIST_DIR}/raster.lisp
    ${CMAKE_CURRENT_LIST_DIR}/splan.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cost.lisp)
# the files of the PICA as the build's GPU host only (XSPE_GPU=pica, src/files.cmake): the command
# list writer and the platform's defhosts (a guest build has no pica resolute)
set(XSPE_PICA_GPU_HOST
    ${CMAKE_CURRENT_LIST_DIR}/list.lisp
    ${CMAKE_CURRENT_LIST_DIR}/host.lisp)
