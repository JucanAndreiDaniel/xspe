;;;; dfly.lisp - os_dragonfly: DragonFly BSD's table, and the shared calls served with its numbers and words.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.dragonfly.test
  (:use :cl :core :lib :os.unix))

(in-package :os.dragonfly.test)

(defparameter *opened* 0 "the flags that reached the host's open")

;; a machine's files: every open answers handle 0
(defun os.unix:unix-path-open (path len flags)
  (declare (type u32 path len flags) (ignore path len))
  (setq *opened* flags)
  0)

(define-unix-dispatch dfly dragonfly-x86-64)

;; the declarations, checked as the file is read
(defmacro expect (form want)
  (let ((got (eval form)))
    (unless (equal got want)
      (error "os_dragonfly: ~S is ~S, not ~S" form got want)))
  nil)

;; its own numbers, and "exit" for a process's end
(expect (mapcar (lambda (k) (first (os.dragonfly.x86-64::svc-decl-by-name k))) '(:write :lseek :openat :_exit))
        (4 199 504 1))
(expect (third (os.dragonfly.x86-64::svc-decl 1)) "exit")
;; the padding word before a 64-bit offset is no argument
(expect (list (os.unix::unix-call-words 'dragonfly-x86-64 "lseek" "lseek")
              (os.unix::unix-call-words 'dragonfly-x86-64 "ftruncate" "ftruncate")
              (os.unix::unix-call-words 'dragonfly-x86-64 "mmap" "mmap"))
        ((0 2 3) (0 2) (0 1 2 3 4 6)))
(expect (list (unix-const 'dragonfly-x86-64 :errno "ENOSYS") (unix-const 'dragonfly-x86-64 :open "O_CREAT"))
        (78 512))

(defun show (r)
  (declare (type s64 r))
  (say 0 "-> " (dec r) " (host flags " (oct *opened* 6) ")")
  (setq *opened* 0))

(define-entry main "main" ()
  (mem-write 8 #x1000 104) (mem-write 8 #x1001 105) (mem-write 8 #x1002 0)
  (unix-reset)
  (say-on 0 "write: ")
  (show (dfly 4 1 #x1000 2 0 0 0))
  ;; O_WRONLY | O_CREAT | O_TRUNC reaches the host as the flags the other systems give it
  (show (dfly 5 #x1000 (logior 1 512 1024) 0 0 0 0))
  ;; AT_FDCWD is 0xFFFAFDCD, read as 32 bits
  (show (dfly 504 #xFFFAFDCD #x1000 0 0 0 0))
  (show (dfly 504 5 #x1000 0 0 0 0))
  ;; lseek's whence is its fourth word: 9 there is EINVAL, whatever the padding word holds
  (show (dfly 199 3 0 0 9 0 0))
  ;; refusals by name: declared and not served, not described, a number that is none
  (show (dfly 197 0 0 0 0 0 0))
  (show (dfly 476 0 0 0 0 0 0))
  (show (dfly 17 0 0 0 0 0 0))
  (show (dfly 4095 0 0 0 0 0 0))
  ;; a bad descriptor: the flag is set and the word is the positive errno
  (let ((r (dfly 4 9 #x1000 2 0 0 0)))
    (say 0 "word " (hex (unix-result-word dragonfly-x86-64 r) 16) " flag "
         (udec (unix-result-flag dragonfly-x86-64 r))))
  (dfly 1 7 0 0 0 0 0)
  (say 0 "exit: " (udec *unix-stopped*) " " (udec *unix-status*)))
