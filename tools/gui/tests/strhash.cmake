# SPDX-License-Identifier: GPL-3.0-or-later
# make check: string(SHA256|SHA512) of the GUI's reader (cmk.c) against what cmake prints (strhash.txt): nothing,
# FIPS 180-4's "abc", and lengths on both sides of a block's and of the padding's end.
string(REPEAT "x" 55 x55)
string(REPEAT "x" 56 x56)
string(REPEAT "x" 64 x64)
string(REPEAT "x" 112 x112)
string(REPEAT "x" 300 x300)
foreach(s "" "abc" "a;b" "${x55}" "${x56}" "${x64}" "${x112}" "${x300}")
    string(LENGTH "${s}" n)
    foreach(h SHA256 SHA512)
        string(${h} d "${s}")
        message("${n} ${h} ${d}")
    endforeach()
endforeach()
