;;;; core.lisp - os_core: the core the calling thread runs on.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; After ScarletNX's src/nx/nn/os_sync.c (os_core_number) ([SCARLETNX]).
;;;;
;;;; nn::os::GetCurrentCoreNumber and ThreadManagerImplByHorizon's: the core
;;;; the kernel runs the calling thread on, as svcGetCurrentProcessorNumber
;;;; answers, with no SVC.

(in-package :sys.horizon.nn)

(defhook os-core-number ()
  (aref *thr-core* *thr-current*))

(defhook os-core-number-impl (self)
  (aref *thr-core* *thr-current*))
