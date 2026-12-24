# SPDX-License-Identifier: GPL-3.0-or-later
# The CDC 6000 / Cyber 170 mainframe (src/sys/cyber) with the Cyber 175's model
# (src/sys/cy175/model.lisp), lowered and run in any build: a deadstart whose panel
# program writes on the console (dstart.lisp); a PP program on the status and control
# register (scr.lisp). The deadstart tape of an OS is not in
# git; src/sys/cyber/README.md runs the machine's binary on one, and so do:
#  - cdc6600_kronos (a build with XSPE_MACHINE=cdc6600, XSPE_KRONOS21_TAPE set): DtCyber's
#    KRONOS 2.1 tape to ENTER TIME, the date typed and taken;
#  - cy175_nos (a build with XSPE_MACHINE=cy175, XSPE_NOS287_TAPE set): DtCyber's NOS 2.8.7
#    tape through CTI to the NOS load's screen.
xspe_cdc12_files(cyber_pp "pp170" OFF)
xspe_cdc60_files(cyber_cp "cyber175" ON)
set(cyber_s ${PROJECT_SOURCE_DIR}/src/sys/cyber)
xspe_lower_test(cyber_dstart ${XSPE_CORE} ${XSPE_LIB} ${cyber_pp} ${cyber_cp}
    ${cyber_s}/package.lisp ${PROJECT_SOURCE_DIR}/src/sys/cy175/model.lisp ${cyber_s}/chan.lisp ${XSPE_CORE_COMMANDS}
    ${cyber_s}/console.lisp ${cyber_s}/mt679.lisp ${cyber_s}/mt669.lisp
    ${cyber_s}/dd844.lisp ${cyber_s}/dstart.lisp
    ${cyber_s}/loop.lisp ${cyber_s}/scr.lisp ${CMAKE_CURRENT_LIST_DIR}/dstart.lisp)
xspe_lower_test(cyber_scr ${XSPE_CORE} ${XSPE_LIB} ${cyber_pp} ${cyber_cp}
    ${cyber_s}/package.lisp ${PROJECT_SOURCE_DIR}/src/sys/cy175/model.lisp ${cyber_s}/chan.lisp ${XSPE_CORE_COMMANDS}
    ${cyber_s}/console.lisp ${cyber_s}/mt679.lisp ${cyber_s}/mt669.lisp
    ${cyber_s}/dd844.lisp ${cyber_s}/dstart.lisp
    ${cyber_s}/loop.lisp ${cyber_s}/scr.lisp ${CMAKE_CURRENT_LIST_DIR}/scr.lisp)

if(XSPE_MACHINE STREQUAL "cdc6600" AND TARGET ${XSPE_PREFIX})
    xspe_test_input(XSPE_KRONOS21_TAPE FILEPATH "DtCyber's KRONOS 2.1 deadstart tape (KRONOS2.1/tapes/ds.tap)" cdc6600_kronos)
    if(XSPE_KRONOS21_TAPE_GIVEN)
        add_test(NAME cdc6600_kronos COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --no-gpu --deterministic
            --frames 1200 --text-every 400 --type ";~~~~GO.;~~~~~~75/05/10.;" --type-at 100 ${XSPE_KRONOS21_TAPE})
        set_tests_properties(cdc6600_kronos PROPERTIES
            PASS_REGULAR_EXPRESSION "KRONOS 2.1-404/401[^\n]*\n[^\n]*\nE N T E R   T I M E")
    endif()
endif()
if(XSPE_MACHINE STREQUAL "cy175" AND TARGET ${XSPE_PREFIX})
    xspe_test_input(XSPE_NOS287_TAPE FILEPATH "DtCyber's NOS 2.8.7 deadstart tape (NOS2.8.7/tapes/ds.tap)" cy175_nos)
    if(XSPE_NOS287_TAPE_GIVEN)
        add_test(NAME cy175_nos COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --no-gpu --deterministic
            --frames 1000 --text-every 1000 --cmr-deck 2 --type ";" --type-at 150 ${XSPE_NOS287_TAPE})
        set_tests_properties(cy175_nos PROPERTIES
            PASS_REGULAR_EXPRESSION "NOW LOADING THE NOS SOFTWARE SYSTEM")
    endif()
endif()
