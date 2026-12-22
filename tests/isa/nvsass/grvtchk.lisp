;;;; grvtchk.lisp - the counters and checks of the GRV kernel tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(defvar *grvt-fail* 0)

(defun grvt-chk (label got want)
  (unless (eql got want)
    (incf *grvt-fail*)
    (format t "FAIL ~A: got ~S (#x~X), want ~S (#x~X)~%"
            label got (if (integerp got) got 0) want (if (integerp want) want 0))))

(defun grvt-chk-true (label pred)
  (unless pred
    (incf *grvt-fail*)
    (format t "FAIL ~A: expected true~%" label)))
