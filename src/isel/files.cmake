# SPDX-License-Identifier: GPL-3.0-or-later
# The generic matcher, then, for each host ISA of the build, its host layer
# if it has one (<host>.lisp: its tiles, for every guest; <host>vec.lisp:
# its vector lanes), then the
# front-end of each guest/host pair of the build that has one:
# <guest><host>.lisp, then the pair's other files (<guest><host>*.lisp, e.g.
# rsxspvt.lisp, the run-time translator), after the guest side its pairs
# share when it has one (guest-<guest>.lisp). An ISA is named in a file name by
# its pair name, XSPE_PAIR_NAME_<isa> when its files.cmake sets one (SPIR-V:
# spv), else its directory name.
#
# A host layer comes after what the layers of its family share, when they
# share something (host-<family>.lisp; the family is the ISA's own name
# unless its files.cmake sets XSPE_ISEL_FAMILY_<isa>: IA-32's is x86).
#
# XSPE_ISEL_CORE is the generic part, XSPE_ISEL_<HOST> a host layer and
# XSPE_ISEL_<PAIR> each pair's files (XSPE_ISEL_SPUSPV, XSPE_ISEL_RSXSPV,
# XSPE_ISEL_PPCX86, XSPE_ISEL_RV64RV64...), for tests that load one pair:
# they are set for every host layer and pair in src/isel, whatever the build
# selects. xspe_isel_host_pairs: the build's pairs onto its CPU host.
set(XSPE_ISEL_CORE
    ${CMAKE_CURRENT_LIST_DIR}/package.lisp
    ${CMAKE_CURRENT_LIST_DIR}/match.lisp
    ${CMAKE_CURRENT_LIST_DIR}/mca.lisp
    ${CMAKE_CURRENT_LIST_DIR}/tile.lisp
    ${CMAKE_CURRENT_LIST_DIR}/symexec.lisp
    ${CMAKE_CURRENT_LIST_DIR}/guest.lisp
    ${CMAKE_CURRENT_LIST_DIR}/host.lisp
    ${CMAKE_CURRENT_LIST_DIR}/poly.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fexact.lisp
    ${CMAKE_CURRENT_LIST_DIR}/prove.lisp
    ${CMAKE_CURRENT_LIST_DIR}/feg.lisp
    ${CMAKE_CURRENT_LIST_DIR}/fuse.lisp
    ${CMAKE_CURRENT_LIST_DIR}/rules.lisp
    ${CMAKE_CURRENT_LIST_DIR}/holes.lisp
    ${CMAKE_CURRENT_LIST_DIR}/stoke.lisp
    ${CMAKE_CURRENT_LIST_DIR}/verify.lisp
    ${CMAKE_CURRENT_LIST_DIR}/port.lisp
    ${CMAKE_CURRENT_LIST_DIR}/egraph.lisp
    ${CMAKE_CURRENT_LIST_DIR}/synth.lisp
    ${CMAKE_CURRENT_LIST_DIR}/search.lisp
    ${CMAKE_CURRENT_LIST_DIR}/pair.lisp
    ${CMAKE_CURRENT_LIST_DIR}/front.lisp)
list(APPEND XSPE_LISP ${XSPE_ISEL_CORE})

function(xspe_pair_name isa out)
    if(DEFINED XSPE_PAIR_NAME_${isa})
        set(${out} ${XSPE_PAIR_NAME_${isa}} PARENT_SCOPE)
    else()
        set(${out} ${isa} PARENT_SCOPE)
    endif()
endfunction()

foreach(host ${XSPE_ISAS})
    xspe_pair_name(${host} h)
    if(EXISTS ${CMAKE_CURRENT_LIST_DIR}/${h}.lisp)
        string(TOUPPER ${h} name)
        set(XSPE_ISEL_${name} ${CMAKE_CURRENT_LIST_DIR}/${h}.lisp)
        # what the host layers of its family share (host-<family>.lisp), first
        set(family ${h})
        if(DEFINED XSPE_ISEL_FAMILY_${host})
            set(family ${XSPE_ISEL_FAMILY_${host}})
        endif()
        if(EXISTS ${CMAKE_CURRENT_LIST_DIR}/host-${family}.lisp)
            list(INSERT XSPE_ISEL_${name} 0 ${CMAKE_CURRENT_LIST_DIR}/host-${family}.lisp)
        endif()
        # its lane bodies, when they have a file of their own (x86vec.lisp)
        if(EXISTS ${CMAKE_CURRENT_LIST_DIR}/${h}vec.lisp)
            list(APPEND XSPE_ISEL_${name} ${CMAKE_CURRENT_LIST_DIR}/${h}vec.lisp)
        endif()
    endif()
    foreach(guest ${XSPE_ISAS})
        xspe_pair_name(${guest} g)
        file(GLOB pair RELATIVE ${CMAKE_CURRENT_LIST_DIR} ${CMAKE_CURRENT_LIST_DIR}/${g}${h}*.lisp)
        list(SORT pair)
        if(pair)
            string(TOUPPER ${g}${h} name)
            set(XSPE_ISEL_${name})
            # the guest side its pairs share (guest-<isa>.lisp), first
            if(EXISTS ${CMAKE_CURRENT_LIST_DIR}/guest-${g}.lisp)
                list(APPEND XSPE_ISEL_${name} ${CMAKE_CURRENT_LIST_DIR}/guest-${g}.lisp)
            endif()
            foreach(f ${pair})
                list(APPEND XSPE_ISEL_${name} ${CMAKE_CURRENT_LIST_DIR}/${f})
            endforeach()
        endif()
    endforeach()
endforeach()

set(xspe_isel_host_pairs)
foreach(host ${XSPE_GPU_ISAS} ${XSPE_HOST})
    xspe_pair_name(${host} h)
    string(TOUPPER ${h} name)
    list(APPEND XSPE_LISP ${XSPE_ISEL_${name}})
endforeach()
foreach(guest ${XSPE_GUESTS})
    xspe_pair_name(${guest} g)
    foreach(host ${XSPE_GPU_ISAS} ${XSPE_HOST})
        xspe_pair_name(${host} h)
        string(TOUPPER ${g}${h} name)
        # a build whose guests run in their interpreters only needs no pair onto the CPU host
        if(XSPE_ISEL_${name} AND NOT (XSPE_MACHINE_INTERP AND host STREQUAL XSPE_HOST))
            list(APPEND XSPE_LISP ${XSPE_ISEL_${name}})
            if(host STREQUAL XSPE_HOST)
                list(APPEND xspe_isel_host_pairs ${g}${h})
            endif()
        endif()
    endforeach()
endforeach()
