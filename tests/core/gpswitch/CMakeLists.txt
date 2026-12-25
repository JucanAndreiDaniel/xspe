# SPDX-License-Identifier: GPL-3.0-or-later
# Minimal project including cmake/switch.cmake alone, configured by gpswitch.cmake.
cmake_minimum_required(VERSION 3.28)
project(gpswitch NONE)
set(XSPE_MACHINE test)
set(XSPE_HOST x86)
set(XSPE_MACHINE_MODES hle mle lle)
include(${XSPE_SRC}/cmake/switch.cmake)
message(STATUS "guest-profile ${XSPE_GUEST_PROFILE}, from ${XSPE_SWITCH_FROM_guest-profile}")
