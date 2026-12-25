# SPDX-License-Identifier: GPL-3.0-or-later
# End-to-end test: builds tools/placecal/placecal.c, emits declarative Lisp (--mock --format lisp),
# and feeds the generated (defcostmodel / define-pass-host / define-buffer-host) straight into
# ctil --eval with src/core/cost.lisp, src/core/gfx/bufplan.lisp, and src/core/passplan.lisp.
cmake_minimum_required(VERSION 3.28)
include(${CMAKE_CURRENT_LIST_DIR}/../caches.cmake)

file(MAKE_DIRECTORY "${OUT}")
set(bin "${OUT}/placecal${CMAKE_EXECUTABLE_SUFFIX}")
set(cal_lisp "${OUT}/mock-silicon.lisp")

if(NOT CC)
    set(CC cc)
endif()

list(GET CC 0 cc_exe)
if(cc_exe MATCHES "cl(\\.exe)?$")
    set(cc_args /nologo /O2 /W4 "${SRC}/tools/placecal/placecal.c" "/Fe:${bin}")
else()
    set(cc_args -std=c99 -O2 -Wall -Wextra -Werror "${SRC}/tools/placecal/placecal.c" -o "${bin}")
    if(NOT WIN32)
        list(APPEND cc_args -ldl -lm)
    endif()
endif()

execute_process(
    COMMAND ${CC} ${cc_args}
    RESULT_VARIABLE cc_rc
    OUTPUT_VARIABLE cc_out
    ERROR_VARIABLE cc_err
)
if(NOT cc_rc EQUAL 0)
    message(FATAL_ERROR "placecal_export: failed to compile placecal.c (rc=${cc_rc}):\n${cc_out}\n${cc_err}")
endif()

execute_process(
    COMMAND "${bin}" --mock --format lisp --out-lisp "${cal_lisp}"
    RESULT_VARIABLE run_rc
    OUTPUT_VARIABLE run_out
    ERROR_VARIABLE run_err
)
if(NOT run_rc EQUAL 0)
    message(FATAL_ERROR "placecal_export: placecal --mock failed (rc=${run_rc}):\n${run_out}\n${run_err}")
endif()

execute_process(
    COMMAND "${CTIL}" "${CTIL_OPTS}" --eval ${ctil_cache_args} ${INPUT} "${cal_lisp}" "${SRC}/tests/core/placecal_export.lisp"
    RESULT_VARIABLE ev_rc
    OUTPUT_VARIABLE ev_out
    ERROR_VARIABLE ev_err
)
if(NOT ev_rc EQUAL 0)
    message(FATAL_ERROR "placecal_export: ctil evaluation failed (rc=${ev_rc}):\n${ev_out}\n${ev_err}")
endif()

string(FIND "${ev_out}" "placecal_export OK: small=cpu large=gpu resident=gpu" ok_pos)
if(ok_pos EQUAL -1)
    message(FATAL_ERROR "placecal_export: unexpected output:\n${ev_out}")
endif()
message(STATUS "${ev_out}")
