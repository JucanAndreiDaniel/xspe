;;;; erratabox.lisp - baseline row loaded before tests/core/errataslips.lisp so duplicate-row rejection is tested.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(deferrata dup-row
  :models (m0)
  :blame :chip
  :worst :slow
  :what "baseline row for duplicate test"
  :source (:doc "[TEST]")
  :effect (:flush :kind :k))
