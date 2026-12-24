;;;; main.lisp - cxxparse: the C++ front end's parser on a file
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; cxxparse [--tree] FILE: preprocess and parse FILE, then write "ok" or the place and the reason. The
;;;; exit status is 0, 1 (refused or a syntax error) or 2 (the file, or the preprocessor).

(in-package :xcc.cxx)

(defun arg-read (i)
  "argument I's bytes after xcc's scratch -> its length"
  (declare (type (unsigned-byte 32) i))
  (let ((n (lib::host-arg i xcc::+io+ 4000)) (at (xcc::tx xcc::nscr)))
    (declare (type (signed-byte 32) n) (type (unsigned-byte 32) at))
    (if (< n 0)
        0
        (progn
          (dotimes (k n) (xcc::scr-byte (mem-read 8 (+ xcc::+io+ k))))
          (- (xcc::tx xcc::nscr) at)))))

(defun host-target ()
  (let ((s (xcc::tx xcc::nscr)))
    (declare (type (unsigned-byte 32) s))
    (xcc::scr-lit "x86_64-sysv")
    (prog1 (xcc::target-find-scr s (- (xcc::tx xcc::nscr) s)) (setf (xcc::tx xcc::nscr) s))))

(defun cxxparse ()
  (let ((tree 0) (at 0) (s (xcc::tx xcc::nscr)) (n 0))
    (declare (type (unsigned-byte 32) tree at s n))
    (setq n (arg-read 0))
    (when (and (= n 6) (= (xcc::tx xcc::scr s) 45) (= (xcc::tx xcc::scr (+ s 2)) 116))
      (setq tree 1 at 1))
    (setf (xcc::tx xcc::nscr) s)
    (setq n (arg-read at))
    (if (= n 0)
        (progn (host-write-string "usage: cxxparse [--tree] FILE") (host-newline) 2)
        (let ((start (xcc::text-read-file s n)) (name (xcc::fname-from-scr s n)) (len 0))
          (declare (type (unsigned-byte 32) start name len))
          (setf (xcc::tx xcc::nscr) s)
          (if (= start #xFFFFFFFF)
              (progn (host-write-string "cxxparse: cannot read the file") (host-newline) 2)
              (progn
                (loop while (/= (xcc::tx xcc::text (+ start len)) 0) do (setq len (+ len 1)))
                (let ((ntok (cxx-preprocess name n start len (host-target))))
                  (declare (type (unsigned-byte 32) ntok))
                  (cond ((= ntok 0)
                         (dotimes (k (xcc::pp xcc::nperr)) (host-write-char (xcc::pp xcc::perr k)))
                         (when (/= (xcc::tx xcc::full) 0)
                           (host-write-string "a capacity is full: ")
                           (host-write-dec (xcc::tx xcc::full)))
                         (host-newline)
                         2)
                        (t (let ((status (cxx-parse ntok)))
                             (declare (type (unsigned-byte 32) status))
                             (if (and (= status +cxx-ok+) (= tree 1))
                                 (dotimes (k (aref *nd-n* *root*))
                                   (cxx-dump (child *root* k) 0)
                                   (host-newline))
                                 (cxx-report status))
                             (if (= status +cxx-ok+) 0 1)))))))))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (setq core::*own-command-line* t))

(define-entry main "main" ()
  (run:host-exit-status (cxxparse)))
