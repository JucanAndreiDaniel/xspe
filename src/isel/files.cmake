# SPDX-License-Identifier: GPL-3.0-or-later
# The generic matcher, then, for each host ISA of the build, its host layer
# if it has one (<host>.lisp: its tiles, for every guest), then the
# front-end of each guest/host pair of the build that has one:
# <guest><host>.lisp, then the pair's other files (<guest><host>*.lisp, e.g.
# rsxspvt.lisp, the run-time translator). An ISA is named in a file name by
# its pair name, LPS3_PAIR_NAME_<isa> when its files.cmake sets one (SPIR-V:
# spv), else its directory name.
#
# LPS3_ISEL_CORE is the generic part, LPS3_ISEL_<HOST> a host layer and
# LPS3_ISEL_<PAIR> each pair's files (LPS3_ISEL_SPUSPV, LPS3_ISEL_RSXSPV,
# LPS3_ISEL_PPCX86, LPS3_ISEL_RV64RV64...), for tests that load one pair:
# they are set for every host layer and pair in src/isel, whatever the build
# selects. lps3_isel_host_pairs: the build's pairs onto its CPU host.
set(LPS3_ISEL_CORE
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/match.lisp
    ${CMAKE_CURRENT_LIST_DIR}/tile.lisp
    ${CMAKE_CURRENT_LIST_DIR}/symexec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/prove.lisp
    ${CMAKE_CURRENT_LIST_DIR}/egraph.lisp
    ${CMAKE_CURRENT_LIST_DIR}/synth.lisp)
list(APPEND LPS3_LISP ${LPS3_ISEL_CORE})

function(lps3_pair_name isa out)
    if(DEFINED LPS3_PAIR_NAME_${isa})
        set(${out} ${LPS3_PAIR_NAME_${isa}} PARENT_SCOPE)
    else()
        set(${out} ${isa} PARENT_SCOPE)
    endif()
endfunction()

foreach(host ${LPS3_ISAS})
    lps3_pair_name(${host} h)
    if(EXISTS ${CMAKE_CURRENT_LIST_DIR}/${h}.lisp)
        string(TOUPPER ${h} name)
        set(LPS3_ISEL_${name} ${CMAKE_CURRENT_LIST_DIR}/${h}.lisp)
    endif()
    foreach(guest ${LPS3_ISAS})
        lps3_pair_name(${guest} g)
        file(GLOB pair RELATIVE ${CMAKE_CURRENT_LIST_DIR} ${CMAKE_CURRENT_LIST_DIR}/${g}${h}*.lisp)
        list(SORT pair)
        if(pair)
            string(TOUPPER ${g}${h} name)
            set(LPS3_ISEL_${name})
            foreach(f ${pair})
                list(APPEND LPS3_ISEL_${name} ${CMAKE_CURRENT_LIST_DIR}/${f})
            endforeach()
        endif()
    endforeach()
endforeach()

set(lps3_isel_host_pairs)
foreach(host ${LPS3_GPU_ISAS} ${LPS3_HOST})
    lps3_pair_name(${host} h)
    string(TOUPPER ${h} name)
    list(APPEND LPS3_LISP ${LPS3_ISEL_${name}})
endforeach()
foreach(guest ${LPS3_GUESTS})
    lps3_pair_name(${guest} g)
    foreach(host ${LPS3_GPU_ISAS} ${LPS3_HOST})
        lps3_pair_name(${host} h)
        string(TOUPPER ${g}${h} name)
        if(LPS3_ISEL_${name})
            list(APPEND LPS3_LISP ${LPS3_ISEL_${name}})
            if(host STREQUAL LPS3_HOST)
                list(APPEND lps3_isel_host_pairs ${g}${h})
            endif()
        endif()
    endforeach()
endforeach()
