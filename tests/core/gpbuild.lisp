;;;; gpbuild.lisp - enable :guest-profile on the active build model (or define a toy one for core tests).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (let ((cur (find-model 'build nil)))
    (if cur
        (let* ((props (copy-list cur))
               (fs (getf props :features)))
          (setf (getf props :features) (if (member :guest-profile fs) fs (cons :guest-profile fs)))
          (register-model 'build props))
        (register-model 'build '(:family build :role :build :machine :toy :features (:guest-profile))))))
