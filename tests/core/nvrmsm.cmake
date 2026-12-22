# SPDX-License-Identifier: GPL-3.0-or-later
# The GPUs XSPE_GPU=nvrm drives, from src/hostisa/nvrm/rm.lisp's DEFNVRM-SM table (cmake/nvrmsm.cmake).
# cmake -DSRC=<source tree> -P nvrmsm.cmake
cmake_minimum_required(VERSION 3.28)
include(${SRC}/cmake/costauto.cmake)
include(${SRC}/cmake/nvrmsm.cmake)

function(check vendor device want)
    xspe_nvrm_sm_for(sm why ${vendor} ${device} ${SRC})
    if(NOT "${sm}" STREQUAL "${want}")
        message(FATAL_ERROR "nvrmsm: ${vendor}:${device} gave sm \"${sm}\" (${why}), want \"${want}\"")
    endif()
    if(why STREQUAL "")
        message(FATAL_ERROR "nvrmsm: ${vendor}:${device} gave no reason")
    endif()
    message(STATUS "nvrmsm: ${why}")
endfunction()

check(4318 5616 60)    # 10de:15f0 GP100, Quadro GP100: Pascal, sm60
check(4318 7425 61)    # 10de:1d01 GP108, GT 1030: Pascal, sm61
check(4318 7298 61)    # 10de:1c82 GP107, GTX 1050 Ti: Pascal, sm61
check(4318 7815 75)    # 10de:1e87 TU104, RTX 2080 Rev. A
check(4318 8708 86)    # 10de:2204 GA102, RTX 3090
check(4318 9860 89)    # 10de:2684 AD102, RTX 4090
check(4318 8320 "")    # 10de:2080 GA100: sm80, not in the table
check(4318 65535 "")   # 10de:ffff: not in gpus.lisp
xspe_nvrm_sm_for(sm why 4318 8320 ${SRC})
if(NOT why MATCHES "GA100.*Ampere.*SM60/SM61/SM75/SM86/SM89")
    message(FATAL_ERROR "nvrmsm: the refusal of 10de:2080 does not name chip, family and the SMs: ${why}")
endif()
message(STATUS "nvrmsm: ok")
