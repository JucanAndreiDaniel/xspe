# SPDX-License-Identifier: GPL-3.0-or-later
# HLE firmware: SHA-1/NIDs, the calling convention and dispatchers, LV2 and
# sysPrxForUser, the libraries. Each checks itself (an error shows in the
# golden output as the exit status).
set(hle_tests ${CMAKE_CURRENT_LIST_DIR})
foreach(t nid calls libs trap audio game sync2 csync save gcm sysdev pngdec jpgdec mmap rtc net np spurs spurswkl codec statecheck lsnotify)
    xspe_eval_test(hle_${t} ${XSPE_CORE} ${XSPE_LIB} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_RSX} ${XSPE_LV2} ${hle_tests}/check.lisp ${hle_tests}/${t}.lisp)
endforeach()

# The flip log: a line per flip with the RSX's counts and the time each part spent.
xspe_eval_test(hle_timeline ${XSPE_CORE} ${XSPE_LIB} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_RSX} ${XSPE_LV2} ${hle_tests}/check.lisp
    ${hle_tests}/timeline.lisp)
# The watch on guest memory: a PPU thread's stores, an SPU's DMA put, a write beside the range.
xspe_eval_test(hle_watch ${XSPE_CORE} ${XSPE_LIB} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_RSX} ${XSPE_LV2} ${hle_tests}/check.lisp
    ${hle_tests}/schedprg.lisp ${hle_tests}/watch.lisp)
# The kit's --watch refuses a malformed value, naming it.
if(TARGET ${XSPE_PREFIX} AND XSPE_MACHINE STREQUAL "ps3")
    add_test(NAME kit_watch_cli
        COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -P ${hle_tests}/watchcli.cmake)
    # the scheduler a run picks: host threads, or with --deterministic the deterministic one
    add_test(NAME kit_threads
        COMMAND ${CMAKE_COMMAND} -DKIT=$<TARGET_FILE:${XSPE_PREFIX}> -DHOST=${XSPE_THREADS_HOST}
            -P ${hle_tests}/threadsopt.cmake)
endif()

# Atomic increments of four threads with lwarx and stwcx. (casprg.lisp), and
# with an SPU's getllar and putllc on the same line (spucas.lisp).
xspe_eval_test(hle_cas ${XSPE_CORE} ${XSPE_LIB} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_RSX} ${XSPE_LV2} ${hle_tests}/check.lisp
    ${hle_tests}/schedprg.lisp ${hle_tests}/casprg.lisp ${hle_tests}/spucas.lisp ${hle_tests}/spuhost.lisp
    ${hle_tests}/sputhrprg.lisp ${hle_tests}/cas.lisp)

# The scheduler: multi-thread programs and every LV2 synchronization object.
xspe_eval_test(hle_sched ${XSPE_CORE} ${XSPE_LIB} ${XSPE_PPC} ${XSPE_SPU} ${XSPE_RSX} ${XSPE_LV2} ${hle_tests}/check.lisp
    ${hle_tests}/schedprg.lisp ${hle_tests}/sched.lisp)
