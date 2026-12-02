;;;; package.lisp - the ISA.A32 package: AArch32's A32, T32 and T16 instructions at EL0 (docs/a32-from-sail.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.a32
  (:use :cl :core)
  (:export
    ;; the state (state.lisp)
    #:arm #:make-arm #:arm-p #:copy-arm #:arm-r #:arm-cpsr #:arm-pc #:arm-npc #:arm-exc
    #:+exc-none+ #:+exc-illegal+ #:+exc-unpredictable+ #:+exc-syscall+ #:+exc-breakpoint+ #:+exc-alignment+
    ;; the encodings (defa.lisp, gen/enc.lisp)
    #:defa32enc #:defa32 #:deft32 #:deft16 #:a32-encoding #:a32-encodings
    ;; the guest role (exec.lisp)
    #:a32-execute #:t32-execute #:t16-execute #:a32-decode #:t32-decode #:t16-decode
    #:arm-step #:arm-run))
