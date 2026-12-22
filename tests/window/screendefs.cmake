# SPDX-License-Identifier: GPL-3.0-or-later
# window_screen_defs: xspe_screen_defs' definitions for a machine of two screens hold nothing that a shell expands (a
# bash as /bin/sh makes several words of {0,0,256,192},{0,192,256,192}, and the last -D wins). cmake -DROOT= -P
cmake_minimum_required(VERSION 3.28)
include(${ROOT}/cmake/window.cmake)
set(XSPE_MACHINE_SCREENS 2)
set(XSPE_MACHINE_SCREEN_RECTS "0,0,256,192;0,192,256,192")
xspe_screen_defs(defs)
if(NOT defs STREQUAL "CTIL_SCREENS=2;CTIL_SCREEN_RECTS=0,0,256,192,0,192,256,192")
    message(FATAL_ERROR "the definitions are ${defs}")
endif()
