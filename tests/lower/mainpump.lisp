;; the main thread's wait for the machine lock, which pumps the window's events on a host that gives them to no other
;; thread (unix.c, CTIL_MAIN_PUMP; mainpump.c)
(defpackage :mainpump-test (:use :common-lisp :core))
(in-package :core)
(defhost host-test-mainpump () nil nil)
(define-entry main "main" ()
  (host-test-mainpump)
  nil)
