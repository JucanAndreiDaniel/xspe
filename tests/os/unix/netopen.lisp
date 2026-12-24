;;;; netopen.lisp - os_netopen: NetBSD's and OpenBSD's tables, and their differences from the shared calls.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.netopen.test
  (:use :cl :core :lib :os.unix))

(in-package :os.netopen.test)

(defparameter *opened* 0 "the flags that reached the host's open")

(defun os.unix:unix-path-open (path len flags)
  (declare (type u32 path len flags) (ignore path len))
  (setq *opened* flags)
  0)

(define-unix-dispatch net netbsd-x86-64)
(define-unix-dispatch neta netbsd-a64)
(define-unix-dispatch open64 openbsd-x86-64)
(define-unix-dispatch opena openbsd-a64)

(defmacro expect (form want)
  (let ((got (eval form)))
    (unless (equal got want)
      (error "os_netopen: ~S is ~S, not ~S" form got want)))
  nil)

;; the versioned calls have new numbers, and their old numbers are in no table
(expect (mapcar (lambda (n) (third (os.netbsd.x86-64::svc-decl n))) '(440 430 427 62))
        ("__fstat50" "__nanosleep50" "__clock_gettime50" nil))
(expect (second (os.netbsd.a64::svc-decl 440)) :fstat)
(expect (second (os.netbsd.x86-64::svc-decl 199)) :lseek)
(expect (mapcar #'first (list (os.netbsd.a64::svc-decl-by-name :openat) (os.openbsd.a64::svc-decl-by-name :openat)
                              (os.openbsd.x86-64::svc-decl-by-name :mmap)))
        (468 321 49))
(expect (list (unix-const 'netbsd-a64 :errno "ENOSYS") (unix-const 'openbsd-a64 :errno "ENOSYS")
              (unix-const 'netbsd-a64 :at "AT_FDCWD") (unix-const 'openbsd-x86-64 :map "MAP_STACK"))
        (78 78 -100 16384))
;; where a call may be made from, and where its number is
(expect (list (unix-conv-fact 'openbsd-x86-64 :from) (unix-conv-fact 'openbsd-a64 :from)
              (unix-conv-fact 'netbsd-a64 :from) (unix-conv-fact 'netbsd-a64 :number))
        (:libc :libc nil :immediate))

(defun show (r)
  (declare (type s64 r))
  (say 0 "-> " (dec r) " (host flags " (oct *opened* 6) ")")
  (setq *opened* 0)
  (unix-reset))

(define-entry main "main" ()
  (mem-write 8 #x1000 104) (mem-write 8 #x1001 105) (mem-write 8 #x1002 0)
  (unix-reset)
  (say-on 0 "write: ")
  (show (net 4 1 #x1000 2 0 0 0))
  (net 1 7 0 0 0 0 0)
  (say 0 "exit: " (udec *unix-stopped*) " " (udec *unix-status*))
  (unix-reset)
  ;; O_WRONLY | O_CREAT | O_TRUNC; then NetBSD's lseek, whose second argument is padding
  (let ((fd (net 5 #x1000 (logior 1 512 1024) 0 0 0 0)))
    (say 0 "open: " (dec fd))
    (show (net 199 fd 99 7 0 0 0))
    (unix-reset))
  (show (opena 321 (wrap 64 -100) #x1000 512 0 0 0))
  (show (net 440 3 #x1000 0 0 0 0))
  (show (neta 197 0 0 0 0 0 0))
  (show (net 197 0 0 0 0 0 0))
  (show (net 439 0 0 0 0 0 0))
  (show (net 62 0 0 0 0 0 0))
  (show (open64 198 0 0 0 0 0 0))
  (show (opena 2 0 0 0 0 0 0)))
