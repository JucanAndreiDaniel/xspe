# SPDX-License-Identifier: GPL-3.0-or-later
# ctil_mux: verify ctil --mux (inline CLI and manifest file) produces byte-for-byte identical C output to
# separate cold ctil invocations, respects --workers, --set, --prefix, --emit, --eval, and --cache (including
# full runcache interoperability with cold ctil), handles shared-prefix --set conflicts safely, and propagates
# non-zero exit status cleanly when any job fails.
# cmake -DCTIL=<ctil> -DRUN_CACHE=OFF "-DCORE=<core files>" -DOUT=<dir> -P mux.cmake
cmake_minimum_required(VERSION 3.28)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT}/src ${OUT}/cold ${OUT}/mux_cli ${OUT}/mux_man ${OUT}/mux_cache ${OUT}/cache ${OUT}/conflict)

# Small subset of core sufficient for define-entry + basic types + wrap
set(core_min)
foreach(f IN LISTS CORE)
    if(f MATCHES "/(package|types|bits|host)\\.lisp$")
        list(APPEND core_min "${f}")
    endif()
endforeach()

# Shared Lisp prefix loaded once by --mux
file(WRITE ${OUT}/src/shared.lisp
"(defpackage :muxtest (:use :cl :core))
(in-package :muxtest)
(defmacro scale-add (x a b)
  `(wrap 32 (+ (* (the (unsigned-byte 32) ,x) (the (unsigned-byte 32) ,a))
               (the (unsigned-byte 32) ,b))))
(defun helper (x k)
  (declare (type (unsigned-byte 32) x k))
  (wrap 32 (logxor (scale-add x k 7) (ash x -3))))
")

# Three distinct job suffixes using --set and different entry/prefix settings
file(WRITE ${OUT}/src/job_a.lisp
"(in-package :muxtest)
(defconstant +ka+ (parse-integer (or (%setting \"k\") \"1\")))
(define-entry entry-a \"run_a\" (x)
  (declare (type (unsigned-byte 32) x))
  (helper x +ka+))
")

file(WRITE ${OUT}/src/job_b.lisp
"(in-package :muxtest)
(defconstant +kb+ (parse-integer (or (%setting \"k\") \"2\")))
(define-entry entry-b \"run_b\" (x y)
  (declare (type (unsigned-byte 32) x y))
  (wrap 32 (+ (helper x +kb+) (helper y (+ +kb+ 3)))))
")

file(WRITE ${OUT}/src/job_c.lisp
"(in-package :muxtest)
(defconstant +kc+ (parse-integer (or (%setting \"k\") \"3\")))
(define-entry entry-c \"run_c\" (x)
  (declare (type (unsigned-byte 32) x))
  (wrap 32 (logior (helper x +kc+) #x100)))
")

file(WRITE ${OUT}/src/bad.lisp
"(in-package :muxtest)
(error \"intentional mux job failure\")
")

function(assert_same file1 file2 label)
    if(NOT EXISTS "${file1}" OR NOT EXISTS "${file2}")
        message(FATAL_ERROR "${label}: missing file (${file1} or ${file2})")
    endif()
    file(SHA256 "${file1}" h1)
    file(SHA256 "${file2}" h2)
    if(NOT h1 STREQUAL h2)
        message(FATAL_ERROR "${label}: output differs (${file1} vs ${file2})")
    endif()
endfunction()

# 1. Cold reference runs
execute_process(COMMAND ${CTIL} --set k=11 --emit ${OUT}/cold/a.c -R "" --prefix pfxa ${core_min} ${OUT}/src/shared.lisp ${OUT}/src/job_a.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "cold a failed (${rc}): ${err}")
endif()
execute_process(COMMAND ${CTIL} --set k=22 --emit ${OUT}/cold/b.c -R "" --prefix pfxb ${core_min} ${OUT}/src/shared.lisp ${OUT}/src/job_b.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "cold b failed (${rc}): ${err}")
endif()
execute_process(COMMAND ${CTIL} --set k=33 --emit ${OUT}/cold/c.c -R "" --prefix pfxc ${core_min} ${OUT}/src/shared.lisp ${OUT}/src/job_c.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "cold c failed (${rc}): ${err}")
endif()

# 2. Inline CLI --mux with --workers 3
execute_process(COMMAND ${CTIL} --workers 3 --mux
    --shared ${core_min} ${OUT}/src/shared.lisp
    --job --set k=11 --emit ${OUT}/mux_cli/a.c -R "" --prefix pfxa ${OUT}/src/job_a.lisp
    --job --set k=22 --emit ${OUT}/mux_cli/b.c -R "" --prefix pfxb ${OUT}/src/job_b.lisp
    --job --set k=33 --emit ${OUT}/mux_cli/c.c -R "" --prefix pfxc ${OUT}/src/job_c.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux CLI failed (${rc}): ${err}")
endif()
assert_same(${OUT}/cold/a.c ${OUT}/mux_cli/a.c "mux CLI a.c")
assert_same(${OUT}/cold/b.c ${OUT}/mux_cli/b.c "mux CLI b.c")
assert_same(${OUT}/cold/c.c ${OUT}/mux_cli/c.c "mux CLI c.c")

# 3. Manifest file mode (with comments, opt, shared, and @rsp inside job)
file(WRITE ${OUT}/src/job_c.rsp "--set k=33\n--emit \"${OUT}/mux_man/c.c\"\n-R \"\"\n--prefix pfxc\n\"${OUT}/src/job_c.lisp\"\n")
set(man_txt "# ctil mux manifest test\nopt --workers 3\n")
foreach(f IN LISTS core_min)
    string(APPEND man_txt "shared \"${f}\"\n")
endforeach()
string(APPEND man_txt "shared \"${OUT}/src/shared.lisp\"\n")
string(APPEND man_txt "job --set k=11 --emit \"${OUT}/mux_man/a.c\" -R \"\" --prefix pfxa \"${OUT}/src/job_a.lisp\"\n")
string(APPEND man_txt "job --set k=22 --emit \"${OUT}/mux_man/b.c\" -R \"\" --prefix pfxb \"${OUT}/src/job_b.lisp\"\n")
string(APPEND man_txt "job \"@${OUT}/src/job_c.rsp\"\n")
file(WRITE ${OUT}/src/jobs.mux "${man_txt}")

execute_process(COMMAND ${CTIL} --mux ${OUT}/src/jobs.mux
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux manifest failed (${rc}): ${err}")
endif()
assert_same(${OUT}/cold/a.c ${OUT}/mux_man/a.c "mux manifest a.c")
assert_same(${OUT}/cold/b.c ${OUT}/mux_man/b.c "mux manifest b.c")
assert_same(${OUT}/cold/c.c ${OUT}/mux_man/c.c "mux manifest c.c")

# 4. --cache integration: populate via --mux, re-take via --mux, and re-take via cold ctil
execute_process(COMMAND ${CTIL} --workers 3 --mux --cache ${OUT}/cache
    --shared ${core_min} ${OUT}/src/shared.lisp
    --job --set k=11 --emit ${OUT}/mux_cache/a.c -R "" --prefix pfxa ${OUT}/src/job_a.lisp
    --job --set k=22 --emit ${OUT}/mux_cache/b.c -R "" --prefix pfxb ${OUT}/src/job_b.lisp
    --job --set k=33 --emit ${OUT}/mux_cache/c.c -R "" --prefix pfxc ${OUT}/src/job_c.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux cache populate failed (${rc}): ${err}")
endif()
if(NOT err MATCHES "this run is kept in the run cache")
    message(FATAL_ERROR "mux cache populate did not keep runs:\n${err}")
endif()
assert_same(${OUT}/cold/a.c ${OUT}/mux_cache/a.c "mux cache populate a.c")
assert_same(${OUT}/cold/b.c ${OUT}/mux_cache/b.c "mux cache populate b.c")
assert_same(${OUT}/cold/c.c ${OUT}/mux_cache/c.c "mux cache populate c.c")

file(REMOVE ${OUT}/mux_cache/a.c ${OUT}/mux_cache/b.c ${OUT}/mux_cache/c.c)
execute_process(COMMAND ${CTIL} --workers 3 --mux --cache ${OUT}/cache
    --shared ${core_min} ${OUT}/src/shared.lisp
    --job --set k=11 --emit ${OUT}/mux_cache/a.c -R "" --prefix pfxa ${OUT}/src/job_a.lisp
    --job --set k=22 --emit ${OUT}/mux_cache/b.c -R "" --prefix pfxb ${OUT}/src/job_b.lisp
    --job --set k=33 --emit ${OUT}/mux_cache/c.c -R "" --prefix pfxc ${OUT}/src/job_c.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux cache hit failed (${rc}): ${err}")
endif()
if(NOT err MATCHES "the run cache had this run" OR err MATCHES "this run is kept in the run cache")
    message(FATAL_ERROR "mux cache hit did not take all runs from cache:\n${err}")
endif()
assert_same(${OUT}/cold/a.c ${OUT}/mux_cache/a.c "mux cache hit a.c")
assert_same(${OUT}/cold/b.c ${OUT}/mux_cache/b.c "mux cache hit b.c")
assert_same(${OUT}/cold/c.c ${OUT}/mux_cache/c.c "mux cache hit c.c")

# Interop: cold ctil takes a run kept by --mux
file(REMOVE ${OUT}/mux_cache/b.c)
execute_process(COMMAND ${CTIL} --set k=22 --emit ${OUT}/mux_cache/b.c --cache ${OUT}/cache -R "" --prefix pfxb ${core_min} ${OUT}/src/shared.lisp ${OUT}/src/job_b.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0 OR NOT err MATCHES "the run cache had this run")
    message(FATAL_ERROR "cold ctil did not take mux-cached run (${rc}):\n${err}")
endif()
assert_same(${OUT}/cold/b.c ${OUT}/mux_cache/b.c "cold cache interop b.c")

# 5. Deterministic ordered stdout for --eval jobs under --workers 3
file(WRITE ${OUT}/src/ev1.lisp "(format t \"job-1=~A~%\" (%setting \"v\"))")
file(WRITE ${OUT}/src/ev2.lisp "(format t \"job-2=~A~%\" (%setting \"v\"))")
file(WRITE ${OUT}/src/ev3.lisp "(format t \"job-3=~A~%\" (%setting \"v\"))")
execute_process(COMMAND ${CTIL} --workers 3 --mux
    --shared ${core_min} ${OUT}/src/shared.lisp
    --job --set v=alpha --eval ${OUT}/src/ev1.lisp
    --job --set v=beta  --eval ${OUT}/src/ev2.lisp
    --job --set v=gamma --eval ${OUT}/src/ev3.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux eval failed (${rc}): ${err}")
endif()
string(REPLACE "\r\n" "\n" out "${out}")
if(NOT out STREQUAL "job-1=alpha\njob-2=beta\njob-3=gamma\n")
    message(FATAL_ERROR "mux eval output mismatch:\n'${out}'")
endif()

# 6. Shared-prefix --set conflict safety (cold fallback must still produce exact values)
file(WRITE ${OUT}/src/shared_set.lisp
"(defvar *shared-v* (or (%setting \"sv\") \"default\"))")
file(WRITE ${OUT}/src/print_sv.lisp
"(format t \"sv=~A~%\" *shared-v*)")
execute_process(COMMAND ${CTIL} --workers 2 --mux
    --shared ${OUT}/src/shared_set.lisp
    --job --set sv=one --eval ${OUT}/src/print_sv.lisp
    --job --set sv=two --eval ${OUT}/src/print_sv.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux shared-set conflict test failed (${rc}): ${err}")
endif()
string(REPLACE "\r\n" "\n" out "${out}")
if(NOT out STREQUAL "sv=one\nsv=two\n")
    message(FATAL_ERROR "mux shared-set conflict gave wrong output:\n'${out}'")
endif()

# 7. Failure propagation: non-zero exit when any job fails, and no leftover temp files in --cache DIR
file(MAKE_DIRECTORY ${OUT}/cache_fail)
execute_process(COMMAND ${CTIL} --workers 2 --mux --cache ${OUT}/cache_fail
    --shared ${core_min} ${OUT}/src/shared.lisp
    --job --set k=11 --emit ${OUT}/mux_cli/ok.c -R "" --prefix pfxa ${OUT}/src/job_a.lisp
    --job --eval ${OUT}/src/bad.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(rc EQUAL 0)
    message(FATAL_ERROR "mux did not fail when a job failed")
endif()
if(NOT err MATCHES "intentional mux job failure")
    message(FATAL_ERROR "mux failure did not report child error:\n${err}")
endif()
file(GLOB fail_leftovers "${OUT}/cache_fail/*.notes" "${OUT}/cache_fail/*.stdout" "${OUT}/cache_fail/*.stderr")
if(fail_leftovers)
    message(FATAL_ERROR "mux failing child leaked runcache temp files: ${fail_leftovers}")
endif()

# 8. Shared-prefix stdout/stderr fidelity (ordered per job, preserved across --cache hit and cold interop)
file(MAKE_DIRECTORY ${OUT}/cache_shared_out)
file(WRITE ${OUT}/src/shared_noisy.lisp "(format t \"SH-OUT~%\")(%say \"SH-ERR\")")
file(WRITE ${OUT}/src/noisy_a.lisp "(format t \"JOB-A~%\")")
file(WRITE ${OUT}/src/noisy_b.lisp "(format t \"JOB-B~%\")")
execute_process(COMMAND ${CTIL} --workers 2 --mux --cache ${OUT}/cache_shared_out
    --shared ${OUT}/src/shared_noisy.lisp
    --job --eval ${OUT}/src/noisy_a.lisp
    --job --eval ${OUT}/src/noisy_b.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux noisy shared populate failed (${rc}): ${err}")
endif()
string(REPLACE "\r\n" "\n" out "${out}")
if(NOT out STREQUAL "SH-OUT\nJOB-A\nSH-OUT\nJOB-B\n")
    message(FATAL_ERROR "mux noisy shared stdout mismatch:\n'${out}'")
endif()
if(NOT err MATCHES "ctil: SH-ERR.*ctil: SH-ERR")
    message(FATAL_ERROR "mux noisy shared stderr missing per-job shared output:\n${err}")
endif()
# Verify cold ctil takes the cached run with identical shared+job stdout
execute_process(COMMAND ${CTIL} --eval --cache ${OUT}/cache_shared_out ${OUT}/src/shared_noisy.lisp ${OUT}/src/noisy_b.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0 OR NOT err MATCHES "the run cache had this run")
    message(FATAL_ERROR "cold ctil did not take noisy shared mux-cached run (${rc}):\n${err}")
endif()
string(REPLACE "\r\n" "\n" out "${out}")
if(NOT out STREQUAL "SH-OUT\nJOB-B\n")
    message(FATAL_ERROR "cold cache interop noisy shared stdout mismatch:\n'${out}'")
endif()

# 9. --cache-verify works cleanly under --mux
execute_process(COMMAND ${CTIL} --workers 2 --mux --cache ${OUT}/cache_shared_out --cache-verify
    --shared ${OUT}/src/shared_noisy.lisp
    --job --eval ${OUT}/src/noisy_a.lisp
    --job --eval ${OUT}/src/noisy_b.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux --cache-verify failed (${rc}): ${err}")
endif()
string(REPLACE "\r\n" "\n" out "${out}")
if(NOT out STREQUAL "SH-OUT\nJOB-A\nSH-OUT\nJOB-B\n")
    message(FATAL_ERROR "mux --cache-verify stdout mismatch:\n'${out}'")
endif()

# 10. Per-job --gpu-backends does not leak across jobs (validation + isolation)
execute_process(COMMAND ${CTIL} --workers 2 --mux
    --shared ${core_min} ${OUT}/src/shared.lisp
    --job --gpu-backends none --set v=g1 --eval ${OUT}/src/ev1.lisp
    --job --gpu-backends all --set v=g2 --eval ${OUT}/src/ev2.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux per-job --gpu-backends failed (${rc}): ${err}")
endif()
string(REPLACE "\r\n" "\n" out "${out}")
if(NOT out STREQUAL "job-1=g1\njob-2=g2\n")
    message(FATAL_ERROR "mux per-job --gpu-backends stdout mismatch:\n'${out}'")
endif()

# 11. CLI options take precedence over manifest directives (opt and cache-max)
file(WRITE ${OUT}/src/prio.mux "opt --set v=from_manifest\njob --eval \"${OUT}/src/ev1.lisp\"\njob --eval \"${OUT}/src/ev2.lisp\"\n")
execute_process(COMMAND ${CTIL} --set v=from_cli --mux ${OUT}/src/prio.mux
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux CLI precedence test failed (${rc}): ${err}")
endif()
string(REPLACE "\r\n" "\n" out "${out}")
if(NOT out STREQUAL "job-1=from_cli\njob-2=from_cli\n")
    message(FATAL_ERROR "mux CLI precedence failed:\n'${out}'")
endif()

# 12. Deterministic ordering under skew (slow job 0 vs fast job 1, and uncached job 0 vs cached job 1)
file(WRITE ${OUT}/src/slow.lisp "(let ((s 0)) (dotimes (i 200000) (setq s (+ s i))) (format t \"slow-0=~D~%\" s))")
file(WRITE ${OUT}/src/fast.lisp "(format t \"fast-1~%\")")
execute_process(COMMAND ${CTIL} --workers 2 --mux --cache ${OUT}/cache_shared_out
    --shared ${OUT}/src/shared_noisy.lisp
    --job --eval ${OUT}/src/slow.lisp
    --job --eval ${OUT}/src/fast.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux slow/fast ordering failed (${rc}): ${err}")
endif()
string(REPLACE "\r\n" "\n" out "${out}")
if(NOT out STREQUAL "SH-OUT\nslow-0=19999900000\nSH-OUT\nfast-1\n")
    message(FATAL_ERROR "mux slow/fast stdout mismatch:\n'${out}'")
endif()
# Now job 0 is uncached (fresh file) while job 1 hits cache: job 0 must still print before job 1
file(WRITE ${OUT}/src/slow2.lisp "(let ((s 0)) (dotimes (i 100000) (setq s (+ s i))) (format t \"slow2-0=~D~%\" s))")
execute_process(COMMAND ${CTIL} --workers 2 --mux --cache ${OUT}/cache_shared_out
    --shared ${OUT}/src/shared_noisy.lisp
    --job --eval ${OUT}/src/slow2.lisp
    --job --eval ${OUT}/src/fast.lisp
    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "mux uncached+cached ordering failed (${rc}): ${err}")
endif()
string(REPLACE "\r\n" "\n" out "${out}")
if(NOT out STREQUAL "SH-OUT\nslow2-0=4999950000\nSH-OUT\nfast-1\n")
    message(FATAL_ERROR "mux uncached+cached stdout mismatch:\n'${out}'")
endif()

message(STATUS "ctil_mux: PASS")
