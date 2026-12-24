# SPDX-License-Identifier: GPL-3.0-or-later
# The Android host (docs/android.md): the host rows' tokens and the level bands in script mode (no NDK); with
# XSPE_TEST_ANDROID_NDKS (a folder holding ndk-r10e, ndk-r14b, ndk-r23c, ndk-r30), the back ends built at the
# representative levels and the static x86 probes run (tests/android/levels.cmake), and the configure refusals.
add_test(NAME android_hostrow
    COMMAND ${CMAKE_COMMAND} -DSRC=${PROJECT_SOURCE_DIR} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/hostrow
        -P ${CMAKE_CURRENT_LIST_DIR}/hostrow.cmake)
set_tests_properties(android_hostrow PROPERTIES LABELS android)
# the Vulkan of a kit for Android: the NDK's sysroot's, not the building system's (cmake/androidapi.cmake)
add_test(NAME android_vulkan
    COMMAND ${CMAKE_COMMAND} -DSRC=${PROJECT_SOURCE_DIR} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/vulkan
        -P ${CMAKE_CURRENT_LIST_DIR}/vulkan.cmake)
set_tests_properties(android_vulkan PROPERTIES LABELS android)
# an app's folders (tools/ctil/resolute/android/state.c), which is plain POSIX: run on the building system
if(NOT WIN32)
    add_executable(android_state ${CMAKE_CURRENT_LIST_DIR}/state.c
        ${PROJECT_SOURCE_DIR}/tools/ctil/resolute/android/state.c)
    target_include_directories(android_state PRIVATE ${PROJECT_SOURCE_DIR}/tools/ctil/resolute/android)
    target_compile_options(android_state PRIVATE -std=c11 -O2 -Wall -Wextra -Werror)
    add_test(NAME android_state
        COMMAND ${CMAKE_COMMAND} -DPROG=$<TARGET_FILE:android_state> -DOUT=${CMAKE_CURRENT_BINARY_DIR}/android_state_dir
            -P ${CMAKE_CURRENT_LIST_DIR}/state.cmake)
    set_tests_properties(android_state PROPERTIES LABELS android)
endif()
# tools/android/apk.sh's refusals and its manifest (no SDK needed: it refuses before it looks for one, and the
# manifest's case gives it one that stops at its first tool)
add_test(NAME android_apk_refuse
    COMMAND ${CMAKE_COMMAND} -DSRC=${PROJECT_SOURCE_DIR} -DOUT=${CMAKE_CURRENT_BINARY_DIR}/apk_refuse
        -P ${CMAKE_CURRENT_LIST_DIR}/apk.cmake)
set_tests_properties(android_apk_refuse PROPERTIES LABELS android)

