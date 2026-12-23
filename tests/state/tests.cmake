# SPDX-License-Identifier: GPL-3.0-or-later
# where the GUI keeps its state (tools/state, docs/design.md "Where state goes"): each row that this system's C
# library can run. -U__APPLE__ takes the row of Linux and the BSDs on macOS, -D__DJGPP__ MS-DOS's paths on it
function(state_row name)
    add_executable(${name} ${CMAKE_CURRENT_FUNCTION_LIST_DIR}/state.c ${PROJECT_SOURCE_DIR}/tools/state/state.c)
    target_compile_options(${name} PRIVATE -std=c99 -O2 -Wall -Wextra -Werror ${ARGN})
    add_test(NAME ${name} COMMAND ${CMAKE_COMMAND} -DPROG=$<TARGET_FILE:${name}>
        -DOUT=${CMAKE_CURRENT_BINARY_DIR}/${name}_dir -P ${CMAKE_CURRENT_FUNCTION_LIST_DIR}/state.cmake)
endfunction()
if(XSPE_PLATFORM STREQUAL "unix")
    if(APPLE)
        state_row(state_portable)
        state_row(state_spec -DXSPE_FILE_SPEC_COMPLIANT=1)
    endif()
    state_row(state_unix -U__APPLE__)
    state_row(state_dos -U__APPLE__ -D__DJGPP__)
endif()
