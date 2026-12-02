# SPDX-License-Identifier: GPL-3.0-or-later
# The Vulkan driver bans (src/isa/vk/bans.txt, cmake/vkbans.cmake), through ctil only:
#   1. src/isa/vk/bans.txt reads whole, and its lines print with the kind xspe gives each key
#   2. the lines of tests/isa/vk/bans-test.txt that hold for drivers, versions, GPUs and systems given by hand
#   3. a malformed table, and a malformed XSPE_VK_DRIVER, fail with the line and the value
#   4. a build whose driver an off line names, and one whose driver no line names (vkdevice.cmake MODE=spec with
#      DRIVER radv 26.2.6 and radv 22.0.0): the feature is absent, the limit the spec's, the format featureless,
#      the dynamic state and the command in no plan, the instructions unpriced (the matcher's 1000000); the warn
#      and prefer lines change nothing; vklimits.h says the same (bans.lisp)
#
#   cmake -DCTIL=... -DSRC=<source tree> -DT=<this dir> -DOUT=<dir> "-DLISP=<core;spirv;vk;isel files>"
#         -DEXPECTED=tests/golden/vk_bans.out [-DACCEPT=ON] -DBIN=... -P bans.cmake
include(${CMAKE_CURRENT_LIST_DIR}/../../goldcmp.cmake)
include(${SRC}/cmake/vkbans.cmake)
file(MAKE_DIRECTORY ${OUT})
set(report "")

# 1. the table
xspe_vk_bans_read(${SRC}/src/isa/vk/bans.txt real)
string(APPEND report "src/isa/vk/bans.txt: ${real.count} lines\n")
set(xspe_vk_ban_features)
set(xspe_vk_ban_limits)
file(STRINGS ${SRC}/src/isa/vk/gen/limits.lisp spec_lines REGEX "^\\(defvk(feature|limit) ")
foreach(l ${spec_lines})
    if(l MATCHES "^\\(defvkfeature [^ ]+ \"[^\"]+\" \"([^\"]+)\"")
        list(APPEND xspe_vk_ban_features ${CMAKE_MATCH_1})
    elseif(l MATCHES "^\\(defvklimit [^ ]+ :[a-z]+ \"[^\"]+\" \"([^\"]+)\"")
        list(APPEND xspe_vk_ban_limits ${CMAKE_MATCH_1})
    endif()
endforeach()
set(kinds "")
math(EXPR last "${real.count} - 1")
foreach(i RANGE ${last})
    xspe_vk_ban_kind("${real.${i}.key}" ${SRC} kind name)
    string(APPEND kinds "  ${real.${i}.line} ${real.${i}.key} ${real.${i}.action} ${real.${i}.driver}: ${kind} ${name}\n")
endforeach()
string(APPEND report "${kinds}")

# 2. matching, against the test table
xspe_vk_bans_read(${T}/bans-test.txt t)
function(holding label name version device system)
    if(name STREQUAL "*")
        set(raw 0)
    else()
        xspe_vk_ban_version(raw ${name} "${version}")
        if(raw_error)
            message(FATAL_ERROR "${label}: ${raw_error}")
        endif()
    endif()
    set(lines "")
    math(EXPR last "${t.count} - 1")
    foreach(i RANGE ${last})
        xspe_vk_ban_holds(t ${i} "${name}" "${raw}" "${device}" "${system}" h)
        if(h)
            string(APPEND lines " ${t.${i}.line}:${t.${i}.key}")
        endif()
    endforeach()
    xspe_vk_driver_version_text(${name} ${raw} back)
    if(device STREQUAL "")
        set(device "none")
    endif()
    set(report "${report}${label} (${name} ${back}, device ${device}, ${system}):${lines}\n" PARENT_SCOPE)
endfunction()
holding("RADV at the bound" radv 23.0.0 "" linux)
holding("RADV below it" radv 22.3.7 "" linux)
holding("RADV on the GPU listed" radv 22.0.0 29663 linux)
holding("RADV in the range" radv 22.0.0 29696 linux)
holding("RADV past the range" radv 22.0.0 30000 linux)
holding("NVIDIA below its bound" nvidia 580.119.01 "" linux)
holding("NVIDIA at its bound" nvidia 580.119.02 "" linux)
holding("Qualcomm inside a range" qualcomm 512.677 "" android)
holding("Qualcomm at the range's end" qualcomm 512.680 "" android)
holding("lavapipe on Android" lavapipe 26.2.6 "" android)
holding("Intel's last two numbers" intel-windows 27.20.100.9684 "" windows)
holding("Intel's past them" intel-windows 100.9685 "" windows)
holding("MoltenVK after its bound" moltenvk 1.2.12 "" macos)
holding("MoltenVK at it" moltenvk 1.2.11 "" macos)

# 3. errors: each table's first error, and XSPE_VK_DRIVER's
# a FATAL_ERROR's text from a child cmake's stderr, its lines joined (cmake wraps it)
function(error_text out err)
    string(REGEX REPLACE ".*CMake Error[^\n]*\n *" "" why "${err}")
    string(REGEX REPLACE "\n *Call Stack.*" "" why "${why}")
    string(REGEX REPLACE "[ \n]+" " " why "${why}")
    string(STRIP "${why}" why)
    set(${out} "${why}" PARENT_SCOPE)
