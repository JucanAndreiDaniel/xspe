# SPDX-License-Identifier: GPL-3.0-or-later
# The presenter: needs the RSX, Vulkan and SPIR-V areas (src/present/README.md).
list(APPEND XSPE_LISP
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/hosts.lisp
    ${CMAKE_CURRENT_LIST_DIR}/shader.lisp
    ${CMAKE_CURRENT_LIST_DIR}/frame.lisp
    ${CMAKE_CURRENT_LIST_DIR}/texture.lisp
    ${CMAKE_CURRENT_LIST_DIR}/vertex.lisp
    ${CMAKE_CURRENT_LIST_DIR}/surface.lisp
    ${CMAKE_CURRENT_LIST_DIR}/program.lisp)
