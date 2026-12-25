# SPDX-License-Identifier: GPL-3.0-or-later
# The Intel iAPX 432 General Data Processor (src/isa/i432/README.md, package ISA.I432): one ISA. The guest
# role (exec) and the host role's assembler (enc).
set(xspe_i432_d ${CMAKE_CURRENT_LIST_DIR})
set(XSPE_I432 ${xspe_i432_d}/package.lisp ${xspe_i432_d}/state.lisp ${xspe_i432_d}/mmu.lisp
    ${xspe_i432_d}/table.lisp ${xspe_i432_d}/sem.lisp ${xspe_i432_d}/exec.lisp
    ${xspe_i432_d}/sys.lisp ${xspe_i432_d}/enc.lisp)
list(APPEND XSPE_LISP ${XSPE_I432})
