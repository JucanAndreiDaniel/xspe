;;;; package.lisp - the ISA.RV64 package: RISC-V RV64 (a skeleton: docs/isa.md); exports its state contract.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.rv64
  (:use :cl :core)
  ;; its own BRANCH-TO, not core's (docs/norm.md): deprecated until converted
  (:shadow #:branch-to)
  (:export
    ;; the state (state.lisp)
    #:rv64 #:make-rv64 #:rv64-p #:copy-rv64 #:rv64-x #:rv64-pc #:rv64-npc #:rv64-exc
    #:+exc-none+ #:+exc-illegal+
    ;; the encodings (defrv.lisp, gen/opcodes.lisp)
    #:defrvenc #:defrv #:rv64-encoding #:rv64-encodings
    ;; the guest role (exec.lisp, asm.lisp)
    #:rv64-execute #:rv64-decode #:rv64-step #:rv64-run #:rv64-fetch
    #:rv64-assemble #:rv64-load-program
    ;; the host role (enc.lisp)
    #:rv64-emit32 #:rv64-encoder-name))
