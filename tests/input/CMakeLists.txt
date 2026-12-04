# SPDX-License-Identifier: GPL-3.0-or-later
# A project of one input, for tests/input/check.cmake: xspe_test_input as the tests call it.
cmake_minimum_required(VERSION 3.20)
project(xspe_test_input_check LANGUAGES NONE)
include(${CMAKE_CURRENT_LIST_DIR}/../input.cmake)
xspe_test_input(XSPE_T FILEPATH "a file the test t_one needs" t_one)
if(XSPE_T_GIVEN)
    message(STATUS "t_one registered with ${XSPE_T}")
endif()
