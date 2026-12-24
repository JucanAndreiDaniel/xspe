;;;; stateslips.lisp - what DEFINE-STATE-VERSION refuses, a form a line (tests/core/devregslips.cmake runs each alone).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(run:define-state-version 1)
(progn (define-state :packages (:sys.toy)) (run:define-state-version 2))
