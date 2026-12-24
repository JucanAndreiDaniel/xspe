;;;; unix.lisp - os_unix: Linux's and FreeBSD's tables, and the shared calls served with each one's numbers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.unix.test
  (:use :cl :core :lib :os.unix))

(in-package :os.unix.test)

(defparameter *opened* 0 "the flags that reached the host's open")

;; a machine's files: every open answers handle 0
(defun os.unix:unix-path-open (path len flags)
  (declare (type u32 path len flags) (ignore path len))
  (setq *opened* flags)
  0)

(define-unix-dispatch x64 linux-x86-64)
(define-unix-dispatch o32 linux-o32)
(define-unix-dispatch i386 linux-i386)
(define-unix-dispatch a64 linux-a64)
(define-unix-dispatch bsd freebsd-x86-64)

;; the declarations, checked as the file is read
(defmacro expect (form want)
  (let ((got (eval form)))
    (unless (equal got want)
      (error "os_unix: ~S is ~S, not ~S" form got want)))
  nil)

;; one call, each system's own number
(expect (mapcar #'first (list (os.linux.x86-64::svc-decl-by-name :write) (os.linux.i386::svc-decl-by-name :write)
                              (os.linux.a64::svc-decl-by-name :write) (os.linux.o32::svc-decl-by-name :write)
                              (os.freebsd.x86-64::svc-decl-by-name :write)))
        (1 4 64 4004 4))
;; the divergences declared: exit_group is _exit, i386's old_mmap is not mmap
(expect (rest (os.linux.x86-64::svc-decl 231))
        (:_exit "exit_group" (:ret :void :args ((os.unix::status :int)))))
(expect (third (os.freebsd.x86-64::svc-decl 1)) "_exit")
(expect (os.linux.i386::svc-decl 90) nil)
;; constants that differ by system and ISA
(expect (list (unix-const 'linux-x86-64 :errno "ENOTEMPTY") (unix-const 'linux-o32 :errno "ENOTEMPTY")
              (unix-const 'freebsd-x86-64 :errno "ENOTEMPTY"))
        (39 93 66))
(expect (list (unix-const 'linux-x86-64 :open "O_CREAT") (unix-const 'linux-o32 :open "O_CREAT")
              (unix-const 'freebsd-x86-64 :open "O_CREAT"))
        (64 256 512))

(defun put (ea a b)
  (declare (type u32 ea a b))
  (mem-write 8 ea a) (mem-write 8 (+ ea 1) b) (mem-write 8 (+ ea 2) 0))

(defun show (r)
  (declare (type s64 r))
  (say 0 "-> " (dec r) " (host flags " (oct *opened* 6) ")")
  (setq *opened* 0)
  (unix-reset))

(defun show-convention (word flag)
  (declare (type u64 word flag))
  (say 0 "word " (hex word 16) " flag " (udec flag)))

(define-entry main "main" ()
  (put #x1000 104 105)
  (unix-reset)
  (say-on 0 "write: ")
  (show (x64 1 1 #x1000 2 0 0 0))
  (x64 231 7 0 0 0 0 0)
  (say 0 "exit_group: " (udec *unix-stopped*) " " (udec *unix-status*))
  (unix-reset)
  ;; O_WRONLY | O_CREAT | O_TRUNC of each system reaches the host as the same flags
  (show (x64 2 #x1000 (logior 1 64 512) 0 0 0 0))
  (show (o32 4005 #x1000 (logior 1 256 512) 0 0 0 0))
  (show (bsd 5 #x1000 (logior 1 512 1024) 0 0 0 0))
  ;; a64 has openat alone, AT_FDCWD -100
  (show (a64 56 (wrap 64 -100) #x1000 64 0 0 0))
  ;; refusals by name: not served, not declared, refused, a flag, a number that is none; o32's ENOSYS is 89
  (show (x64 57 0 0 0 0 0 0))
  (show (x64 41 0 0 0 0 0 0))
  (show (i386 90 0 0 0 0 0 0))
  (show (x64 2 #x1000 65536 0 0 0 0))
  (show (bsd 4095 0 0 0 0 0 0))
  (show (o32 4090 0 0 0 0 0 0))
  ;; a bad descriptor in each convention: Linux's x86-64 gives -9; FreeBSD and o32 flag it and give 9
  (let ((l (x64 1 9 #x1000 2 0 0 0))
        (f (bsd 4 9 #x1000 2 0 0 0))
        (p (o32 4004 9 #x1000 2 0 0 0)))
    (show-convention (unix-result-word linux-x86-64 l) (unix-result-flag linux-x86-64 l))
    (show-convention (unix-result-word freebsd-x86-64 f) (unix-result-flag freebsd-x86-64 f))
    (show-convention (unix-result-word linux-o32 p) (unix-result-flag linux-o32 p))))
