# SPDX-License-Identifier: GPL-3.0-or-later
# Scoped ARM64 SoC LLE devices and bus wiring for android/arm64 (XSPE_MODE=lle, XSPE_DEVICES=ON),
# loaded after src/dev/irq/gic and src/sys/android/arm64/files.cmake.
list(APPEND XSPE_LISP
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/soc.lisp)
