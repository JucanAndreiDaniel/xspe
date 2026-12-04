# SPDX-License-Identifier: GPL-3.0-or-later
# xspe_test_input(VAR KIND DOC TESTS...): VAR names a file or folder (KIND
# FILEPATH or PATH) that only the TESTS need and git never holds (a disc, a
# ROM, a test suite's checkout). Empty: the TESTS are not registered and
# configure says so, naming VAR. Set to a path that does not exist: configure
# stops, naming VAR and its value. VAR_GIVEN tells the caller which.
include_guard(GLOBAL)
function(xspe_test_input var kind doc)
    set(${var} "" CACHE ${kind} "${doc}")
    list(JOIN ARGN ", " tests)
    if("${${var}}" STREQUAL "")
        message(STATUS "${tests}: not registered, ${var} is empty (${doc})")
        set(${var}_GIVEN FALSE PARENT_SCOPE)
    elseif(NOT EXISTS "${${var}}")
        message(FATAL_ERROR "${var}=${${var}} does not exist (${doc}); set it to one that does, or empty to leave ${tests} out")
    else()
        set(${var}_GIVEN TRUE PARENT_SCOPE)
    endif()
endfunction()
