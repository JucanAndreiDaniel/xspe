;;;; package.lisp - the ISA.SM53 package: NVIDIA Maxwell (SM53) shader instructions (docs/a64-from-sail.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.sm53
  (:use :cl :core)
  (:export
    ;; the state (state.lisp)
    #:sm53 #:make-sm53 #:sm53-p #:copy-sm53 #:sm53-r #:sm53-p8 #:sm53-cc #:sm53-cb
    #:sm53-shared #:sm53-local #:sm53-lane #:sm53-mask #:+warp+
    #:sm53-pc #:sm53-npc #:sm53-exc #:+exc-none+ #:+exc-illegal+
    ;; the encodings (defsm.lisp, gen/enc.lisp)
    #:defsm53enc #:defsm53 #:sm53-encoding #:sm53-encodings
    ;; the guest role (exec.lisp)
    #:sm53-execute #:sm53-decode #:sm53-step))
