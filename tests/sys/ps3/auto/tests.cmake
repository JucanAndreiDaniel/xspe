# SPDX-License-Identifier: GPL-3.0-or-later
# The PS3 autotests (github.com/AlexAltea/ps3autotests): prebuilt programs
# whose output on a real PS3 is in <name>.expected. The emulator binary
# (cmake/kit.cmake) boots each and auto.cmake compares, as run-tests.py does.
# -DXSPE_AUTOTESTS=<checkout>; the tests are skipped when it is absent.
set(XSPE_AUTOTESTS "$ENV{HOME}/ps3autotests" CACHE PATH "a ps3autotests checkout (read only)")
# Tests of run-tests.py: <dir>:<output mode>. Those it comments out
# (too long, or a wrong .expected) are not registered.
set(auto_tests
    cpu/basic:tty
    cpu/ppu_branch:file
    cpu/ppu_float_arithmetic:file
    cpu/ppu_float_compare:file
    cpu/ppu_float_conversion:file
    cpu/ppu_float_load:file
    cpu/ppu_float_store:file
    cpu/ppu_integer_arithmetic:file
    cpu/ppu_integer_compare:file
    cpu/ppu_integer_logical:file
    cpu/ppu_integer_rotate:file
    cpu/ppu_integer_shift:file
    cpu/ppu_vector_integer_arithmetic:file
    lv2/sys_event_flag:tty
    lv2/sys_process:tty
    lv2/sys_semaphore:tty
    rsx/methods_pfifo_puller:file
    rsx/methods_sce_driver:file)
# Known failures: registered WILL_FAIL, so a fix shows as a failure to remove
# from this list. What is left in them is not the emulated machine's to give:
#  - ppu_float_arithmetic, ppu_float_conversion: a single result is printed
#    as a u64 (*(uint64_t*)&float), whose low word is whatever the stack
#    held: on the PS3, words the firmware's PRX code left there (strings
#    such as "prx\0") and the console's stack addresses. Every other
#    difference is gone.
#  - sys_process: _sys_process_get_paramsfo of a process with no PARAM.SFO
#    (64 undocumented bytes on the console), and an fs descriptor object
#    that LV2 still counts after fclose.
#  - methods_sce_driver: four flip-flags reads where the console's vblank
#    on head 1 raced the test and cleared the queued bit (timing).
set(auto_xfail ppu_float_arithmetic ppu_float_conversion sys_process methods_sce_driver)
if(TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "ps3")
    foreach(t ${auto_tests})
        string(REPLACE ":" ";" t ${t})
        list(GET t 0 dir)
        list(GET t 1 mode)
        get_filename_component(name ${dir} NAME)
        add_test(NAME auto_${name}
            COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DDIR=${XSPE_AUTOTESTS}/tests/${dir}
                -DMODE=${mode} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/auto/${name} -P ${CMAKE_CURRENT_LIST_DIR}/auto.cmake)
        set_tests_properties(auto_${name} PROPERTIES SKIP_REGULAR_EXPRESSION "SKIP: " TIMEOUT 900 LABELS auto)
        if(name IN_LIST auto_xfail)
            set_tests_properties(auto_${name} PROPERTIES WILL_FAIL ON)
        endif()
    endforeach()
endif()
