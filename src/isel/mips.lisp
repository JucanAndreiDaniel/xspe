;;;; mips.lisp - MIPS as an isel host: tiles from any MIPS model's DEFMIPS semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/mips (docs/isa.md, "As a host"), written once
;;;; for every MIPS model (src/isa/mips/model.lisp): a model's tiles are made
;;;; from that model's own semantics, the ones its interpreter runs, by the
;;;; builder every DEFINSN host shares (host.lisp: INSN-TILES, INSN-LEAF-P,
;;;; INSN-TILE-COST, WIDTH-NORMAL). A pair's front-end (mipsmips.lisp) binds
;;;; them to the generic matcher (tile.lisp: *TILE-SOURCE*, *LEAF-P*,
;;;; *BIND-TARGET*). What is MIPS's own here:
;;;;
;;;;  - Exceptions. MIPS instructions raise exceptions on data (an address
;;;;    error, an overflow): (if TEST (raise ...) BODY). SYMEXEC-TRAPS
;;;;    reads such a form as BODY under the trap condition TEST: the value
;;;;    is the instruction's when no TEST holds, and the plan carries the
;;;;    conditions (a recompiler tests them and leaves for the interpreter,
;;;;    which raises). A tile whose instruction can trap (:traps) may only
;;;;    cover a guest instruction that traps on the same inputs: the pair
;;;;    offers trapping tiles only to trapping guest instructions, and
;;;;    verification checks that the host traps only where the guest does.
;;;;  - 32-bit results. A 32-bit MIPS operation reads its operands modulo
;;;;    2^32 and writes (wrap 64 (sext 32 v)) [MIPSIV] 1.4. WIDTH-TIDY writes
;;;;    every value in a normal form where wraps and sign extensions that do
;;;;    not change the bits read are gone (under (sext 32 x) or (wrap 32 x),
;;;;    only x's low 32 bits matter through + - * and the logic operations),
;;;;    and MIPS-BIND-TARGET lets a tile's register operand that the tile
;;;;    uses only modulo 2^32 take any value with the right low 32 bits: the
;;;;    subtree is covered as the 32-bit result (wrap 64 (sext 32 x)), which
;;;;    the 32-bit instructions produce.
;;;;
;;;; Not done (what a complete MIPS host needs, docs/isa.md's checklist): a
;;;; cost model (every tile costs 1 here, 2 for one that can trap, so that a
;;;; non-trapping instruction is preferred), constants in registers (lui/ori
;;;; pairs as leaves of kind :i64), the instructions that read or write
;;;; other state than GPRs and memory (HI/LO, the FPU, VU0, the 128-bit
;;;; halves: symexec reads their accessors as effects, so they are neither
;;;; tiles nor covered), a register map, emitters and the recompiler
;;;; (src/rec for a MIPS host), and the run-time encoders' use
;;;; (src/isa/mips/enc.lisp has them).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(mips-writes mips-bind-target))

  (defun mips-writes (insn &optional (assume (guest-assumptions insn)))
    "what INSN writes when no trap condition holds, latest first, and its trap
     conditions: GUEST-WRITES with the traps apart"
    (guest-writes insn assume :traps t))

  ;; ---- the normal form -----------------------------------------------------------

  ;; ---- operands a tile reads only modulo 2^32 ------------------------------------

  (defun mod-uses (var x &optional m)
    "the largest number of low bits of VAR that X reads (M: of X's own
     value, nil all), or nil when unbounded"
    (cond ((eq x var) (or m :all))
          ((atom x) 0)
          ((eq (car x) 'quote) 0)
          (t (flet ((sub (y n) (mod-uses var y n))
                    (maxu (a b) (if (or (eq a :all) (eq b :all)) :all (max a b))))
               (let ((r (cond ((and (member (car x) '(wrap sext bswap)) (integerp (second x)))
                               (sub (third x) (if m (min m (second x)) (second x))))
                              ((member (car x) '(+ - * logand logior logxor lognot))
                               (reduce #'maxu (mapcar (lambda (y) (sub y m)) (cdr x)) :initial-value 0))
                              ((and (eq (car x) 'ash) (integerp (third x)) (>= (third x) 0))
                               (sub (second x) m))
                              ((member (car x) '(mem-read))
                               (sub (third x) 32))
                              ((eq (car x) 'mem-write)
                               (maxu (sub (third x) 32) (sub (fourth x) (second x))))
                              (t (reduce #'maxu (mapcar (lambda (y) (sub y nil)) (cdr x)) :initial-value 0)))))
                 r)))))

  (defun mips-host (isa)
    "the host table of MIPS model ISA: a DEFINSN host's (INSN-HOST), with
     MIPS-BIND-TARGET"
    (insn-host isa :bind-target #'mips-bind-target))

  (defun mips-bind-target (tile var kind sub)
    "what a tile's operand VAR of KIND bound to SUB must cover: SUB itself
     when it is a register value or a field; when the tile reads VAR only
     modulo 2^32, the 32-bit result (wrap 64 (sext 32 SUB)) (any register
     with SUB's low 32 bits would do); else :reject"
    (cond ((not (eq kind :i64)) sub)
          ((and (consp sub) (or (eq (car sub) :reg)
                                (and (eq (car sub) 'wrap) (eql (second sub) 64))))
           sub)
          (t (let ((u (mod-uses var (getf tile :body))))
               (cond ((and (integerp u) (<= u 32))
                      (let ((*uwidth-leaf* (lambda (x) (and (consp x) (eq (car x) :reg) 64))))
                        (simp (width-tidy `(wrap 64 (sext 32 ,sub))))))
                     ((and (integerp u) (<= u 64)) `(wrap 64 ,sub))
                     (t :reject)))))))
