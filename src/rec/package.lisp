;;;; package.lisp - the REC package: the recompiler (guest code -> x86-64 machine code).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :rec
  (:use :cl :core :isa.x86 :isel)
  (:export
    ;; the host register map (regmap.lisp)
    #:*rec-regmap* #:rec-reg
    ;; the run loop (run.lisp): a drop-in for the guest's run loop
    #:rec-run #:rec-run-one #:rec-reset #:rec-step #:rec-translate
    #:*rec-blocks* #:*rec-native* #:*rec-fallback* #:rec-entered #:rec-linked #:*rec-enabled*
    #:rec-ran #:rec-ran-native #:*rec-resets* #:*rec-lock-waits*
    ;; the emitters made from the isel plans (gen.lisp)
    #:rec-native #:rec-ends-block-p #:rec-hook-p #:rec-covered-names))
