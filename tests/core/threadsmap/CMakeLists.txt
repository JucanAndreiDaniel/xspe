# SPDX-License-Identifier: GPL-3.0-or-later
# A project with cmake/threads.cmake alone, configured by threadsmap.cmake
# over caches as old trees left them
cmake_minimum_required(VERSION 3.28)
project(threadsmap NONE)
include(${XSPE_SRC}/cmake/threads.cmake)
xspe_threads_map()
if(DEFINED CACHE{XSPE_THREADS_HOST})
    message(STATUS "XSPE_THREADS_HOST in the cache: $CACHE{XSPE_THREADS_HOST}")
else()
    message(STATUS "XSPE_THREADS_HOST not in the cache")
endif()
