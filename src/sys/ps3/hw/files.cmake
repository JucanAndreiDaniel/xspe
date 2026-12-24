# SPDX-License-Identifier: GPL-3.0-or-later
# The PS3's hardware (README.md), in load order: the sizes and clocks, the Cell's MMIO registers, the Southbridge's serial port, syscon's mailbox, the NOR flash, the physical map (XDR in
# the wide space, the decode of the rest), the PPU's threads and their run loop, the boot (LV1 placed as LV0 leaves it).
# The entry (main.lisp) is XSPE_MACHINE_MAIN.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/params.lisp
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_BUSMAP}
    ${CMAKE_CURRENT_LIST_DIR}/be.lisp
    ${CMAKE_CURRENT_LIST_DIR}/beregs.lisp
    ${CMAKE_CURRENT_LIST_DIR}/iic.lisp
    ${CMAKE_CURRENT_LIST_DIR}/spe.lisp
    ${CMAKE_CURRENT_LIST_DIR}/isolate.lisp
    ${CMAKE_CURRENT_LIST_DIR}/appldr.lisp
    ${CMAKE_CURRENT_LIST_DIR}/spp.lisp
    ${CMAKE_CURRENT_LIST_DIR}/ioc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sb.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sbpic.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sbregs.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gelic.lisp
    ${CMAKE_CURRENT_LIST_DIR}/patac.lisp
    ${CMAKE_CURRENT_LIST_DIR}/encdec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/rsxregs.lisp
    ${CMAKE_CURRENT_LIST_DIR}/rsx.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sc.lisp
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/flash.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mem.lisp
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/lv1.lisp
    ${CMAKE_CURRENT_LIST_DIR}/usb.lisp
    ${CMAKE_CURRENT_LIST_DIR}/cpu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/boot.lisp)
