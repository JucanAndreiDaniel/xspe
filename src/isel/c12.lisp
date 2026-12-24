;;;; c12.lisp - CDC's 12-bit line (the 160s, the PPs) as an isel host: its tiles, from the DEFC12 semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/cdc12 (docs/isa.md, "As a host"; its pair name is c12, XSPE_PAIR_NAME_cdc12),
;;;; made by host-acc.lisp: the accumulator A, its file's one register, is fixed. An instruction that reads P
;;;; (the relative modes, the jumps), a channel or the central memory (functions of the state), or loops (the
;;;; block transfers) is no tile. The word in memory is the model's (16-bit cells of the state's own space,
;;;; src/isa/cdc12/state.lisp). A tile costs its time on the model (cost.lisp: storage cycles on the 160s,
;;;; minor cycles on the PPs).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun c12-smem (w a space)
    "the W-bit little-endian value at A of the sampled state's memory (verification)"
    (if *verify-space-read* (funcall *verify-space-read* w a space) (error "c12-smem: no sampled state")))

  (defun c12-sstore (w a v space)
    "store V's low W bits little-endian at A of the sampled state's memory (verification)"
    (if *verify-space-write* (funcall *verify-space-write* w a v space) (error "c12-sstore: no sampled state"))))

(define-fixed-host c12
  :registers ((:a isa.cdc12::gpr isa.cdc12:+ra+))
  :beside ((isa.cdc12:cdc12-wait))              ; the wait flag is the step's
  :memory (:order :le :space-read c12-smem :space-write c12-sstore)
  :cost #'isa.cdc12:cdc12-insn-cost-units)
