;;;; rv64.lisp - RV64 as an isel host: its tiles, from the DEFRV semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/rv64 (docs/isa.md, "As a host"). RV64 is
;;;; written with DEFINSN, so the builder every such host shares is its
;;;; whole layer (host.lisp): INSN-TILES 'RV64 (an instruction that writes
;;;; one GPR, or guest memory, and nothing else, with its register fields as
;;;; :i64 operands and its other fields as (:field w)), INSN-LEAF-P,
;;;; INSN-TILE-COST and WIDTH-NORMAL (registers 64 bits wide, fields as wide
;;;; as they are). A pair's front-end (src/isel/<guest>rv64.lisp) binds them
;;;; to *TILE-SOURCE*, *LEAF-P* ... (tile.lisp).
;;;;
;;;; Not done (what a complete RV64 host needs, docs/isa.md): a cost model
;;;; (every tile costs 1 here), constants in registers (LUI/ADDI sequences as
;;;; leaves of kind :i64), the memory model of a guest whose memory is not
;;;; RV64's (guest-memory-model in ppcx86.lisp is the PowerPC/x86 one), and
;;;; every RV64 instruction past the few that have semantics.

(in-package :isel)
