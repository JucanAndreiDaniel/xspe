;;;; main.lisp - cxxparse: the C++ front end's parser on a file
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; cxxparse [--tree] [-t TARGET] FILE: preprocess and parse FILE, then write "ok" or the place and the
;;;; reason. The exit status is 0, 1 (refused or a syntax error) or 2 (the file, or the preprocessor).

(in-package :xcc.cxx)

(defun cxxparse ()
  (let ((tree 0) (at 0) (tg (host-target)) (s (xcc::tx xcc::nscr)) (n 0))
    (declare (type (unsigned-byte 32) tree at tg s n))
    (loop
      (setf (xcc::tx xcc::nscr) s)
      (setq n (arg-read at))
      (cond
        ((and (= n 6) (= (xcc::tx xcc::scr s) 45) (= (xcc::tx xcc::scr (+ s 1)) 45)
              (= (xcc::tx xcc::scr (+ s 2)) 116) (= (xcc::tx xcc::scr (+ s 3)) 114)
              (= (xcc::tx xcc::scr (+ s 4)) 101) (= (xcc::tx xcc::scr (+ s 5)) 101))
         (setq tree 1 at (+ at 1)))
        ((and (= n 2) (= (xcc::tx xcc::scr s) 45) (= (xcc::tx xcc::scr (+ s 1)) 116))
         (setf (xcc::tx xcc::nscr) s)
         (setq n (arg-read (+ at 1)))
         (let ((found (if (= n 0) #xFFFFFFFF (xcc::target-find-scr s n))))
           (declare (type (unsigned-byte 32) found))
           (when (= found #xFFFFFFFF)
             (host-write-string "cxxparse: unknown target") (host-newline)
             (return-from cxxparse 2))
           (setq tg found at (+ at 2))))
        (t (return))))
    (if (= n 0)
        (progn (host-write-string "usage: cxxparse [--tree] [-t TARGET] FILE") (host-newline) 2)
        (let ((start (xcc::text-read-file s n)) (name (xcc::fname-from-scr s n)) (len 0))
          (declare (type (unsigned-byte 32) start name len))
          (setf (xcc::tx xcc::nscr) s)
          (if (= start #xFFFFFFFF)
              (progn (host-write-string "cxxparse: cannot read the file") (host-newline) 2)
              (progn
                (loop while (/= (xcc::tx xcc::text (+ start len)) 0) do (setq len (+ len 1)))
                (let ((ntok (cxx-preprocess name n start len tg)))
                  (declare (type (unsigned-byte 32) ntok))
                  (cond ((= ntok 0)
                         (dotimes (k (xcc::pp xcc::nperr)) (host-write-char (xcc::pp xcc::perr k)))
                         (when (/= (xcc::tx xcc::full) 0)
                           (host-write-string "a capacity is full: ")
                           (host-write-dec (xcc::tx xcc::full)))
                         (host-newline)
                         2)
                        (t (setq *prune-ast* (if (= tree 1) 0 1) *lazy-bodies* 0)
                           (let ((status (cxx-parse ntok)))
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
