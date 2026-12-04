# SPDX-License-Identifier: GPL-3.0-or-later
# The recompiler for the CPU host (x86-64): the guest-neutral core, with
# the pair glue of the build's guest (<guest>x86m.lisp, its register map,
# before the emitter; <guest>x86.lisp, its emitters and run loops, last).
# (none in a build whose guests run in their interpreters only, XSPE_MACHINE_INTERP)
set(xspe_rec_pairs)
foreach(guest ${XSPE_GUESTS})
    if(XSPE_MACHINE_INTERP)
        break()
    endif()
    if(EXISTS ${CMAKE_CURRENT_LIST_DIR}/${guest}${XSPE_HOST}.lisp)
        list(APPEND xspe_rec_pairs ${guest}${XSPE_HOST})
    endif()
endforeach()
if(xspe_rec_pairs)
    list(APPEND XSPE_LISP
        ${CMAKE_CURRENT_LIST_DIR}/package.lisp
        ${CMAKE_CURRENT_LIST_DIR}/regmap.lisp)
    foreach(p ${xspe_rec_pairs})
        list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/${p}m.lisp)
    endforeach()
    list(APPEND XSPE_LISP
        ${CMAKE_CURRENT_LIST_DIR}/hosts.lisp
        ${CMAKE_CURRENT_LIST_DIR}/emit.lisp
        ${CMAKE_CURRENT_LIST_DIR}/vec.lisp
        ${CMAKE_CURRENT_LIST_DIR}/space.lisp
        ${CMAKE_CURRENT_LIST_DIR}/gen.lisp
        ${CMAKE_CURRENT_LIST_DIR}/block.lisp
        ${CMAKE_CURRENT_LIST_DIR}/lcode.lisp
        ${CMAKE_CURRENT_LIST_DIR}/guest.lisp
        ${CMAKE_CURRENT_LIST_DIR}/place.lisp)
    foreach(p ${xspe_rec_pairs})
        list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/${p}.lisp)
    endforeach()
endif()
