# SPDX-License-Identifier: GPL-3.0-or-later
# Machine and OS-layer discovery (docs/machines.md, src/os/README.md).
#
# Supports both 1-level machines (src/sys/<board>/machine.cmake) and 2-level
# family machines (src/sys/<family>/<board>/machine.cmake), plus unique short
# aliases (-DXSPE_MACHINE=<board> resolving to src/sys/<family>/<board>), and
# ISA-parametric OS/HLE layers under src/os/<os>/.
include_guard(GLOBAL)

if(NOT DEFINED XSPE_OS_DIR)
    get_filename_component(_xspe_machine_repo_root "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)
    set(XSPE_OS_DIR "${_xspe_machine_repo_root}/src/os")
endif()

# xspe_resolve_machine(<sys_dir> <spec> [PREFIX <var_prefix>] [QUIET])
#
# Resolves <spec> against <sys_dir> and sets in the caller's scope (default
# PREFIX = XSPE_MACHINE):
#   <PREFIX>_PATH    relative path under src/sys (e.g. ps3 or mac/quadra800)
#   <PREFIX>_DIR     absolute machine directory (<sys_dir>/<PATH>)
#   <PREFIX>_CMAKE   absolute path to machine.cmake (<DIR>/machine.cmake)
#   <PREFIX>_ID      flat C/Lisp/binary-safe identifier (<board> when unique
#                    across src/sys, or <family>_<board> when another machine
#                    shares <board>)
#   <PREFIX>_FAMILY  family folder for 2-level machines, empty for 1-level
#   <PREFIX>_BOARD   leaf board folder name
#   <PREFIX>_ALIAS   ON when resolved from a short alias <board> -> <family>/<board>
function(xspe_resolve_machine sys_dir spec)
    cmake_parse_arguments(PARSE_ARGV 2 RM "QUIET" "PREFIX" "")
    if(NOT RM_PREFIX)
        set(RM_PREFIX XSPE_MACHINE)
    endif()
    if(spec STREQUAL "")
        message(FATAL_ERROR "XSPE_MACHINE is empty: name a machine under src/sys/<machine> or src/sys/<family>/<board>")
    endif()
    if(spec MATCHES "^/" OR spec MATCHES "/$" OR spec MATCHES "//")
        message(FATAL_ERROR "XSPE_MACHINE=${spec}: invalid machine name (expected <machine> or <family>/<board>)")
    endif()
    string(REPLACE "/" ";" _segs "${spec}")
    list(LENGTH _segs _nseg)
    if(_nseg GREATER 2)
        message(FATAL_ERROR "XSPE_MACHINE=${spec}: too many path levels (expected src/sys/<machine> or src/sys/<family>/<board>)")
    endif()
    foreach(_seg IN LISTS _segs)
        if(_seg STREQUAL "." OR _seg STREQUAL ".." OR NOT _seg MATCHES "^[A-Za-z0-9][A-Za-z0-9_-]*$")
            message(FATAL_ERROR "XSPE_MACHINE=${spec}: invalid machine name segment '${_seg}' (expected <machine> or <family>/<board>)")
        endif()
    endforeach()

    set(_alias OFF)
    if(_nseg EQUAL 2)
        list(GET _segs 0 _family)
        list(GET _segs 1 _board)
        set(_rel "${_family}/${_board}")
        if(NOT EXISTS "${sys_dir}/${_rel}/machine.cmake")
            message(FATAL_ERROR "XSPE_MACHINE=${spec}: no src/sys/${_rel}/machine.cmake")
        endif()
    else()
        set(_board "${spec}")
        set(_family "")
        if(EXISTS "${sys_dir}/${_board}/machine.cmake")
            set(_rel "${_board}")
        else()
            file(GLOB _matches RELATIVE "${sys_dir}" "${sys_dir}/*/${_board}/machine.cmake")
            list(SORT _matches)
            list(LENGTH _matches _nmatch)
            if(_nmatch EQUAL 0)
                message(FATAL_ERROR "XSPE_MACHINE=${spec}: no src/sys/${spec}/machine.cmake (nor src/sys/*/${spec}/machine.cmake)")
            elseif(_nmatch GREATER 1)
                set(_choices)
                foreach(_m IN LISTS _matches)
                    get_filename_component(_c "${_m}" DIRECTORY)
                    list(APPEND _choices "${_c}")
                endforeach()
                list(JOIN _choices ", " _choices_text)
                message(FATAL_ERROR "XSPE_MACHINE=${spec} is ambiguous: multiple families define '${spec}' (${_choices_text}); "
                    "specify -DXSPE_MACHINE=<family>/<board>")
            endif()
            list(GET _matches 0 _m)
            get_filename_component(_rel "${_m}" DIRECTORY)
            get_filename_component(_family "${_rel}" DIRECTORY)
            set(_alias ON)
            if(NOT RM_QUIET)
                get_property(_reported GLOBAL PROPERTY "XSPE_MACHINE_ALIAS_REPORTED_${spec}")
                if(NOT _reported)
                    set_property(GLOBAL PROPERTY "XSPE_MACHINE_ALIAS_REPORTED_${spec}" TRUE)
                    message(STATUS "XSPE_MACHINE=${spec}: resolved short alias to src/sys/${_rel}")
                endif()
            endif()
        endif()
    endif()

    if(_family STREQUAL "")
        set(_id "${_board}")
    else()
        set(_same_board)
        if(EXISTS "${sys_dir}/${_board}/machine.cmake")
            list(APPEND _same_board "${_board}")
        endif()
        file(GLOB _l2_same RELATIVE "${sys_dir}" "${sys_dir}/*/${_board}/machine.cmake")
        list(APPEND _same_board ${_l2_same})
        list(LENGTH _same_board _same_count)
        if(_same_count GREATER 1)
            set(_id "${_family}_${_board}")
        else()
            set(_id "${_board}")
        endif()
    endif()

    set(${RM_PREFIX}_PATH "${_rel}" PARENT_SCOPE)
    set(${RM_PREFIX}_DIR "${sys_dir}/${_rel}" PARENT_SCOPE)
    set(${RM_PREFIX}_CMAKE "${sys_dir}/${_rel}/machine.cmake" PARENT_SCOPE)
    set(${RM_PREFIX}_ID "${_id}" PARENT_SCOPE)
    set(${RM_PREFIX}_FAMILY "${_family}" PARENT_SCOPE)
    set(${RM_PREFIX}_BOARD "${_board}" PARENT_SCOPE)
    set(${RM_PREFIX}_ALIAS "${_alias}" PARENT_SCOPE)
endfunction()

# xspe_discover_machines(<out_var> <sys_dir>)
#
# Returns a sorted list of relative machine paths under <sys_dir>, covering
# both 1-level (<board>) and 2-level (<family>/<board>) machines.
function(xspe_discover_machines out_var sys_dir)
    file(GLOB _l1 RELATIVE "${sys_dir}" "${sys_dir}/*/machine.cmake")
    file(GLOB _l2 RELATIVE "${sys_dir}" "${sys_dir}/*/*/machine.cmake")
    set(_out)
    foreach(_m IN LISTS _l1 _l2)
        get_filename_component(_rel "${_m}" DIRECTORY)
        list(APPEND _out "${_rel}")
    endforeach()
    list(SORT _out)
    set(${out_var} "${_out}" PARENT_SCOPE)
endfunction()

# xspe_os_dir(<out_var> <os_name>)
#
# Resolves and validates an ISA-parametric OS/HLE layer directory under
# XSPE_OS_DIR (src/os/<os_name>).
function(xspe_os_dir out_var os_name)
    if(NOT os_name MATCHES "^[A-Za-z0-9][A-Za-z0-9_-]*$")
        message(FATAL_ERROR "xspe_os_dir: invalid OS layer name '${os_name}' (expected src/os/<os>)")
    endif()
    set(_base "${XSPE_OS_DIR}")
    if(NOT _base)
        get_filename_component(_repo "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)
        set(_base "${_repo}/src/os")
    endif()
    set(_dir "${_base}/${os_name}")
    if(NOT IS_DIRECTORY "${_dir}")
        message(FATAL_ERROR "xspe_os_dir(${os_name}): no OS/HLE layer directory at src/os/${os_name}")
    endif()
    set(${out_var} "${_dir}" PARENT_SCOPE)
endfunction()

# xspe_area_added(<out_var> <before_var> <now_var> <form>...)
#
# The files that an area appended to the list <before_var>, which is <now_var> since: those that no area before it had,
# and each <form> that it names (the file of a form that many areas use: src/core/devreg.lisp), also when an area before
# it named that one too. A test loads core and one area, and needs the form then.
function(xspe_area_added out_var before_var now_var)
    set(_added ${${now_var}})
    list(REMOVE_ITEM _added ${${before_var}})
    list(LENGTH ${before_var} _had)
    list(LENGTH ${now_var} _has)
    if(_has GREATER _had)
        list(SUBLIST ${now_var} ${_had} -1 _named)
        foreach(_form ${ARGN})
            if(_form IN_LIST _named AND NOT _form IN_LIST _added)
                list(PREPEND _added ${_form})
            endif()
        endforeach()
    endif()
    set(${out_var} ${_added} PARENT_SCOPE)
endfunction()
