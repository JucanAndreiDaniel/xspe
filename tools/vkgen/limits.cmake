# SPDX-License-Identifier: GPL-3.0-or-later
# limits.cmake: the Vulkan spec's required limits and features ->
# src/isa/vk/gen/limits.lisp (docs: src/isa/vk/README.md, "Limits").
#
#   cmake -DPROFILE=VP_LUNARG_minimum_requirements.json -DXML=vk.xml
#         -DPROFILES_VERSION=<tag> -DHEADERS_VERSION=<tag> -DOUT=limits.lisp -P limits.cmake
#
# The values come from Khronos's Vulkan-Profiles profile
# VP_LUNARG_minimum_requirements (one profile per core version, 1.0 to 1.4);
# the members, their C types and what kind of limit each is (vk.xml's
# limittype) from the registry. Only the structs listed below are covered.
cmake_minimum_required(VERSION 3.28)
include(${CMAKE_CURRENT_LIST_DIR}/../../cmake/vkprofile.cmake)

# the structs whose members become vk-feature / vk-limit names, in order (a
# name already taken by an earlier struct is skipped: the core 1.x structs
# come first, so a promoted member keeps its core struct)
set(feature_structs
    VkPhysicalDeviceFeatures VkPhysicalDeviceVulkan11Features VkPhysicalDeviceVulkan12Features
    VkPhysicalDeviceVulkan13Features VkPhysicalDeviceVulkan14Features
    VkPhysicalDeviceCustomBorderColorFeaturesEXT VkPhysicalDeviceDepthClipEnableFeaturesEXT
    VkPhysicalDeviceColorWriteEnableFeaturesEXT VkPhysicalDeviceProvokingVertexFeaturesEXT)
set(limit_structs
    VkPhysicalDeviceLimits VkPhysicalDeviceVulkan11Properties VkPhysicalDeviceVulkan12Properties
    VkPhysicalDeviceVulkan13Properties VkPhysicalDeviceVulkan14Properties
    VkPhysicalDeviceCustomBorderColorPropertiesEXT VkPhysicalDeviceProvokingVertexPropertiesEXT)

foreach(v PROFILE XML OUT PROFILES_VERSION HEADERS_VERSION)
    if(NOT ${v})
        message(FATAL_ERROR "limits.cmake: -D${v}=... is required")
    endif()
endforeach()

# ---- the profile: requirements per core version ----
file(READ "${PROFILE}" json)
string(JSON profiles GET "${json}" profiles)
string(JSON caps GET "${json}" capabilities)
string(JSON np LENGTH "${profiles}")
math(EXPR last "${np} - 1")
set(versions)
set(all_keys)
foreach(i RANGE ${last})
    string(JSON pname MEMBER "${profiles}" ${i})
    if(NOT pname MATCHES "^VP_LUNARG_minimum_requirements_")
        continue()
    endif()
    string(JSON api GET "${profiles}" ${pname} api-version)
    string(REGEX MATCH "^[0-9]+\\.[0-9]+" ver "${api}")
    list(APPEND versions ${ver})
    set(profile_of_${ver} ${pname})
    # the profile's capability blocks in order; a later block overrides
    string(JSON nc LENGTH "${profiles}" ${pname} capabilities)
    math(EXPR clast "${nc} - 1")
    set(keys_${ver})
    foreach(c RANGE ${clast})
        string(JSON cap GET "${profiles}" ${pname} capabilities ${c})
        if(NOT DEFINED done_${cap})
            string(JSON blk GET "${caps}" ${cap})
            xspe_vp_block("${blk}" cap_${cap})
            set(done_${cap} 1)
        endif()
        foreach(k ${cap_${cap}.keys})
            set(at_${ver}.${k} "${cap_${cap}.${k}}")
            list(APPEND keys_${ver} ${k})
        endforeach()
    endforeach()
    list(APPEND all_keys ${keys_${ver}})
endforeach()
list(REMOVE_DUPLICATES all_keys)
# versions in order (the profile lists them so; keep it explicit)
list(SORT versions COMPARE NATURAL)

# ---- the registry: members of the covered structs ----
file(READ "${XML}" xml)
set(names_taken)
set(lines_features)
set(lines_limits)
set(used_keys)
set(bit_types)

# the requirement list ("1.0" v "1.4" v2): the value at each version where it
# changes, for the profile key S.m (or its alias)
function(requirement out keys type)
    set(reqs)
    set(prev "\n")
    foreach(ver ${versions})
        set(have 0)
        foreach(k ${keys})
            if(DEFINED at_${ver}.${k})
                set(val "${at_${ver}.${k}}")
                set(have 1)
                break()
            endif()
        endforeach()
        if(NOT have)
            continue()
        endif()
        if(NOT val STREQUAL prev)
            lisp_value(lv "${val}" "${type}")
            string(APPEND reqs " \"${ver}\" ${lv}")
            set(prev "${val}")
        endif()
    endforeach()
    string(STRIP "${reqs}" reqs)
    set(${out} "${reqs}" PARENT_SCOPE)
