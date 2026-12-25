# SPDX-License-Identifier: GPL-3.0-or-later
# The Android arm64 target (src/sys/android/arm64 + src/os/android), in a build of it
# (XSPE_MACHINE=android/arm64 or short alias XSPE_MACHINE=arm64):
# - os_android_dev: standalone OS.ANDROID layer test with no guest ISA loaded;
# - android_dev: bionic TPIDR_EL0 TLS layout, brk/mmap/malloc allocators, Linux AArch64 SVC
#   syscalls, bionic HLE hooks and RGBA8888/RGB565 display pixel scan-out;
# - android_dex: what the DEX loader and executor run, and each thing they refuse, by its words;
# - android_low / lower_android_low: AArch64 EL0 program reads TPIDR_EL0 TLS, invokes Linux
#   AArch64 SVCs and bionic HLE thunks, presents a 64x48 RGBA8888 surface and exits cleanly;
# - android_kit_dyn / android_kit_exec: runs a synthetic ET_DYN shared library (with DT_RELA
#   R_AARCH64_RELATIVE/GLOB_DAT/JUMP_SLOT bionic relocations) and an ET_EXEC static ELF64
#   through the compiled kit.arm64.el0.hle binary.
if(XSPE_MACHINE_PATH STREQUAL "android/arm64")
    set(android_t ${CMAKE_CURRENT_LIST_DIR})
    set(os_android_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_ANDROID})
    set(android_lisp ${os_android_lisp} ${XSPE_A64} ${XSPE_ARM64})
    file(GLOB xspe_android_java_all CONFIGURE_DEPENDS ${PROJECT_SOURCE_DIR}/src/os/android/java/*.lisp)
    list(SORT xspe_android_java_all)
    xspe_eval_test(os_android_dev ${os_android_lisp} ${android_t}/os_dev.lisp)
    xspe_eval_test(android_apk ${os_android_lisp} ${android_t}/apk.lisp)
    xspe_eval_test(android_dev ${android_lisp} ${android_t}/dev.lisp)
    xspe_eval_test(android_dex ${os_android_lisp} ${android_t}/dex.lisp)
    xspe_eval_test(android_gles ${android_lisp} ${android_t}/gles.lisp)
    xspe_eval_test(android_java_load ${os_android_lisp} ${xspe_android_java_all} ${android_t}/java_load.lisp)
    xspe_eval_test(android_low ${android_lisp} ${android_t}/low.lisp ${android_t}/run.lisp)
    xspe_eval_test(android_vfs ${os_android_lisp} ${android_t}/vfs.lisp)
    xspe_eval_test(android_vk ${android_lisp} ${android_t}/vulkan.lisp)
    xspe_lower_test(android_low ${android_lisp} ${android_t}/low.lisp)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if((UNIX OR WIN32) AND Python3_Interpreter_FOUND)
        xspe_lower_run(lower_android_vfs android_vfs NO_ECL
            RUN ${Python3_EXECUTABLE} ${android_t}/vfs_run.py
            ONLY "^(PASS|FAIL):"
            GOLDEN ${android_t}/vfs_host.out
            ${os_android_lisp} ${android_t}/vfs_host.lisp)
    endif()
endif()
# Android arm64 SoC LLE test (EL3->EL1, 4 KiB MMU, GICv2, Generic Timer PPI 30, PL011 UART, ARM64 Image + FDT):
# runs in every build (uses XSPE_A64_A57 + src/dev/irq/gic + src/sys/android/arm64/lle/soc.lisp)
if(XSPE_A64_A57)
    set(android_lle_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB} ${XSPE_A64_A57}
        ${PROJECT_SOURCE_DIR}/src/dev/dev/package.lisp ${PROJECT_SOURCE_DIR}/src/dev/dev/dev.lisp ${XSPE_CORE_DEVREG}
        ${PROJECT_SOURCE_DIR}/src/dev/irq/gic/package.lisp ${PROJECT_SOURCE_DIR}/src/dev/irq/gic/gic.lisp
        ${PROJECT_SOURCE_DIR}/src/os/android/package.lisp ${PROJECT_SOURCE_DIR}/src/os/android/mem.lisp
        ${PROJECT_SOURCE_DIR}/src/os/android/present.lisp ${PROJECT_SOURCE_DIR}/src/os/android/apk.lisp
        ${PROJECT_SOURCE_DIR}/src/os/android/vfs.lisp ${PROJECT_SOURCE_DIR}/src/os/android/svc.lisp
        ${PROJECT_SOURCE_DIR}/src/os/android/dex.lisp ${PROJECT_SOURCE_DIR}/src/os/android/jni.lisp
        ${PROJECT_SOURCE_DIR}/src/os/android/vulkan.lisp ${PROJECT_SOURCE_DIR}/src/os/android/gles.lisp
        ${PROJECT_SOURCE_DIR}/src/os/android/loader.lisp
        ${PROJECT_SOURCE_DIR}/src/sys/android/arm64/package.lisp
        ${PROJECT_SOURCE_DIR}/src/sys/android/arm64/sched.lisp
        ${PROJECT_SOURCE_DIR}/src/sys/android/arm64/abi.lisp
        ${PROJECT_SOURCE_DIR}/src/sys/android/arm64/loop.lisp
        ${XSPE_CORE_DEVREG}
        ${PROJECT_SOURCE_DIR}/src/sys/android/arm64/lle/soc.lisp)
    xspe_eval_test(android_lle ${android_lle_lisp} ${CMAKE_CURRENT_LIST_DIR}/lle.lisp)
endif()
if(XSPE_MACHINE_PATH STREQUAL "android/arm64" AND TARGET ${XSPE_PREFIX} AND XSPE_KIT_RUNS)
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        set(android_out ${CMAKE_CURRENT_BINARY_DIR}/android)
        add_test(NAME android_mkbin
            COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_LIST_DIR}/mkbin.py
                ${android_out}/test_dyn.so ${android_out}/test_exec.elf
                ${android_out}/libfoo.so ${android_out}/test_need.elf ${android_out}/vfsroot
                ${android_out}/test_app.apk ${android_out}/test_bad_no_arm64.apk
                ${android_out}/test_jni.apk ${android_out}/test_vk.elf ${android_out}/test_gles.elf)
        set_tests_properties(android_mkbin PROPERTIES FIXTURES_SETUP android_mkbin)
        add_test(NAME android_kit_apk
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --peek 0x00100000 ${android_out}/test_app.apk)
        set_tests_properties(android_kit_apk PROPERTIES FIXTURES_REQUIRED android_mkbin
            PASS_REGULAR_EXPRESSION "run: the program ended.*peek 00100000 00004225\npeek 00100004 00000012\npeek 00100008 0000000B\npeek 0010000C 4C524F57\npeek 00100010 DEADBEEF\npeek 00100014 FFFFFFF7\npeek 00100018 FFFFFFF3\npeek 0010001C 600DA9C0")
        add_test(NAME android_kit_apk_refuse
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 1
                ${android_out}/test_bad_no_arm64.apk)
        set_tests_properties(android_kit_apk_refuse PROPERTIES FIXTURES_REQUIRED android_mkbin
            WILL_FAIL TRUE)
        add_test(NAME android_kit_dtneeded
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --vfs-root ${android_out}/vfsroot --peek 0x00100000 ${android_out}/test_need.elf)
        set_tests_properties(android_kit_dtneeded PROPERTIES FIXTURES_REQUIRED android_mkbin
            PASS_REGULAR_EXPRESSION "run: the program ended.*peek 00100000 00004225\npeek 00100004 00000012\npeek 00100008 0000000B\npeek 0010000C 4C524F57\npeek 00100010 CAFEBABE\npeek 00100014 FFFFFFF3\npeek 00100018 FFFFFFFE\npeek 0010001C 600DF00D")
        add_test(NAME android_kit_dyn
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x00100000 ${android_out}/test_dyn.so)
        set_tests_properties(android_kit_dyn PROPERTIES FIXTURES_REQUIRED android_mkbin
            PASS_REGULAR_EXPRESSION "size 64x48.*peek 00100000 01000000\npeek 00100004 D4E5F600\npeek 00100008 000003E8\npeek 0010000C 10000000\npeek 00100010 40000000\npeek 00100014 20000000\npeek 00100018 00401000\npeek 0010001C 600DA640")
        add_test(NAME android_kit_exec
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --peek 0x00100000 ${android_out}/test_exec.elf)
        set_tests_properties(android_kit_exec PROPERTIES FIXTURES_REQUIRED android_mkbin
            PASS_REGULAR_EXPRESSION "run: the program ended.*peek 00100000 01000000\npeek 00100004 D4E5F600\npeek 00100008 000003E8\npeek 0010000C 10000000\npeek 00100010 40000000\npeek 00100014 600DA640")
        add_test(NAME android_kit_gles
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x00100000 ${android_out}/test_gles.elf)
        set_tests_properties(android_kit_gles PROPERTIES FIXTURES_REQUIRED android_mkbin
            PASS_REGULAR_EXPRESSION "frame 1 hash 5CF4EC5143D562BA size 64x48.*peek 00100000 00010005\npeek 00100004 00230198\npeek 00100008 00030002\npeek 0010000C FFFF0000\npeek 00100010 FF00FFFF\npeek 00100014 00000001\npeek 00100018 00000000\npeek 0010001C 600D61E5")
        add_test(NAME android_kit_jni
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --peek 0x00100000 ${android_out}/test_jni.apk)
        set_tests_properties(android_kit_jni PROPERTIES FIXTURES_REQUIRED android_mkbin
            PASS_REGULAR_EXPRESSION "run: the program ended.*peek 00100000 00010006\npeek 00100004 00000001\npeek 00100008 00000001\npeek 0010000C 0000002F\npeek 00100010 00000004\npeek 00100014 21494E4A\npeek 00100018 55667788\npeek 0010001C 600D1A7A")
        add_test(NAME android_kit_vk
            COMMAND $<TARGET_FILE:${XSPE_PREFIX}> --headless --no-gpu --deterministic --frames 2
                --frame-hash 1 --peek 0x00100000 ${android_out}/test_vk.elf)
        set_tests_properties(android_kit_vk PROPERTIES FIXTURES_REQUIRED android_mkbin
            PASS_REGULAR_EXPRESSION "frame 1 hash A56E01AB7BAC62BA size 64x48.*peek 00100000 00403000\npeek 00100004 00000064\npeek 00100008 00220080\npeek 0010000C 00000000\npeek 00100010 00000002\npeek 00100014 00000000\npeek 00100018 00000000\npeek 0010001C 600D7E13")
    endif()
endif()
