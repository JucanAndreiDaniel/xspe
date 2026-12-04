# SPDX-License-Identifier: GPL-3.0-or-later
# The Switch's GPU (GM20B) as its host sees it (src/isa/maxwell/README.md):
# the GPFIFO and pushbuffer formats, the GPU's address space, the host1x
# syncpoints and the channels' numbers, and the channels' puller. The
# engines (3D, compute, 2D, copy, inline) come later.
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/host.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mmu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/syncpt.lisp
    ${CMAKE_CURRENT_LIST_DIR}/puller.lisp)