endfunction()

# a value as Lisp: numbers (a float type gets a decimal point), t/nil, a list
# for an array, the bit names of a bitmask as their integer
function(lisp_value out val type)
    if(type MATCHES "Flags$")
        string(REGEX REPLACE "Flags$" "FlagBits" bits "${type}")
        set(mask 0)
        foreach(b ${val})
            if(NOT DEFINED bit_${b})
                message(FATAL_ERROR "limits.cmake: no bit ${b} of ${bits}")
            endif()
            math(EXPR mask "${mask} | (1 << ${bit_${b}})")
        endforeach()
        set(${out} ${mask} PARENT_SCOPE)
        return()
    endif()
    set(res)
    foreach(e ${val})
        if(type STREQUAL "float" AND e MATCHES "^-?[0-9]+$")
            set(e "${e}.0")
        endif()
        list(APPEND res "${e}")
    endforeach()
    list(LENGTH res n)
    if(n GREATER 1)
        list(JOIN res " " res)
        set(res "(${res})")
    endif()
    set(${out} "${res}" PARENT_SCOPE)
endfunction()

# the bits of a FlagBits type: from its enums block and from extensions
function(load_bits bits)
    string(FIND "${xml}" "<enums name=\"${bits}\"" at)
    if(at LESS 0)
        message(FATAL_ERROR "limits.cmake: no enums ${bits} in ${XML}")
    endif()
    string(SUBSTRING "${xml}" ${at} -1 rest)
    string(FIND "${rest}" "</enums>" end)
    string(SUBSTRING "${rest}" 0 ${end} block)
    string(REGEX MATCHALL "<enum [^>]*bitpos=\"[0-9]+\"[^>]*>" es "${block}")
    string(REGEX MATCHALL "<enum [^>]*extends=\"${bits}\"[^>]*>" ext "${xml}")
    set(table)
    foreach(e ${es} ${ext})
        if(NOT e MATCHES "bitpos=\"([0-9]+)\"")
            continue()
        endif()
        set(pos ${CMAKE_MATCH_1})
        string(REGEX MATCH " name=\"([A-Z0-9_]+)\"" _ "${e}")
        set(name ${CMAKE_MATCH_1})
        if(NOT DEFINED bit_${name})
            set(bit_${name} ${pos} PARENT_SCOPE)
            set(bit_${name} ${pos})
            math(EXPR v "1 << ${pos}")
            string(APPEND table " (\"${name}\" ${v})")
        endif()
    endforeach()
    set(bits_line_${bits} "(defvkbits \"${bits}\"${table})" PARENT_SCOPE)
endfunction()

foreach(struct ${feature_structs} ${limit_structs})
    string(FIND "${xml}" "<type category=\"struct\" name=\"${struct}\"" at)
    if(at LESS 0)
        message(FATAL_ERROR "limits.cmake: no struct ${struct} in ${XML}")
    endif()
    string(SUBSTRING "${xml}" ${at} -1 rest)
    string(FIND "${rest}" "\n        </type>" end)
    string(SUBSTRING "${rest}" 0 ${end} block)
    string(REGEX MATCHALL "<member[^\n]*</member>" members "${block}")
    list(FIND feature_structs ${struct} is_feature)
    foreach(m ${members})
        if(NOT m MATCHES "<type>([A-Za-z0-9_]+)</type>(\\*?)[ \t]*<name( alias=\"([A-Za-z0-9_]+)(::([A-Za-z0-9_]+))?\")?>([A-Za-z0-9_]+)</name>(\\[([^]]*)\\])?")
            message(FATAL_ERROR "limits.cmake: cannot read ${struct}: ${m}")
        endif()
        set(type ${CMAKE_MATCH_1})
        set(ptr "${CMAKE_MATCH_2}")
        set(akeys)
        if(CMAKE_MATCH_6)
            set(akeys ${CMAKE_MATCH_4}.${CMAKE_MATCH_6})
        endif()
        set(member ${CMAKE_MATCH_7})
        set(dim "${CMAKE_MATCH_9}")
        set(limittype)
        if(m MATCHES "limittype=\"([a-z,]+)\"")
            set(limittype ${CMAKE_MATCH_1})
        endif()
        if(member STREQUAL "sType" OR member STREQUAL "pNext" OR ptr)
            continue()
        endif()
        set(count 1)
        if(dim)
            if(NOT dim MATCHES "^[0-9]+$")
                continue()          # UUIDs, names: not limits
            endif()
            set(count ${dim})
        endif()
        if(is_feature GREATER -1)
            if(NOT type STREQUAL "VkBool32")
                continue()
            endif()
            set(kind feature)
        elseif(limittype MATCHES "^(max|bits)")
            set(kind :min)          # the spec's value is a minimum: a device has at least it
        elseif(limittype MATCHES "^min")
            set(kind :max)          # the spec's value is a maximum (an alignment): at most it
        elseif(limittype STREQUAL "range")
            set(kind :range)        # (lo hi): a device's range covers the spec's
        elseif(limittype STREQUAL "bitmask")
            set(kind :subset)       # a device has at least the spec's bits
        else()
            continue()              # exact, noauto, struct: not a limit to rely on
        endif()
        xspe_vk_lisp_name(lname ${member})
        if(lname IN_LIST names_taken)
            continue()
        endif()
        list(APPEND names_taken ${lname})
        if(kind STREQUAL ":subset")
            string(REGEX REPLACE "Flags$" "FlagBits" bits "${type}")
            if(NOT bits IN_LIST bit_types)
                list(APPEND bit_types ${bits})
                load_bits(${bits})
            endif()
        endif()
        set(keys ${struct}.${member} ${akeys})
        list(APPEND used_keys ${keys})
        requirement(reqs "${keys}" "${type}")
        if(kind STREQUAL "feature")
            list(APPEND lines_features "(defvkfeature ${lname} \"${struct}\" \"${member}\" (${reqs}))")
        else()
            list(APPEND lines_limits "(defvklimit ${lname} ${kind} \"${struct}\" \"${member}\" \"${type}\" ${count} (${reqs}))")
        endif()
    endforeach()
