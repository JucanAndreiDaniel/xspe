# SPDX-License-Identifier: GPL-3.0-or-later
# The presenter: the abstract graphics state on Vulkan, whatever GPU wrote
# it (src/present/README.md). Needs the Vulkan and SPIR-V areas only; a
# GPU's own lowering is its pair with vk (src/isel/<gpu>vk*.lisp, loaded
# after it: the RSX's).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hosts.lisp
    ${CMAKE_CURRENT_LIST_DIR}/shader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/frame.lisp
    ${CMAKE_CURRENT_LIST_DIR}/picture.lisp
    ${CMAKE_CURRENT_LIST_DIR}/sx.lisp
    ${CMAKE_CURRENT_LIST_DIR}/raster.lisp)
