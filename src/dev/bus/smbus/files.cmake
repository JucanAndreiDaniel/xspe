# SPDX-License-Identifier: GPL-3.0-or-later
# Intel PIIX4 / ICH SMBus Host Controller over dev.bus.i2c.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/smbus.lisp)
