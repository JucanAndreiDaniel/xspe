# SPDX-License-Identifier: GPL-3.0-or-later
# A project with cmake/switch.cmake alone, as a machine with every mode, configured by weakswitch.cmake
cmake_minimum_required(VERSION 3.28)
project(weakswitch NONE)
set(XSPE_MACHINE test)
set(XSPE_HOST x86)
set(XSPE_MACHINE_MODES hle mle lle)
if(TEST_MACHINE_THREADS)
    set(XSPE_THREADS_HOST ON)
endif()
include(${XSPE_SRC}/cmake/switch.cmake)
message(STATUS "weak-locks ${XSPE_WEAK_LOCKS}, from ${XSPE_SWITCH_FROM_weak-locks}")
