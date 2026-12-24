# SPDX-License-Identifier: GPL-3.0-or-later
# Each name the PS2 machine's files define (defparameter, defvar, defconstant,
# defun, defmacro) is defined once in each build's set of them, unless a
# declaim notinline says it is defined again on purpose (present.lisp's
# ps2-show): the EE's and the IOP's kernels live in one package, and a second
# definition of a global replaces the first for both. A build loads one file of
# ALTERNATES (machine.cmake: show.lisp on a GPU with a rasterizer, else
# showgen.lisp), so each set is every other file and one of them.
# -DDIR=src/sys/ps2;src/os/ps2 -DALTERNATES=show.lisp;showgen.lisp
cmake_minimum_required(VERSION 3.28)
set(files "")
foreach(d ${DIR})
    file(GLOB_RECURSE more "${d}/*.lisp")
    list(APPEND files ${more})
endforeach()
# ALTERNATES' files are in the first folder, the machine's
list(GET DIR 0 machine)
# the declaration files are of other packages (OS.PS2), and load no name twice by themselves
list(FILTER files EXCLUDE REGEX "/src/os/ps2/[^/]*\\.lisp$")
foreach(a ${ALTERNATES})
    if(NOT EXISTS "${machine}/${a}")
        message(FATAL_ERROR "ALTERNATES names ${a}, which is not a file in ${machine}")
    endif()
    list(REMOVE_ITEM files "${machine}/${a}")
endforeach()

# LABEL's files (ARGN): the names defined more than once with no notinline saying so go into failed
function(check label)
    set(names "")
    set(all "")
    foreach(f ${ARGN})
        file(READ ${f} text)
        string(APPEND all "${text}")
        string(REGEX MATCHALL "\n\\((defparameter|defvar|defconstant|defun|defmacro) [^ \n()]+" defs "\n${text}")
        foreach(d ${defs})
            string(REGEX REPLACE "^\n\\([a-z]+ " "" n "${d}")
            get_filename_component(base ${f} NAME)
            list(APPEND names "${n}")
            set(where_${n} "${where_${n}} ${base}")
        endforeach()
    endforeach()
    list(LENGTH names count)
    set(twice "")
    set(seen "")
    foreach(n ${names})
        list(FIND seen "${n}" at)
        if(at GREATER -1)
            string(FIND "${all}" "notinline ${n}" nl)
            if(nl EQUAL -1)
                list(APPEND twice "${n} (in${where_${n}})")
            endif()
        endif()
        list(APPEND seen "${n}")
    endforeach()
    list(REMOVE_DUPLICATES twice)
    if(twice)
        set(failed "${failed}\n${label}: ${twice}" PARENT_SCOPE)
    else()
        message(STATUS "${label}: ${count} definitions, each once (or declared notinline)")
    endif()
endfunction()

set(failed "")
if(ALTERNATES)
    foreach(a ${ALTERNATES})
        check("the files with ${a}" ${files} "${machine}/${a}")
    endforeach()
else()
    check("the files" ${files})
endif()
if(failed)
    message(FATAL_ERROR "defined more than once, with no notinline saying so:${failed}")
endif()
