# SPDX-License-Identifier: GPL-3.0-or-later
# nopaths.cmake: check that generated xcc.c and cbcaot*.c hold neither source nor build paths (#4395).
#   cmake -DPYTHON=<python3> -DSOURCE_DIR=<src> -DBUILD_DIR=<build> "-DFILES=f1;f2;..." -P nopaths.cmake
cmake_minimum_required(VERSION 3.28)
if(NOT PYTHON)
    message(FATAL_ERROR "nopaths.cmake: -DPYTHON is required")
endif()
if(NOT SOURCE_DIR OR NOT BUILD_DIR)
    message(FATAL_ERROR "nopaths.cmake: -DSOURCE_DIR and -DBUILD_DIR are required")
endif()
if(NOT FILES)
    message(FATAL_ERROR "nopaths.cmake: -DFILES is required")
endif()
execute_process(COMMAND ${PYTHON} ${CMAKE_CURRENT_LIST_DIR}/nopaths.py
    --source ${SOURCE_DIR} --build ${BUILD_DIR} ${FILES}
    RESULT_VARIABLE rc)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "generated C contains source or build paths (exit ${rc})")
endif()
