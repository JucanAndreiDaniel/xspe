# SPDX-License-Identifier: GPL-3.0-or-later
# An SD host controller of the standard register set (sdhci.lisp), on the
# baseline device (src/dev/dev), driving an SD card (src/dev/storage/sdcard).
# Tegra's SDMMC derives from it.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${XSPE_CORE_DEVREG}
    ${CMAKE_CURRENT_LIST_DIR}/sdhci.lisp)
