# SPDX-License-Identifier: GPL-3.0-or-later
# The checkout's commit, short, as <OUT> (xspe_commit.h: #define XSPE_COMMIT "954cab1"), which a window's title
# says (tools/ctil/resolute/vulkan/present.c's host_vkp_title_fact). Run at each build of the binary, since a
# commit needs no configure; the file is written only when the commit changed, so nothing is compiled again
# otherwise. A tree with changes not committed says so with a + after it; no git, or no checkout: "no commit".
# cmake -DSRC=<checkout> -DOUT=<file> -P commit.cmake
find_package(Git QUIET)
set(commit "no commit")
if(GIT_FOUND)
    execute_process(COMMAND ${GIT_EXECUTABLE} -C ${SRC} rev-parse --short=7 HEAD
        OUTPUT_VARIABLE hash OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET RESULT_VARIABLE rc)
    if(rc EQUAL 0 AND hash MATCHES "^[0-9a-f]+$")
        set(commit ${hash})
        execute_process(COMMAND ${GIT_EXECUTABLE} -C ${SRC} status --porcelain --untracked-files=no
            OUTPUT_VARIABLE dirty OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
        if(NOT dirty STREQUAL "")
            string(APPEND commit "+")
        endif()
    endif()
endif()
set(text "/* made by cmake/commit.cmake at each build: do not edit */\n#define XSPE_COMMIT \"${commit}\"\n")
set(old "")
if(EXISTS ${OUT})
    file(READ ${OUT} old)
endif()
if(NOT old STREQUAL text)
    file(WRITE ${OUT} "${text}")
endif()
