;;;; sftest.lisp - SiFive Test Finisher (sifive,test0) MMIO poweroff/reboot/exit-code register.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [SIFIVE-TEST] (SiFive FE310 / QEMU sifive_test specification, *unverified*):
;;;;   000h  FINISHER  (RW) reads 0; writing encodes command in bits 15:0 and
;;;;                   exit code in bits 31:16:
;;;;                     3333h  FAIL  (poweroff with failure; code = bits 31:16, or 1 if 0)
;;;;                     5555h  PASS  (poweroff with success; code = 0)
;;;;                     7777h  RESET (system reboot/reset request; code = 0).

(in-package :dev.misc.sftest)

;; Finisher command codes ([SIFIVE-TEST], *unverified*)
(defconstant +sftest-fail+ #x3333)
(defconstant +sftest-pass+ #x5555)
(defconstant +sftest-reset+ #x7777)

;; Latched machine actions
(defconstant +sftest-act-none+ 0)
(defconstant +sftest-act-fail+ 1)
(defconstant +sftest-act-pass+ 2)
(defconstant +sftest-act-reset+ 3)

(defconstant +rf-sftest-cmd+ 0)

(defstruct (sftest (:include dev))
  (action +sftest-act-none+ :type u8)
  (exit-code 0 :type u16)
  (halted 0 :type u8)
  (last-word 0 :type u32))

(defun sftest-halted-p (f)
  (declare (type sftest f))
  (= (sftest-halted f) 1))

(defun sftest-finisher-write (f written)
  (declare (type sftest f) (type u32 written))
  (let ((status (logand written #xFFFF))
        (code (ldb (byte 16 16) written)))
    (declare (type u32 status code))
    (setf (sftest-last-word f) written)
    (cond ((= status +sftest-fail+)
           (setf (sftest-action f) +sftest-act-fail+
                 (sftest-exit-code f) (wrap 16 (if (= code 0) 1 code))
                 (sftest-halted f) 1))
          ((= status +sftest-pass+)
           (setf (sftest-action f) +sftest-act-pass+
                 (sftest-exit-code f) 0
                 (sftest-halted f) 1))
          ((= status +sftest-reset+)
           (setf (sftest-action f) +sftest-act-reset+
                 (sftest-exit-code f) 0
                 (sftest-halted f) 1))
          (t
           (dev-refuse f +rf-sftest-cmd+ "sftest: unknown finisher value " (hex written 8)))))
  nil)

(defdevice sftest :size #x1000 :width 32 :order :le :lanes t :state (sftest f :declared t) :rest 0)
(defdevreg sftest finisher #x000 :keep 0 :read 0 :write ((sftest-finisher-write f written)))

(define-device-access sftest)

(defun sftest-reset (f)
  (declare (type sftest f))
  (dev-reset f)
  (sftest-registers-reset f)
  (setf (sftest-action f) +sftest-act-none+
        (sftest-exit-code f) 0
        (sftest-halted f) 0
        (sftest-last-word f) 0)
  nil)
