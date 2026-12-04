;;;; package.lisp - the ISA.A64 package: AArch64's A64 instructions at EL0 (docs/a64-from-sail.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.a64
  (:use :cl :core)
  (:export
    ;; the state (state.lisp)
    #:a64 #:make-a64 #:a64-p #:copy-a64 #:a64-x #:a64-nzcv #:a64-pc #:a64-npc #:a64-exc
    #:a64-excl-on #:a64-excl-addr #:a64-excl-size #:a64-excl-lo #:a64-excl-hi
    #:a64-tpidr #:a64-tpidrro #:a64-fpcr #:a64-fpsr #:host-a64-counter #:a64-counter #:+a64-cntfrq+
    #:+exc-none+ #:+exc-illegal+ #:+exc-syscall+ #:+exc-breakpoint+
    ;; the encodings (defa.lisp, gen/enc.lisp)
    #:defa64enc #:defa64 #:defa64w #:a64-encoding #:a64-encodings
    ;; the guest role (exec.lisp)
    #:a64-execute #:a64-decode #:a64-step #:a64-run))
