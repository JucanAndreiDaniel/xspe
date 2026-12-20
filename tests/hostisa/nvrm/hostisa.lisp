;;;; hostisa.lisp - verify src/hostisa/gpu/nvrm.lisp hostisa table commands and dependencies.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(let ((h (assoc 'nvrm *hostisas*)))
  (unless h
    (error "nvrm hostisa not registered"))
  (format t "hostisa ~(~a~) row ~s clock ~(~a~)~%"
          (car h) (getf (cdr h) :row) (getf (cdr h) :clock))
  (dolist (cmd '(rm-ioctl submit-pb wait-sem))
    (format t "~(~a~): kind ~(~a~) on ~(~a~) reads ~(~s~) writes ~(~s~) gives ~(~s~) takes ~(~s~)~%"
            cmd
            (hostcmd-prop 'nvrm cmd :kind)
            (hostcmd-prop 'nvrm cmd :on)
            (hostcmd-prop 'nvrm cmd :reads)
            (hostcmd-prop 'nvrm cmd :writes)
            (hostcmd-prop 'nvrm cmd :gives)
            (hostcmd-prop 'nvrm cmd :takes))))