# tools/dexpar, the generator that wrote src/os/android/java: on Java sources tests/android/dexpar.lisp writes, its
# forms and its refusals by name; the Java classes it made from ScarletNX's Android framework read by ctil; and the
# short forms those are written in (src/os/android/defjava.lisp) expanded, some classes against their long forms
file(GLOB xspe_android_java CONFIGURE_DEPENDS ${PROJECT_SOURCE_DIR}/src/os/android/java/*.lisp)
add_test(NAME android_java_read COMMAND $<TARGET_FILE:ctil> @${xspe_ctil_optdir}/android_java_read.rsp
    --read ${xspe_android_java})
set_tests_properties(android_java_read PROPERTIES LABELS android)
set(xspe_android_java_lisp ${XSPE_CORE} ${XSPE_BUILD_LISP} ${XSPE_LIB}
    ${PROJECT_SOURCE_DIR}/src/os/android/package.lisp ${PROJECT_SOURCE_DIR}/src/os/android/defjava.lisp
    ${PROJECT_SOURCE_DIR}/tools/dexpar/diff.lisp)
xspe_eval_test(android_java_short ${xspe_android_java_lisp} ${CMAKE_CURRENT_LIST_DIR}/java_short.lisp)
# methods of those classes run, what they give against [JLS21]
xspe_eval_test(android_java_run ${xspe_android_java_lisp} ${CMAKE_CURRENT_LIST_DIR}/java_dex.lisp
    ${PROJECT_SOURCE_DIR}/src/os/android/java/android-content.lisp
    ${PROJECT_SOURCE_DIR}/src/os/android/java/android-database.lisp
    ${PROJECT_SOURCE_DIR}/src/os/android/java/android-icu.lisp
    ${PROJECT_SOURCE_DIR}/src/os/android/java/android-util.lisp
    ${PROJECT_SOURCE_DIR}/src/os/android/java/org-xmlpull.lisp ${CMAKE_CURRENT_LIST_DIR}/java_run.lisp)
set(xspe_dexpar)
foreach(f package lex parse types enter jdk attr emit bridge lower main forms)
    list(APPEND xspe_dexpar ${PROJECT_SOURCE_DIR}/tools/dexpar/${f}.lisp)
endforeach()
xspe_eval_test(android_dexpar ${xspe_android_java_lisp} ${xspe_dexpar} ${CMAKE_CURRENT_LIST_DIR}/dexpar.lisp)

set(XSPE_TEST_ANDROID_NDKS "" CACHE PATH "a folder holding ndk-r10e, ndk-r14b, ndk-r23c and ndk-r30, for the Android level tests")
set(XSPE_TEST_ANDROID_LD_LIBRARY_PATH "" CACHE PATH "LD_LIBRARY_PATH for the old NDKs' clang (libncurses.so.5)")
if(XSPE_TEST_ANDROID_NDKS)
    # a kit's configure below API 24, where the NDK has no libvulkan: vk refused, the raw hosts and sw with no Vulkan
    # of the building system's (tests/android/vkconfigure.cmake)
    add_test(NAME android_vulkan_configure
        COMMAND ${CMAKE_COMMAND} -DSRC=${PROJECT_SOURCE_DIR} -DNDK=${XSPE_TEST_ANDROID_NDKS}/ndk-r30
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/vkconfigure "-DGEN=${CMAKE_GENERATOR}" -DCC=${CMAKE_C_COMPILER}
            "-DCPM=${CPM_SOURCE_CACHE}" -P ${CMAKE_CURRENT_LIST_DIR}/vkconfigure.cmake)
    set_tests_properties(android_vulkan_configure PROPERTIES LABELS android)
    # a kit's wait host at API 35: auto leaves io_uring out and says why, explicit io_uring builds
    # (tests/android/waitconfigure.cmake)
    add_test(NAME android_wait_configure
        COMMAND ${CMAKE_COMMAND} -DSRC=${PROJECT_SOURCE_DIR} -DNDK=${XSPE_TEST_ANDROID_NDKS}/ndk-r30
            -DOUT=${CMAKE_CURRENT_BINARY_DIR}/waitconfigure "-DGEN=${CMAKE_GENERATOR}" -DCC=${CMAKE_C_COMPILER}
            "-DCPM=${CPM_SOURCE_CACHE}" -P ${CMAKE_CURRENT_LIST_DIR}/waitconfigure.cmake)
    set_tests_properties(android_wait_configure PROPERTIES LABELS android)
    add_test(NAME android_levels
        COMMAND ${CMAKE_COMMAND} -DSRC=${PROJECT_SOURCE_DIR} -DNDKS=${XSPE_TEST_ANDROID_NDKS}
            -DOUT=${CMAKE_BINARY_DIR}/android-levels -DLDPATH=${XSPE_TEST_ANDROID_LD_LIBRARY_PATH}
            -P ${CMAKE_CURRENT_LIST_DIR}/levels.cmake)
    set_tests_properties(android_levels PROPERTIES LABELS android)
    # configure refusals: name|cache arguments|the words the refusal must say
    set(refusals
        "aaudio_api25|-DXSPE_ANDROID_API=25 -DXSPE_ANDROID_ROOTED=OFF -DXSPE_AUDIO_HOST=aaudio|Android API 26 or later"
        "aaudio_rooted|-DXSPE_ANDROID_API=30 -DXSPE_ANDROID_ROOTED=ON -DXSPE_AUDIO_HOST=aaudio|an app"
        "tinyalsa_app|-DXSPE_ANDROID_API=30 -DXSPE_ANDROID_ROOTED=OFF -DXSPE_AUDIO_HOST=tinyalsa|a rooted device"
        "app_api16|-DXSPE_ANDROID_API=16 -DXSPE_ANDROID_ROOTED=OFF|below Android 5.0"
        "arm64_api19|-DXSPE_ANDROID_API=19 -DXSPE_ANDROID_ABI=arm64-v8a|arm64-v8a"
        "bad_cpu|-DXSPE_ANDROID_API=30 -DXSPE_ANDROID_CPU=not_a_real_cpu|XSPE_ANDROID_CPU=not_a_real_cpu"
        "bad_cpu_flag|-DXSPE_ANDROID_API=30 -DXSPE_ANDROID_CPU=-mcpu=cortex-a76|no leading")
    foreach(r IN LISTS refusals)
        string(REPLACE "|" ";" r "${r}")
        list(GET r 0 name)
        list(GET r 1 args)
        list(GET r 2 words)
        separate_arguments(args UNIX_COMMAND "${args}")
        set(dir ${CMAKE_BINARY_DIR}/android-refuse/${name})
        add_test(NAME android_refuse_${name}
            COMMAND ${CMAKE_COMMAND} -E env --unset=CMAKE_GENERATOR
                ${CMAKE_COMMAND} -S ${PROJECT_SOURCE_DIR} -B ${dir} -G Ninja -DXSPE_PLATFORM=android
                -DXSPE_ANDROID_NDK=${XSPE_TEST_ANDROID_NDKS}/ndk-r30 -DXSPE_MACHINE=subleq -DXSPE_WITH_VULKAN=OFF
                ${args} -DCTIL_OPTS=@${xspe_ctil_optdir}/android_refuse_${name}.rsp)
        set_tests_properties(android_refuse_${name} PROPERTIES LABELS android PASS_REGULAR_EXPRESSION "${words}")
    endforeach()
endif()
