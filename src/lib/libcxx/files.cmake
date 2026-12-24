# SPDX-License-Identifier: GPL-3.0-or-later
# The C++ library's declarations (README.md) in load order, after XSPE_CORE: libc's words and choices first, then the
# form, its checker and the headers. Not in XSPE_LIB: no machine loads them.
# one line for each group of headers (README.md, "Drafting in parallel"), so that each group adds to its own
set(libc ../libc/package ../libc/form ../libc/glibc ../libc/string ../libc/strsys ../libc/posix)
set(form package choices form clauses check)
set(g1 typetrt concepts except new initlist cstddef cstdint climits cfloat limits version stdfloat compare corout
       typeinfo srcloc ratio)
# tuple before utility: the checker takes the arity of get<I> from the first one declared
set(g2 tuple utility memory optional bit variant any expected function memres scopedal typeidx syserr charconv)
set(g3 iterator ranges algorith numeric execpol generatr numbers cmath complex random valarray)
set(g4 array vector deque list fwdlist map set umap uset flatmap flatset stack queue bitset span mdspan strview string format cstring cctype cwchar cwctype cuchar cstdlib)
set(g5 thread mutex shrmutex condvar future semaphor latch barrier stoptokn atomic chrono
    iosfwd ios streambf istream ostream iostream iomanip
    cstdio clocale ctime cinttype cassert cerrno cfenv csetjmp csignal cstdarg
    sstream fstream spanstrm syncstrm strstrm
    filesys locale codecvt regex print stacktrc)
set(XSPE_LIBCXX)
foreach(f ${libc} ${form} ${g1} ${g2} ${g3} ${g4} ${g5})
    cmake_path(ABSOLUTE_PATH f BASE_DIRECTORY ${CMAKE_CURRENT_LIST_DIR} NORMALIZE OUTPUT_VARIABLE p)
    list(APPEND XSPE_LIBCXX ${p}.lisp)
endforeach()
