;;;; prop1.lisp - the Propeller 1 as an isel host: its tiles, from the DEFPROP1-OP semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#3427): the tile is the pending write of the cog's pipeline, (if <CON> value old) into PROP1-WBVAL,
;;; read under the tile's own field values (WR, S a register). Wanted: INSN-HOST keys for both.
;;;; The host layer of src/isa/prop1 (docs/isa.md, "As a host"), made by the
;;;; builder that every DEFINSN host shares (host.lisp: INSN-TILE), with what
;;;; is the cog's own:
;;;;
;;;;  - The registers are the cog's longs $000-$1EF (:reg n). The special
;;;;    registers $1F0-$1FF are never a host's register: the guest
;;;;    assumptions number the register fields from 1.
;;;;  - A tile is the instruction with WR, without WZ and WC, with S a
;;;;    register (I = 0) and CON = always (1111). Symbolic execution gives
;;;;    the pending write of the pipeline, (if <CON holds> value old): the
;;;;    tile's result is VALUE into D. The clocks and the pipeline's
;;;;    bookkeeping fall away, and the calls of the pure PARITY32 and REV32
;;;;    (the C flag's parity, REV) are no effects.
;;;;  - An instruction whose value reads a flag (ADDX, MUXC, SUMC ...), the
;;;;    hub (RDLONG ...) or the counter is no tile, nor one that jumps.
;;;;
;;;; Prices: the Master Table's clocks (4 for each tile).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(prop1-insn-result prop1-host prop1-tiles prop1-prop1-tilings verify-prop1))

  (defparameter *prop1-tile-assumptions*
    '((isa.prop1::r . 1) (isa.prop1::i . 0) (isa.prop1::z . 0) (isa.prop1::c . 0))
    "a tile's effects: WR, S a register, no WZ, no WC")

  (defun prop1-place-p (w slot)
    (and (consp (car w)) (eq (caar w) :place) (consp (second (car w))) (eq (car (second (car w))) slot)))

  (defun prop1-insn-result (insn)
    "-> (:reg d), the value that INSN writes into D under CON = always, and its traps; nil when it is no tile"
    (multiple-value-bind (w traps)
        (tile-writes insn (append *prop1-tile-assumptions* (guest-assumptions insn)))
      (when (and (listp w) (every #'consp w) (null traps))
        (let* ((w (latest-writes w))
               (val (find-if (lambda (x) (prop1-place-p x 'isa.prop1::prop1-wbval)) w))
               (rest (remove-if (lambda (x)
                                  (or (prop1-place-p x 'isa.prop1::prop1-wbval)
                                      (prop1-place-p x 'isa.prop1::prop1-wben)
                                      (prop1-place-p x 'isa.prop1::prop1-wbaddr)
                                      (prop1-place-p x 'isa.prop1::prop1-clocks)
                                      ;; the flag reads of the condition
                                      (and (consp (car x)) (eq (caar x) :effect)
                                           (member (second (car x)) '(isa.prop1:prop1-cf isa.prop1:prop1-zf
                                                                  isa.prop1::parity32 isa.prop1::rev32)))))
                                w))
               (e (cdr val)))
          (when (and val (null rest) (consp e) (eq (car e) 'if) (tree-has 'isa.prop1::con (second e)))
            (let ((v (third e)))
              (when (and (not (reads-other-state-p v)) (not (tree-has 'cpu v)))
                (values '(:reg isa.prop1::d) v nil))))))))

  (defvar *prop1-tiles* nil)

  (defun prop1-tiles ()
    (or *prop1-tiles*
        (setq *prop1-tiles*
              (loop for i in (isa-insn-list 'isa.prop1:prop1)
                    for tl = (insn-tile i #'prop1-insn-result)
                    when tl collect tl))))

  (defun prop1-host ()
    "the host table (tile.lisp) of the Propeller 1"
    (insn-host 'isa.prop1:prop1
               :tiles #'prop1-tiles
               :cost (lambda (op kind) (declare (ignore op kind)) 4)
               :bind-target (width-bind-target 32)))

  (defun prop1-guest-result (insn)
    (multiple-value-bind (key e) (prop1-insn-result insn)
      (when key (values (second key) (width-normal e insn) nil))))

  (defun prop1-prop1-tilings ()
    "for each Propeller 1 instruction with a tile's form: (name cost plan dest guards traps)"
    (insn-pair-tilings 'isa.prop1:prop1 (prop1-host) :result #'prop1-guest-result :uwidth t))

  (defun verify-prop1 (name plan dest traps samples)
    (verify-insn-pair 'isa.prop1:prop1 (prop1-host) name plan dest traps samples)))
