# SPDX-License-Identifier: GPL-3.0-or-later
# The Switch's GPU (GM20B) as its host sees it (src/isa/maxwell/README.md):
# the GPFIFO and pushbuffer formats, the GPU's address space, the host1x
# syncpoints and the channels' numbers, the channels' puller, and the
# engines' methods (3D with its macro unit, src/isa/mme; compute, inline to
# memory, 2D, copy). dispatch.lisp comes after every file that defines
# methods. gen/methods.lisp (the classes' methods, from NVIDIA's
# open-gpu-doc), gen/qmd.lisp (the compute launch descriptor's fields)
# and gen/formats.lisp (the formats and their blocks) are made
# by tools/mxgen and committed (tools/mxgen/CMakeLists.txt).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/host.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mmu.lisp
    ${CMAKE_CURRENT_LIST_DIR}/syncpt.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gob.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fmtdef.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/formats.lisp
    ${CMAKE_CURRENT_LIST_DIR}/format.lisp
    ${CMAKE_CURRENT_LIST_DIR}/puller.lisp
    ${CMAKE_CURRENT_LIST_DIR}/regs.lisp
    ${CMAKE_CURRENT_LIST_DIR}/defmx.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/methods.lisp
    ${CMAKE_CURRENT_LIST_DIR}/gen/qmd.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fmtgfx.lisp
    ${CMAKE_CURRENT_LIST_DIR}/upload.lisp
    ${CMAKE_CURRENT_LIST_DIR}/m3d.lisp
    ${CMAKE_CURRENT_LIST_DIR}/draw.lisp
    ${CMAKE_CURRENT_LIST_DIR}/blit.lisp
    ${CMAKE_CURRENT_LIST_DIR}/compute.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dma.lisp
    ${CMAKE_CURRENT_LIST_DIR}/dispatch.lisp)