endfunction()
set(bad_header "key | action | driver | versions | system | devices | breaks | source | retest | checked | override")
set(bads
    "${bad_header}\nVK_EXT_a | off | radv | * | any | *\n"
    "${bad_header}\nVK_EXT_a | ban | radv | * | any | * | x | y | new:headless: z | never | -\n"
    "${bad_header}\nVK_EXT_a | off | radeon | * | any | * | x | y | new:headless: z | never | -\n"
    "${bad_header}\nVK_EXT_a | off | radv | < 23 | any | * | x | y | new:headless: z | never | -\n"
    "${bad_header}\nVK_EXT_a | off | radv | < 23.0.0 >= 24.0.0 | any | * | x | y | new:headless: z | never | -\n"
    "${bad_header}\nVK_EXT_a | off | radv | >= 24.0.0 < 23.0.0 | any | * | x | y | new:headless: z | never | -\n"
    "${bad_header}\nVK_EXT_a | off | * | >= 24.0.0 | any | * | x | y | new:headless: z | never | -\n"
    "${bad_header}\nVK_EXT_a | off | radv | * | linux, haiku | * | x | y | new:headless: z | never | -\n"
    "${bad_header}\nVK_EXT_a | off | radv | * | any | 0x73DF | x | y | new:headless: z | never | -\n"
    "${bad_header}\nVK_EXT_a | off | radv | * | any | * | - | y | new:headless: z | never | -\n"
    "${bad_header}\nVK_EXT_a | off | radv | * | any | * | x | y | new:headless: z | 2026-12 | -\n"
    "${bad_header}\nVK_EXT_a | warn | radv | * | any | * | x | y | new:headless: z | never | a=1\n"
    "${bad_header}\nVK EXT a | off | radv | * | any | * | x | y | new:headless: z | never | -\n"
    "key | action | driver\nVK_EXT_a | off | radv\n")
set(n 0)
foreach(b IN LISTS bads)
    math(EXPR n "${n} + 1")
    file(WRITE ${OUT}/bad-${n}.txt "# a malformed table\n${b}")
    execute_process(COMMAND ${CMAKE_COMMAND} -DT=${OUT}/bad-${n}.txt -DSRC=${SRC} -P ${T}/banread.cmake
        RESULT_VARIABLE rc ERROR_VARIABLE err OUTPUT_QUIET)
    error_text(why "${err}")
    if(rc EQUAL 0 OR NOT why MATCHES "^bad-${n}\\.txt(:[0-9]+:| has no header)")
        message(FATAL_ERROR "the malformed table bad-${n}.txt was read (${rc}): ${err}")
    endif()
    string(APPEND report "${why}\n")
endforeach()
foreach(d "foo 1.0" "radv 1" "radv")
    execute_process(COMMAND ${CMAKE_COMMAND} -DMODE=spec -DSPEC=${SRC}/src/isa/vk/gen/limits.lisp -DAPI=1.3 -DPREFIX=kit
            -DOUT=${OUT}/bad-driver -DTABLE=${T}/bans-test.txt -DSRC=${SRC} -DSYSTEM=Linux "-DDRIVER=${d}"
            -P ${SRC}/cmake/vkdevice.cmake
        RESULT_VARIABLE rc ERROR_VARIABLE err OUTPUT_QUIET)
    error_text(why "${err}")
    if(rc EQUAL 0 OR NOT why MATCHES "XSPE_VK_DRIVER=\"${d}\"")
        message(FATAL_ERROR "XSPE_VK_DRIVER=\"${d}\" was taken (${rc}): ${err}")
    endif()
    string(APPEND report "${why}\n")
endforeach()

# 4. the effects: a matching driver and one no line names
foreach(case "radv 26.2.6" "radv 22.0.0")
    string(REPLACE " " "-" dir "${case}")
    execute_process(COMMAND ${CMAKE_COMMAND} -DMODE=spec -DSPEC=${SRC}/src/isa/vk/gen/limits.lisp -DAPI=1.3 -DPREFIX=kit
            -DOUT=${OUT}/${dir} -DTABLE=${T}/bans-test.txt -DSRC=${SRC} -DSYSTEM=Linux "-DDRIVER=${case}" -DSAY=ON
            -P ${SRC}/cmake/vkdevice.cmake
        RESULT_VARIABLE rc OUTPUT_VARIABLE said ERROR_VARIABLE err)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "vkdevice.cmake with DRIVER=${case} failed (${rc}): ${err}")
    endif()
    string(REGEX REPLACE "-- Vulkan limits: wrote [^\n]*\n" "" said "${said}")
    string(APPEND report "XSPE_VK_DRIVER=\"${case}\":\n${said}")
    set(lisp)
    foreach(f ${LISP})
        if(f MATCHES "/vklimits\\.lisp$")
            list(APPEND lisp ${OUT}/${dir}/vklimits.lisp)
        else()
            list(APPEND lisp ${f})
        endif()
    endforeach()
    execute_process(COMMAND ${CTIL} --eval ${lisp} ${T}/bans.lisp OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "ctil --eval with ${case}'s bans failed (${rc}): ${e}")
    endif()
    string(APPEND report "${o}")
    # vklimits.h: the feature, and the extensions the presenter does not enable
    file(STRINGS ${OUT}/${dir}/vklimits.h h REGEX "FEATURE_SAMPLER_MIRROR_CLAMP_TO_EDGE |MAX_PUSH_CONSTANTS_SIZE |BANNED_EXTENSIONS")
    foreach(l ${h})
        string(APPEND report "vklimits.h: ${l}\n")
    endforeach()
