# SPDX-License-Identifier: GPL-3.0-or-later
# What VOICE-FACTS (src/core/soundchip.lisp) reads off the voices of seven chips, against the chips themselves.
set(xspe_facts_saved_lisp ${XSPE_LISP})
set(xspe_facts_saved_model ${XSPE_SN76489_MODEL})
set(XSPE_LISP)
set(XSPE_SN76489_MODEL sn76489)
foreach(c sn76489 ay8910 tiasound pokey namcowsg ym2151 msm6295 sid)
    include(${PROJECT_SOURCE_DIR}/src/dev/audio/${c}/files.cmake)
endforeach()
xspe_eval_test(dev_voice_facts ${XSPE_CORE} ${XSPE_LISP} ${CMAKE_CURRENT_LIST_DIR}/facts.lisp)
set(XSPE_LISP ${xspe_facts_saved_lisp})
set(XSPE_SN76489_MODEL ${xspe_facts_saved_model})
# the words that none of them has, on toys; and what the forms refuse, each with its reason
set(xspe_words_saved_lisp ${XSPE_LISP})
set(XSPE_LISP)
include(${PROJECT_SOURCE_DIR}/src/core/soundchip.cmake)
xspe_eval_test(dev_voice_words ${XSPE_CORE} ${XSPE_LISP} ${CMAKE_CURRENT_LIST_DIR}/words.lisp)
set(XSPE_LISP ${xspe_words_saved_lisp})
# the forms alone: each slip is a ctil of its own
set(xspe_slips_files src/core/package.lisp src/core/types.lisp src/core/bits.lisp src/core/soundchip.lisp src/lib/package.lisp
    src/lib/sound.lisp src/dev/audio/fm/package.lisp src/dev/audio/fm/fm.lisp tests/dev/audio/soundchip/slipbox.lisp)
list(TRANSFORM xspe_slips_files PREPEND ${PROJECT_SOURCE_DIR}/)
list(JOIN xspe_slips_files "|" xspe_slips_files)
add_test(NAME dev_voice_slips COMMAND ${CMAKE_COMMAND} -DCTIL=$<TARGET_FILE:ctil> ${xspe_test_caches}
    "-DFILES=${xspe_slips_files}" -DSLIPS=${CMAKE_CURRENT_LIST_DIR}/slips.lisp
    -DGOLDEN=${XSPE_GOLDEN_DIR}/dev_voice_slips.out -DOUT=${CMAKE_CURRENT_BINARY_DIR}/voiceslips
    -P ${PROJECT_SOURCE_DIR}/tests/core/devregslips.cmake)
# what a declaration of stepping is proved with: on a toy, planted faults and what is no pass
if(Python3_FOUND)
    add_test(NAME ci_step_sweep COMMAND ${Python3_EXECUTABLE}
        ${PROJECT_SOURCE_DIR}/tools/ci/test-step-sweep.py $<TARGET_FILE:ctil>)
endif()
