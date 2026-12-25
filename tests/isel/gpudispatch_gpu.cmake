# SPDX-License-Identifier: GPL-3.0-or-later
# Runnable Phase 1.5 PR 4 Vulkan GPU dispatch integration test:
# emits C kernels with ctil --emit, links with gpudisp.c + Vulkan, and verifies cases (a)-(f).
cmake_minimum_required(VERSION 3.28)
if(CTIL_OPTS)
    list(APPEND CTIL ${CTIL_OPTS})
endif()
include(${CMAKE_CURRENT_LIST_DIR}/../caches.cmake)
file(REMOVE_RECURSE ${OUT})
file(MAKE_DIRECTORY ${OUT})

file(WRITE ${OUT}/kernels.lisp
"(in-package :core)
(declaim (type (simple-array (unsigned-byte 32) (150000)) *gd-u32*))
(defvar *gd-u32* (make-array 150000 :element-type '(unsigned-byte 32) :initial-element 0))

(declaim (type (simple-array (unsigned-byte 8) (100000)) *gd-u8-in* *gd-u8-out*))
(defvar *gd-u8-in* (make-array 100000 :element-type '(unsigned-byte 8) :initial-element 0))
(defvar *gd-u8-out* (make-array 100000 :element-type '(unsigned-byte 8) :initial-element 0))

(declaim (type (simple-array (unsigned-byte 16) (100000)) *gd-u16-out*))
(defvar *gd-u16-out* (make-array 100000 :element-type '(unsigned-byte 16) :initial-element 0))

(declaim (type (simple-array double-float (256)) *gd-f64*))
(defvar *gd-f64* (make-array 256 :element-type 'double-float :initial-element 0.0d0))

(declaim (type (simple-array (unsigned-byte 32) (262144)) *gd-ro-tbl*))
(defvar *gd-ro-tbl* (make-array 262144 :element-type '(unsigned-byte 32) :initial-element 0))

(declaim (type (simple-array (unsigned-byte 32) (32768)) *gd-ro-out*))
(defvar *gd-ro-out* (make-array 32768 :element-type '(unsigned-byte 32) :initial-element 0))

(define-entry fill_u32 \"fill_u32\" (n val)
  (declare (type (unsigned-byte 32) n val))
  (dotimes (i n)
    (setf (aref *gd-u32* i) val))
  0)

(define-entry get_u32 \"get_u32\" (idx)
  (declare (type (unsigned-byte 32) idx))
  (aref *gd-u32* idx))

(define-entry run_u32 \"run_u32\" (n)
  (declare (type (unsigned-byte 32) n))
  (dotimes (i n)
    (declare (independent))
    (let ((x (+ i 1)))
      (declare (type (unsigned-byte 32) x))
      (dotimes (r 64) (setq x (logand (+ (* x 2654435761) r) #xFFFFFFFF)))
      (setf (aref *gd-u32* i) x)))
  (aref *gd-u32* 0))

(define-entry set_u8_in \"set_u8_in\" (i v)
  (declare (type (unsigned-byte 32) i) (type (unsigned-byte 8) v))
  (setf (aref *gd-u8-in* i) v)
  0)

(define-entry fill_wide \"fill_wide\" (n v8 v16)
  (declare (type (unsigned-byte 32) n) (type (unsigned-byte 8) v8) (type (unsigned-byte 16) v16))
  (dotimes (i n)
    (setf (aref *gd-u8-out* i) v8)
    (setf (aref *gd-u16-out* i) v16))
  0)

(define-entry get_u8_out \"get_u8_out\" (i)
  (declare (type (unsigned-byte 32) i))
  (aref *gd-u8-out* i))

(define-entry get_u16_out \"get_u16_out\" (i)
  (declare (type (unsigned-byte 32) i))
  (aref *gd-u16-out* i))

(define-entry run_wide \"run_wide\" (n)
  (declare (type (unsigned-byte 32) n))
  (dotimes (i n)
    (declare (independent))
    (let ((x (+ i (aref *gd-u8-in* i) 1)))
      (declare (type (unsigned-byte 32) x))
      (dotimes (r 64) (setq x (logand (+ (* x 2654435761) r) #xFFFFFFFF)))
      (setf (aref *gd-u8-out* i) (logand x #xFF))
      (setf (aref *gd-u16-out* i) (logand (ash x -8) #xFFFF))))
  (aref *gd-u16-out* 0))

(define-entry run_f64 \"run_f64\" ()
  (dotimes (i 256)
    (declare (independent))
    (setf (aref *gd-f64* i) (+ (* (aref *gd-f64* i) 1.5d0) 2.25d0)))
  (aref *gd-f64* 0))

(define-entry set_ro_tbl \"set_ro_tbl\" (i v)
  (declare (type (unsigned-byte 32) i v))
  (setf (aref *gd-ro-tbl* i) v)
  0)

(define-entry get_ro_out \"get_ro_out\" (i)
  (declare (type (unsigned-byte 32) i))
  (aref *gd-ro-out* i))

(define-entry run_ro \"run_ro\" (n)
  (declare (type (unsigned-byte 32) n))
  (dotimes (i n)
    (declare (independent))
    (let ((x (aref *gd-ro-tbl* (logand (* i 17) 262143))))
      (declare (type (unsigned-byte 32) x))
      (dotimes (r 128) (setq x (logand (+ (* x 2654435761) r i) #xFFFFFFFF)))
      (setf (aref *gd-ro-out* i) x)))
  (aref *gd-ro-out* 0))
")

execute_process(COMMAND ${CTIL} --gpu-plan --independent gpu --emit ${OUT}/kernels.c ${ctil_cache_args}
        ${CORE} ${MODEL} ${POOL} ${ISEL_PKG} ${PLANCORE} ${OUT}/kernels.lisp
    OUTPUT_VARIABLE ctil_out ERROR_VARIABLE ctil_err RESULT_VARIABLE rc)
message("${ctil_out}${ctil_err}")
if(NOT rc EQUAL 0)
    message(FATAL_ERROR "gpudispatch_gpu ctil --emit failed (${rc}): ${ctil_out}${ctil_err}")
endif()

set(exe ${OUT}/gpudispatch_run)
set(link_libs ${VKLIB} -lm)
if(NOT WIN32)
    list(APPEND link_libs -ldl -lpthread)
else()
    set(exe ${OUT}/gpudispatch_run.exe)
endif()

xspe_cc_build(${exe}
    FLAGS -std=gnu99 -ffp-contract=off -O2 -Wall -Wextra -Werror -Wno-unused-parameter
          -Wno-unused-variable -Wno-unused-label -Wno-unused-function -Wno-unused-but-set-variable
          -DCTIL_HAVE_VULKAN_H=1 "-DCTIL_GPU_BACKENDS=\"${GPU_BACKENDS}\""
          -I${OUT} -I${VKINC} -I${BTIL} -I${RT} -I${PLATRES} -I${VKRES}
    SOURCES ${RUNNER} ${BTIL}/gpudisp.c
    LINK ${link_libs})

execute_process(COMMAND ${exe} OUTPUT_VARIABLE run_out ERROR_VARIABLE run_err RESULT_VARIABLE run_rc)
message("${run_out}${run_err}")
if(run_out MATCHES "SKIP: ")
    return()
endif()
if(NOT run_rc EQUAL 0)
    message(FATAL_ERROR "gpudispatch_run failed (${run_rc}): ${run_out}${run_err}")
endif()
if(NOT ctil_err MATCHES "GPU refused:.*f64")
    message(FATAL_ERROR "expected 'GPU refused: ... f64' diagnostic in ctil stderr, got: ${ctil_err}")
endif()
if(ctil_err MATCHES "kernel lowering refused")
    message(FATAL_ERROR "the kernel lowering refused a body of the test: ${ctil_err}")
endif()
