;; save states and the guest's open files (the unix resolute; statefs.c): a file is named by the guest's path, so a
;; state saved under one fs root reopens it under the root it is loaded with; a file that cannot be reopened is said
;; with both paths; the guest's timebase goes on from the clock a state recorded, so it never goes back when the
;; state comes from longer into another boot; a state of an earlier version (KITSTAT1 to 3) is refused, naming both
(defpackage :statefs-test (:use :common-lisp :core))
(in-package :statefs-test)
(declaim (type (unsigned-byte 32) *kept*))
(defvar *kept* 7)
(in-package :core)
(define-state :packages (:statefs-test))
(defhost host-test-statefs () nil nil)
(define-entry main "main" ()
  (setq statefs-test::*kept* (+ statefs-test::*kept* 1))
  (host-test-statefs)
  nil)
