;;;; package.lisp - the SYS.NX package: the Nintendo Switch on Horizon's shared area.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.nx
  (:use :cl :core :lib :isa.a64 :sys.horizon)
  (:export #:*nx-cpu* #:*nx-insns* #:*nx-frames*))

(in-package :sys.nx)

(declaim (type a64 *nx-cpu*) (type u64 *nx-insns* *nx-frames*))
(defparameter *nx-cpu* (make-a64))      ; the main thread's registers
(defparameter *nx-insns* 0)             ; guest instructions run
(defparameter *nx-frames* 0)            ; pictures shown (none yet)
