# SPDX-License-Identifier: GPL-3.0-or-later
# Shared CPU ISA frame macros (isaframe.lisp): encoders, emitters, encoding tables, run loops, and model accessors.
# Loaded only by the ISAs that use it; no plan search reads it.
get_filename_component(XSPE_CORE_ISAFRAME "${CMAKE_CURRENT_LIST_DIR}/isaframe.lisp" ABSOLUTE)
if(NOT "${XSPE_CORE_ISAFRAME}" IN_LIST XSPE_LISP)
    list(APPEND XSPE_LISP "${XSPE_CORE_ISAFRAME}")
endif()
