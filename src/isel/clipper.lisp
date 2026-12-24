;;;; clipper.lisp - the CLIPPER as an isel host: its tiles, from the DEFCLIP semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; The host layer of src/isa/clipper (docs/isa.md, "As a host"), made by
;;;; the builder that every DEFINSN host shares (host.lisp: INSN-HOST,
;;;; INSN-TILE, WIDTH-NORMAL), with what is the CLIPPER's own:
;;;;
;;;;  - R0-R15 are the GPRs (:reg n), 32 bits, with no wired zero.
;;;;  - The condition codes. An instruction that sets C, V, Z, N writes those
;;;;    fields of PSW (DEFREGS :codes): the tile says it clobbers PSW
;;;;    (:clobbers (:psw)). An instruction that reads a flag (ADDWC, SUBWC,
;;;;    B*) reads other state: no tile.
;;;;  - The shifts' values (SHA-RES, SHA-V, SHL-RES, ROT-RES) are pure
;;;;    functions of the state's values: their calls are no effects.
;;;;  - Memory. A store (set-mem) is an effect tile; a load is a register
;;;;    result of a memory read, as the other DEFINSN hosts have them.
;;;;  - Floating point. An FP operation writes PSW's FP flags (CLIP-FFLAGS,
;;;;    a call with the state) and can trap: it is no tile yet (README,
;;;;    the open question on the FP tiles).
;;;;
;;;; Prices: the sources give no cycle table for the C100 that the kit can
;;;; read (the data sheet gives cycles in a table of the scan, not typed
;;;; here): a tile costs its length in parcels (ISA-INSN-BYTES / 2), the
;;;; fetch cost of the instruction. The README names this choice.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(clipper-host clipper-tiles clipper-clipper-tilings verify-clipper))

  (defparameter *clipper-pure*
    '(isa.clipper::sha-res isa.clipper::sha-v isa.clipper::shl-res isa.clipper::rot-res)
    "the shifts' values: functions of their arguments, whose calls are no effects (*PURE-FNS*)")

  (defun clipper-insn-result (insn)
    (let ((*pure-fns* (append *clipper-pure* *pure-fns*))) (host-insn-result insn)))

  (defun clipper-tiles ()
    (let ((*pure-fns* (append *clipper-pure* *pure-fns*))) (insn-tiles 'isa.clipper:clipper)))

  (defun clipper-host ()
    "the host table (tile.lisp) of the CLIPPER"
    (insn-host 'isa.clipper:clipper
               :tiles #'clipper-tiles
               :cost (lambda (op kind)
                       (declare (ignore kind))
                       (/ (isa-insn-bytes 'isa.clipper:clipper op) 2))))

  (defun clipper-clipper-tilings ()
    "for each CLIPPER instruction with one register result or a store: (name cost plan dest guards traps)"
    (insn-pair-tilings 'isa.clipper:clipper (clipper-host) :result (insn-pair-result-from #'clipper-insn-result) :uwidth t))

  (defun verify-clipper (name plan dest traps samples)
    "VERIFY-INSN-PAIR of the CLIPPER instruction NAME's PLAN on the CLIPPER"
    (verify-insn-pair 'isa.clipper:clipper (clipper-host) name plan dest traps samples)))
