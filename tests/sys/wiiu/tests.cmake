# SPDX-License-Identifier: GPL-3.0-or-later
# The Wii U machine (src/sys/wiiu), in a build of it (XSPE_MACHINE=wiiu):
# - wiiu_dev: tri-core Espresso PIR/UPIR, MEM1/MEM0/LC mirrors, Latte/Hollywood MMIO & IPC, Cafe OS HLE;
# - wiiu_low / lower_wiiu_low: assembled Espresso program calls Cafe OS HLE thunks, pings Starbuck IPC,
#   renders a 64x48 TV framebuffer and exits cleanly;
# - wiiu_kit_rpx / wiiu_kit_elf: runs a zlib-compressed Cafe OS .rpx (with RPL imports/relocations)
#   and a big-endian PowerPC ELF32 through the compiled kit.wiiu.espresso.hle binary.
# The Wii U's loader staging (50000000h-53FFFFFFh) needs the whole 4 GiB guest memory: refused in a 1 GiB window.
xspe_eval_test(wiiu_ownmem_1g EXPECT_NONZERO ${XSPE_CORE} ${PROJECT_SOURCE_DIR}/tests/lib/win1g.lisp ${XSPE_LIB}
    ${PROJECT_SOURCE_DIR}/src/isa/ppc/package.lisp ${PROJECT_SOURCE_DIR}/src/os/cafe/package.lisp
    ${PROJECT_SOURCE_DIR}/src/sys/wiiu/package.lisp ${XSPE_CORE_BUSMAP} ${PROJECT_SOURCE_DIR}/src/sys/wiiu/bus.lisp)
if(XSPE_MACHINE STREQUAL "wiiu")
    set(wiiu_t ${CMAKE_CURRENT_LIST_DIR})
    set(wiiu_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_PPC_MACHINE} ${XSPE_CAFE} ${XSPE_WIIU})
    xspe_eval_test(wiiu_dev ${wiiu_lisp} ${wiiu_t}/dev.lisp)
    xspe_eval_test(wiiu_low ${wiiu_lisp} ${wiiu_t}/low.lisp ${wiiu_t}/run.lisp)
    xspe_lower_test(wiiu_low ${wiiu_lisp} ${wiiu_t}/low.lisp)
endif()
if(XSPE_MACHINE STREQUAL "wiiu" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(wiiu_out ${CMAKE_CURRENT_BINARY_DIR}/wiiu)
        add_test(NAME wiiu_mkimg
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkwiiu.py
                ${wiiu_out}/test.rpx ${wiiu_out}/test.elf)
        set_tests_properties(wiiu_mkimg PROPERTIES FIXTURES_SETUP wiiu_mkimg)
        add_test(NAME wiiu_kit_rpx
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x10200000 ${wiiu_out}/test.rpx)
        set_tests_properties(wiiu_kit_rpx PROPERTIES FIXTURES_REQUIRED wiiu_mkimg
            PASS_REGULAR_EXPRESSION "size 64x48.*peek 10200000 70010201\npeek 10200004 CAFE0021\npeek 10200008 00000001\npeek 1020000C 00000003\npeek 10200010 12000000\npeek 10200014 600D600D")
        add_test(NAME wiiu_kit_elf
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x10200000 ${wiiu_out}/test.elf)
        set_tests_properties(wiiu_kit_elf PROPERTIES FIXTURES_REQUIRED wiiu_mkimg
            PASS_REGULAR_EXPRESSION "size 64x48.*peek 10200000 70010201\npeek 10200004 CAFE0021\npeek 10200008 00000001\npeek 1020000C 00000003\npeek 10200010 12000000\npeek 10200014 600D600D")
    endif()
endif()
