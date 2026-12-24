# SPDX-License-Identifier: GPL-3.0-or-later
# The blocks of NVIDIA's Tegra SoCs, named as Tegra names them, each derived
# from its family in src/dev: I2C (src/dev/bus/i2c's bus), SPI (src/dev/bus/spi's
# bus), the UART (on src/dev/io/serial's line), the APB DMA, GPIO (src/dev/io/gpio),
# SDMMC (src/dev/storage/sdhci), DC (src/dev/video/fb); MC, EMC, DSI, SE, TSEC, host1x and
# the DFLL on the baseline device (src/dev/dev); the XUSB complex's windows, their reset values generated from
# the TRM (gen/xusb.lisp, tools/isagen/t210gen.lisp).
list(APPEND XSPE_LISP
    ${XSPE_CORE_DEVREG}
    ${XSPE_CORE_COMMANDS}
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/i2c.lisp
    ${CMAKE_CURRENT_LIST_DIR}/spi.lisp
    ${CMAKE_CURRENT_LIST_DIR}/uart.lisp
    ${CMAKE_CURRENT_LIST_DIR}/apbdma.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gpio.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sdmmc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dc.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dsi.lisp
    ${CMAKE_CURRENT_LIST_DIR}/se.lisp
    ${CMAKE_CURRENT_LIST_DIR}/tsec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/host1x.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dfll.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gm20b.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/xusb.lisp
    ${CMAKE_CURRENT_LIST_DIR}/xusb.lisp)
