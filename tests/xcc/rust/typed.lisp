;;;; typed.lisp - a test driver of the Rust checker: a source, the verdict and the types
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :xcc.rust)

(defun check (text)
  "check TEXT: the verdict, and for a typed program its functions and locals"
  (load-source text)
  (format t "%% ~A~%" text)
  (let ((s (rs-check)))
    (if (= s +ck-syntax+)
        (progn (host-write-string "  ! syntax ") (rs-report (rs-parse)))
        (progn (host-write-string (if (= s +ck-ok+) "  = " "  ! "))
               (rs-check-report s)
               (when (= s +ck-ok+) (rs-check-dump))))))
