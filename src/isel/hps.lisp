;;;; hps.lisp - the HP Saturn as an isel host: its tiles, from the Saturn's own semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/saturn (docs/isa.md, "As a host"; its pair name is hps, XSPE_PAIR_NAME_saturn),
;;;; made by host-acc.lisp: the working registers A B C D are fixed by the opcode, not by a register field. A
;;;; tile is a field transfer or clear of a fixed field (A, B, W) or the logic of the "f" forms with a fixed
;;;; field. An instruction that writes the Carry too (the arithmetic), reads P (the P and WP fields), the mode
;;;; (SETDEC), the memory or the return stack is none. Prices: src/isa/saturn/cost.lisp.

(in-package :isel)

(define-fixed-host hps
  :registers ((:wa isa.saturn::w 0) (:wb isa.saturn::w 1) (:wc isa.saturn::w 2) (:wd isa.saturn::w 3))
  :cost #'isa.saturn::saturn-insn-cost-units)