endforeach()

# what the profile requires that no covered struct holds
set(uncovered)
foreach(k ${all_keys})
    if(NOT k IN_LIST used_keys)
        list(APPEND uncovered ${k})
    endif()
endforeach()

file(SHA256 "${PROFILE}" profile_sha)
set(o ";;;; limits.lisp - the Vulkan spec's required limits and features (generated, do not edit).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Generated by tools/vkgen/limits.cmake from Khronos's Vulkan-Profiles
;;;; profiles/LunarG/VP_LUNARG_minimum_requirements.json (${PROFILES_VERSION},
;;;; SHA-256 ${profile_sha})
;;;; and registry/vk.xml (Vulkan-Headers ${HEADERS_VERSION}). The profile and the
;;;; registry are Copyright The Khronos Group Inc., Apache-2.0 (the registry
;;;; Apache-2.0 OR MIT). Regenerate with cmake -DXSPE_REGEN=ON (target vk_limits_gen).
;;;;
;;;; (defvklimit name kind \"Struct\" \"member\" \"C type\" count (\"version\" value ...))
;;;;   kind :min    the spec's value is a minimum (maxPushConstantsSize): a device has >=
;;;;        :max    the spec's value is a maximum (minUniformBufferOffsetAlignment): <=
;;;;        :range  (lo hi): a device's range contains the spec's
;;;;        :subset a bitmask (the integer of its bits): a device has those bits at least
;;;; (defvkfeature name \"Struct\" \"member\" (\"version\" t ...))
;;;;   the core versions that require the feature; () for an optional one
;;;; The requirement at a version is the last entry at or below it.
;;;; (defvkbits \"FlagBits\" (\"BIT\" value) ...)  the bits of the :subset limits
;;;;
;;;; Profiles: ")
foreach(ver ${versions})
    string(APPEND o "${profile_of_${ver}} ")
endforeach()
string(APPEND o "\n;;;; Required by the profile but not covered here (no struct of the list in\n;;;; tools/vkgen/limits.cmake, or not a limit):")
set(col 100)
foreach(k ${uncovered})
    string(LENGTH "${k}" kl)
    math(EXPR col "${col} + ${kl} + 1")
    if(col GREATER 78)
        string(APPEND o "\n;;;;  ")
        math(EXPR col "5 + ${kl}")
    endif()
    string(APPEND o " ${k}")
endforeach()
string(APPEND o "\n\n(in-package :isa.vk)\n\n")
foreach(b ${bit_types})
    string(APPEND o "${bits_line_${b}}\n")
endforeach()
string(APPEND o "\n;; limits (properties)\n")
foreach(l ${lines_limits})
    string(APPEND o "${l}\n")
endforeach()
string(APPEND o "\n;; features\n")
foreach(l ${lines_features})
    string(APPEND o "${l}\n")
endforeach()
file(WRITE "${OUT}" "${o}")
list(LENGTH lines_limits nl)
list(LENGTH lines_features nf)
message(STATUS "${OUT}: ${nl} limits, ${nf} features")