endforeach()

# 5. a device (tests/isa/vk/bans-device.json: RADV 26.2.6, deviceID 0x73df), as it is and with driverVersion 22.0.0:
# its own driver from vulkaninfo's JSON, and what only a device has to lose, an extension and a limit above the spec's
file(READ ${T}/bans-device.json json)
math(EXPR old "(22 << 22) | (0 << 12) | 0")
string(JSON json SET "${json}" capabilities device properties VkPhysicalDeviceProperties driverVersion ${old})
file(WRITE ${OUT}/bans-device-22.json "${json}")
foreach(dev "${T}/bans-device.json" "${OUT}/bans-device-22.json")
    get_filename_component(dir ${dev} NAME_WE)
    execute_process(COMMAND ${CMAKE_COMMAND} -DMODE=device -DJSON=${dev} -DSPEC=${SRC}/src/isa/vk/gen/limits.lisp
            -DAPI=1.3 -DPREFIX=kit -DOUT=${OUT}/${dir} -DTABLE=${T}/bans-test.txt -DSRC=${SRC} -DSYSTEM=Linux -DSAY=ON
            -P ${SRC}/cmake/vkdevice.cmake
        RESULT_VARIABLE rc OUTPUT_VARIABLE said ERROR_VARIABLE err)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "vkdevice.cmake with JSON=${dev} failed (${rc}): ${err}")
    endif()
    string(REGEX REPLACE "-- Vulkan limits: wrote [^\n]*\n" "" said "${said}")
    string(REPLACE "${OUT}/" "<out>/" said "${said}")
    string(APPEND report "${said}")
    set(lisp)
    foreach(f ${LISP})
        if(f MATCHES "/vklimits\\.lisp$")
            list(APPEND lisp ${OUT}/${dir}/vklimits.lisp)
        else()
            list(APPEND lisp ${f})
        endif()
    endforeach()
    execute_process(COMMAND ${CTIL} --eval ${lisp} ${T}/bans-device.lisp OUTPUT_VARIABLE o ERROR_VARIABLE e RESULT_VARIABLE rc)
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "ctil --eval with the device of ${dev} failed (${rc}): ${e}")
    endif()
    string(APPEND report "${o}")
    file(STRINGS ${OUT}/${dir}/vklimits.h h REGEX "MAX_PUSH_CONSTANTS_SIZE |EXTENSION_KHR_PUSH_DESCRIPTOR|BANNED_EXTENSIONS")
    foreach(l ${h})
        string(APPEND report "vklimits.h: ${l}\n")
    endforeach()
endforeach()

# 6. vkbansdiff.cmake against a ScarletNX table with one ban changed, one gone and one new: it prints each, and
# writes neither file
file(READ ${T}/bans-test.txt t_text)
string(REPLACE "OpFAdd | warn | radv | >= 23.0.0 | any | * | a warning: nothing changes"
    "OpFAdd | off | radv | >= 23.0.0 | any | * | broken after all" theirs "${t_text}")
string(REGEX REPLACE "\nClipDistance [^\n]*" "" theirs "${theirs}")
string(APPEND theirs "OpSRem | off | turnip | * | any | * | a ban only ScarletNX has | test | new:headless: none | never | -\n")
file(WRITE ${OUT}/scarletnx-bans.txt "${theirs}")
file(SHA256 ${T}/bans-test.txt before_ours)
file(SHA256 ${OUT}/scarletnx-bans.txt before_theirs)
execute_process(COMMAND ${CMAKE_COMMAND} -DXSPE=${T}/bans-test.txt -DTABLE=${OUT}/scarletnx-bans.txt
        -P ${SRC}/cmake/vkbansdiff.cmake
    RESULT_VARIABLE rc OUTPUT_VARIABLE o ERROR_VARIABLE e)
file(SHA256 ${T}/bans-test.txt after_ours)
file(SHA256 ${OUT}/scarletnx-bans.txt after_theirs)
if(NOT rc EQUAL 0 OR NOT before_ours STREQUAL after_ours OR NOT before_theirs STREQUAL after_theirs)
    message(FATAL_ERROR "vkbansdiff.cmake failed (${rc}) or wrote a table: ${e}")
endif()
string(REPLACE "${OUT}/" "<out>/" e "${e}")
string(APPEND report "vkbansdiff.cmake:\n${o}${e}")

golden_check("${report}" ${EXPECTED})
message("${report}")
