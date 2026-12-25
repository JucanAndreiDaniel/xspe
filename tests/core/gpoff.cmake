# SPDX-License-Identifier: GPL-3.0-or-later
# Prove that XSPE_GUEST_PROFILE=OFF emits byte-for-byte identical C to a build without guestprof.lisp
# and without any profiler declarations or hooks in the machine description.
# cmake -DCTIL=... -DCORE="a;b" -DGPROF=... -DOUT=<dir> -P gpoff.cmake
cmake_minimum_required(VERSION 3.28)
if(CTIL_OPTS)
    list(APPEND CTIL ${CTIL_OPTS})
endif()
set(ctil_cache_args)
if(RUN_CACHE AND NOT RUN_CACHE STREQUAL "OFF")
    set(ctil_cache_args --cache ${RUN_CACHE} --cache-max ${RUN_CACHE_MAX})
endif()
file(MAKE_DIRECTORY "${OUT}/base" "${OUT}/off")

# Build model with XSPE_GUEST_PROFILE=OFF (no :guest-profile feature)
set(build_off "${OUT}/build_off.lisp")
file(WRITE "${build_off}" "(in-package :core)\n(defmodel build :family build :role :build :machine :toy :features ())\n")

# Baseline toy machine: no guestprof.lisp loaded, no profiler forms at all (same line numbers as off/toy.lisp).
set(base_lisp "${OUT}/base/toy.lisp")
file(WRITE "${base_lisp}" [[(in-package :core)
(declaim (type u8 *toy-q*) (type u32 *toy-acc*) (type (simple-array u32 (16)) *toy-ram*))
(defparameter *toy-q* 1)
(defparameter *toy-acc* 0)
(defparameter *toy-ram* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
;;
;;
;;
;;
(defun toy-rd (a)
  (declare (type u32 a))
  (if (< a 64)
      (progn
        ;;
        (aref *toy-ram* (logand (ash a -2) 15)))
      (progn
        ;;
        ;;
        ;;
        42)))
(defun toy-wr (a v)
  (declare (type u32 a v))
  (when (< a 64)
    ;;
    (setf (aref *toy-ram* (logand (ash a -2) 15)) v))
  nil)
(defun toy-step (pc)
  (declare (type u32 pc))
  (progn
    (let ((w (toy-rd pc)))
      (declare (type u32 w))
      (setq *toy-acc* (wrap 32 (+ *toy-acc* w (toy-rd 64))))
      (toy-wr 4 *toy-acc*)))
  nil)
(define-entry main "main" ()
  ;;
  (dotimes (i 8) (toy-step (wrap 32 (* i 4))))
  ;;
  ;;
  ;;
  ;;
  (host-write-udec *toy-acc*)
  (host-newline)
  0)
]])

# Instrumented toy machine: loads guestprof.lisp and uses every profiler declaration & hook,
# compiled with XSPE_GUEST_PROFILE=OFF.
set(off_lisp "${OUT}/off/toy.lisp")
file(WRITE "${off_lisp}" [[(in-package :core)
(declaim (type u8 *toy-q*) (type u32 *toy-acc*) (type (simple-array u32 (16)) *toy-ram*))
(defparameter *toy-q* 1)
(defparameter *toy-acc* 0)
(defparameter *toy-ram* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(define-guest-prof-cpu toy :label "toy" :quiet-others *toy-q* :pc-bits 32)
(define-guest-prof-reads toy-io-rd (a)
  (64 4 :kind :timer)
  (68 4 :kind :dev :until *toy-q*))
(defun toy-rd (a)
  (declare (type u32 a))
  (if (< a 64)
      (progn
        (guest-prof-note-ram-read a)
        (aref *toy-ram* (logand (ash a -2) 15)))
      (progn
        (toy-io-rd a)
        (guest-prof-note-timer-read a)
        (guest-prof-note-dev-read a *toy-q*)
        42)))
(defun toy-wr (a v)
  (declare (type u32 a v))
  (when (< a 64)
    (guest-prof-note-ram-write)
    (setf (aref *toy-ram* (logand (ash a -2) 15)) v))
  nil)
(defun toy-step (pc)
  (declare (type u32 pc))
  (guest-prof-step toy pc
    (let ((w (guest-prof-in-fetch (toy-rd pc))))
      (declare (type u32 w))
      (setq *toy-acc* (wrap 32 (+ *toy-acc* w (toy-rd 64))))
      (toy-wr 4 *toy-acc*)))
  nil)
(define-entry main "main" ()
  (guest-prof-reset toy)
  (dotimes (i 8) (toy-step (wrap 32 (* i 4))))
  (guest-prof-halt toy 10)
  (guest-prof-skip toy 0 :ram-loop 20 5)
  (guest-prof-ext-change toy)
  (guest-prof-report toy)
  (host-write-udec *toy-acc*)
  (host-newline)
  0)
]])

string(REPLACE "|" ";" core_files "${CORE}")
set(base_c "${OUT}/base/toy.c")
set(off_c "${OUT}/off/toy.c")

execute_process(COMMAND ${CTIL} --emit "${base_c}" ${ctil_cache_args} ${core_files} "${build_off}" "${base_lisp}"
    ERROR_VARIABLE err1 RESULT_VARIABLE rc1)
if(NOT rc1 EQUAL 0)
    message(FATAL_ERROR "gpoff: base ctil --emit failed (${rc1}): ${err1}")
endif()

execute_process(COMMAND ${CTIL} --emit "${off_c}" ${ctil_cache_args} ${core_files} "${build_off}" "${GPROF}" "${off_lisp}"
    ERROR_VARIABLE err2 RESULT_VARIABLE rc2)
if(NOT rc2 EQUAL 0)
    message(FATAL_ERROR "gpoff: off ctil --emit failed (${rc2}): ${err2}")
endif()

file(SHA256 "${base_c}" h_base)
file(SHA256 "${off_c}" h_off)
message(STATUS "gpoff: base=${h_base}")
message(STATUS "gpoff: off =${h_off}")
if(NOT h_base STREQUAL h_off)
    execute_process(COMMAND diff -u "${base_c}" "${off_c}" OUTPUT_VARIABLE d)
    message(FATAL_ERROR "gpoff: XSPE_GUEST_PROFILE=OFF emitted different C!\n${d}")
endif()
message(STATUS "gpoff: byte-for-byte identical C confirmed")
