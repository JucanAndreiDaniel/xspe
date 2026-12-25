# SPDX-License-Identifier: GPL-3.0-or-later
# The PlayStation 2 machine (README.md): the EE's bus and devices, the
# vector units' glue, the disc, the picture, the run loop, and between them
# the kernels as HLE (src/os/ps2), in their load order. The entry (main.lisp)
# is XSPE_MACHINE_MAIN.
include(${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/files.cmake)
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/../../lib/savefile.lisp
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_WAITTURN}
    ${XSPE_CORE_GUESTPROF}
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${CMAKE_CURRENT_LIST_DIR}/io.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dmac.lisp
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/ipu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../isa/vu/window.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/ee/kern.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/ee/sys.lisp
    ${CMAKE_CURRENT_LIST_DIR}/load.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/ee/boot.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/iop/iop.lisp
    ${CMAKE_CURRENT_LIST_DIR}/iopcpu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/iop/trap.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ioprun.lisp
    ${CMAKE_CURRENT_LIST_DIR}/iopcnt.lisp
    ${CMAKE_CURRENT_LIST_DIR}/spu2io.lisp
    ${CMAKE_CURRENT_LIST_DIR}/usb.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ilink.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sio2.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ds2.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mcard.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/iop/mcfs.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/iop/iopk.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/iop/iopthr.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/iop/iopsif.lisp
    ${CMAKE_CURRENT_LIST_DIR}/../../os/ps2/iop/iopk2.lisp
    ${CMAKE_CURRENT_LIST_DIR}/present.lisp
    ${CMAKE_CURRENT_LIST_DIR}/waits.lisp
    ${CMAKE_CURRENT_LIST_DIR}/run.lisp)
