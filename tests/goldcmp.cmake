# SPDX-License-Identifier: GPL-3.0-or-later
# The golden-file check the test scripts share (included, not run).
#
# golden_check(<text> <expected>) compares <text> with the file <expected>,
# or, when the script runs with -DACCEPT=ON, writes it there instead: but not
# the output of a run that stopped (another end than [exit 0]) over one that ended well.
# Before either, the host-specific parts of <text> are normalised: the
# build directory (-DBIN=...) becomes <bin>, then the source tree
# (-DSRC=...) becomes <src>, so that golden files do not depend on where
# the checkout lives; and the line number after a <src> file in a message
# (ctil's "<src>/src/core/mem.lisp:237:") becomes <line>, so that an edit
# above that line does not change the golden file. A mismatch leaves what
# came out in <expected>.got under the build directory's tests/golden, or,
# with -DGOT=<name>, in <name>.got there: a test that shares another's
# golden file names its own, or the other's pass removes what it left.
#
# -DKEEP=<regex>: a build that runs part of what the golden file holds
# (a machine's narrowed list of CPU models) compares only that part. The
# golden file is records, a line in column 0 and the indented lines after
# it; the records whose first line matches <regex> are kept. Such a run
# cannot accept: it would cut the golden file down to its own part.
#
# A plan golden file (isel_*.out, rec_*.out) is one-sided: tools/ci/goldplan.py
# classifies each moved line, and the test fails only on a lost plan, variant
# or proof, a dearer plan or variant, a refuted proof, a changed exit status,
# a new "timed out" line, or a moved line it cannot read; when every moved
# line is the same price, cheaper or gained, the test passes, prints the
# improvements and keeps the .got file to accept. With no python3 on the
# machine such a file is compared exactly, and the failure says so. Every
# other golden file is compared exactly.
set(_goldcmp_dir ${CMAKE_CURRENT_LIST_DIR})
find_program(_goldcmp_python NAMES python3)
function(golden_check text expected)
    if(BIN)
        string(REPLACE "${BIN}" "<bin>" text "${text}")
    endif()
    if(SRC)
        string(REPLACE "${SRC}" "<src>" text "${text}")
        string(REGEX REPLACE "(<src>/[^:\n ]+):[0-9]+:" "\\1:<line>:" text "${text}")
    endif()
    # A clock stop leaves an incomplete report even when accepting new goldens.
    if(text MATCHES "isel: [^\n]+: the search ran past [0-9]+ s on this machine")
        message(FATAL_ERROR "${CMAKE_MATCH_0}")
    endif()
    if(ACCEPT AND KEEP)
        message(FATAL_ERROR "this run holds part of ${expected} (KEEP ${KEEP}): accept it in a build "
            "with all of it")
    endif()
    get_filename_component(gname "${expected}" NAME)
    if(GOT)
        set(gname "${GOT}")
    endif()
    if(BIN)
        set(got "${BIN}/tests/golden/${gname}.got")
    else()
        set(got "${expected}.got")
    endif()
    if(ACCEPT)
        if(NOT EXPECT_NONZERO AND text MATCHES "\\[exit [^]\n]+\\]\n*$" AND NOT text MATCHES "\\[exit 0\\]\n*$")
            file(WRITE "${got}" "${text}")
            string(REGEX MATCH "([^\n]*\n)?[^\n]*\n*$" last "${text}")
            message(FATAL_ERROR "not accepted: ${expected} ends with a nonzero exit and its test does not set EXPECT_NONZERO:\n${last}"
                "  got: ${got}\n  a test that is meant to end nonzero must pass EXPECT_NONZERO (or -DEXPECT_NONZERO=ON)")
        endif()
        set(was "")
        if(EXISTS "${expected}")
            file(READ "${expected}" was)
        endif()
        if(was MATCHES "\\[exit 0\\]\n*$" AND NOT text MATCHES "\\[exit 0\\]\n*$")
            file(WRITE "${got}" "${text}")
            string(REGEX MATCH "([^\n]*\n)?[^\n]*\n*$" last "${text}")
            message(FATAL_ERROR "not accepted: ${expected} ends with [exit 0], and this run with:\n${last}"
                "  got: ${got}\n  a test that is meant to end so now: remove its golden file, then accept")
        endif()
        file(WRITE "${expected}" "${text}")
        message("accepted ${expected}")
        return()
    endif()
    if(NOT EXISTS "${expected}")
        file(WRITE "${got}" "${text}")
        message(FATAL_ERROR "no golden file ${expected} (got: ${got}); "
            "configure with -DXSPE_ACCEPT=ON and run the test to write it")
    endif()
    file(READ "${expected}" want)
    if(KEEP)
        set(kept "")
        set(keeping OFF)
        string(REGEX MATCHALL "[^\n]*\n" lines "${want}")
        foreach(line IN LISTS lines)
            if(NOT line MATCHES "^[ \t]")
                if(line MATCHES "${KEEP}")
                    set(keeping ON)
                else()
                    set(keeping OFF)
                endif()
            endif()
            if(keeping)
                string(APPEND kept "${line}")
            endif()
        endforeach()
        set(want "${kept}")
    endif()
    if(NOT text STREQUAL want)
        file(WRITE "${got}" "${text}")
        get_filename_component(gfile "${expected}" NAME)
        if(gfile MATCHES "^(isel|rec)_" AND NOT _goldcmp_python)
            message(FATAL_ERROR "output differs from ${expected} (no python3 for tools/ci/goldplan.py: compared "
                "exactly)\n  got: ${got}\n  diff -u ${expected} ${got}")
        elseif(gfile MATCHES "^(isel|rec)_")
            set(wantf "${expected}")
            if(KEEP)
                set(wantf "${got}.want")
                file(WRITE "${wantf}" "${want}")
            endif()
            execute_process(COMMAND ${_goldcmp_python} ${_goldcmp_dir}/../tools/ci/goldplan.py "${wantf}" "${got}"
                OUTPUT_VARIABLE plan ERROR_VARIABLE plan RESULT_VARIABLE prc)
            if(KEEP)
                file(REMOVE "${wantf}")
            endif()
            if(prc EQUAL 0)
                message("${plan}  got: ${got}")
                return()
            endif()
            message(FATAL_ERROR "output differs from ${expected}, and not only by better plans:\n${plan}"
                "  got: ${got}\n  diff -u ${expected} ${got}")
        endif()
        message(FATAL_ERROR "output differs from ${expected}\n  got: ${got}\n  diff -u ${expected} ${got}")
    endif()
    file(REMOVE "${got}")
endfunction()
