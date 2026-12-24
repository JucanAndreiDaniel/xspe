# SPDX-License-Identifier: GPL-3.0-or-later
# The kit's words for its build name the plan set that the build took, when it took one (cmake/planset.cmake): any, or none
function(without_set var)
    string(REGEX REPLACE "((run|this build): machine [^,;\n]+, mode [a-z]+), plans of the set [^,;( \n]+" "\\1" out "${${var}}")
    set(${var} "${out}" PARENT_SCOPE)
endfunction()
