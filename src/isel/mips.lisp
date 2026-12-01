;;;; mips.lisp - MIPS as an isel host: tiles from any MIPS model's DEFMIPS semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/mips (docs/isa.md, "As a host"), written once
;;;; for every MIPS model (src/isa/mips/model.lisp): a model's tiles are made
;;;; from that model's own semantics, the ones its interpreter runs, as
;;;; rv64.lisp makes RV64's. A pair's front-end (mipsmips.lisp) binds them to
;;;; the generic matcher (tile.lisp: *TILE-SOURCE*, *LEAF-P*, *BIND-TARGET*).
;;;;
;;;;  - A tile is an instruction that writes one GPR field (rd or rt) and
;;;;    nothing else, or guest memory and nothing else, run symbolically
;;;;    (symexec) with rd, rs, rt nonzero and distinct (r0 is the zero
;;;;    register: a guard of the plan). Its body is that value; its
;;;;    parameters are the register fields it reads, kind :i64 (a 64-bit
;;;;    register, as the R5900's are; a 32-bit model's registers hold
;;;;    zero-extended values, which its own tiles say), and the fields it
;;;;    uses as values, kind (:field w) (an unsigned w-bit field, as
;;;;    encoded: immediates, shift amounts).
;;;;  - Exceptions. MIPS instructions raise exceptions on data (an address
;;;;    error, an overflow): (if TEST (raise ...) BODY). MIPS-SPLIT-TRAPS
;;;;    reads such a form as BODY under the trap condition TEST: the value
;;;;    is the instruction's when no TEST holds, and the plan carries the
;;;;    conditions (a recompiler tests them and leaves for the interpreter,
;;;;    which raises). A tile whose instruction can trap (:traps) may only
;;;;    cover a guest instruction that traps on the same inputs: the pair
;;;;    offers trapping tiles only to trapping guest instructions, and
;;;;    verification checks that the host traps only where the guest does.
;;;;  - 32-bit results. A 32-bit MIPS operation reads its operands modulo
;;;;    2^32 and writes (wrap 64 (sext 32 v)) [MIPSIV] 1.4. MIPS-TIDY writes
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
  (export '(mips-tiles mips-normal mips-tidy mips-writes mips-assumptions mips-leaf-p
            mips-bind-target mips-split-traps mips-tile-cost *mips-host*))

  (defun tree-has (x tree)
    (or (equal x tree) (and (consp tree) (some (lambda (y) (tree-has x y)) tree))))

  (defparameter *mips-assume* '(("RD" . 1) ("RS" . 2) ("RT" . 3))
    "the register fields' values assumed when running a body symbolically")

  (defun gpr-field-p (f body)
    "does BODY use field F as a GPR number: (gpr f), or the register of a
     load in flight ((setf (mips-ldr cpu) f ...), the R3000A's)?"
    (or (tree-has (list :reg f) body)
        (labels ((walk (x)
                   (and (consp x)
                        (or (and (eq (car x) 'setf)
                                 (loop for (place v) on (cdr x) by #'cddr
                                       thereis (and (equal place '(isa.mips:mips-ldr cpu)) (eq v f))))
                            (some #'walk x)))))
          (walk body))))

  (defun mips-assumptions (insn)
    "the assumed values of INSN's fields that it uses as GPR numbers; a
     field of the same name that numbers another register (mfc0's rd) is
     left free"
    (let ((body (insn-canon insn)))
      (loop for f in (insn-fields insn)
            for a = (assoc (symbol-name (first f)) *mips-assume* :test #'string=)
            when (and a (gpr-field-p (first f) body)) collect (cons (first f) (cdr a)))))

  ;; ---- traps ---------------------------------------------------------------------

  (defun raise-form-p (x)
    "(setf (mips-exc cpu) code): RAISE, canonical; or a PROGN of state writes
     ending in one (RAISE-ADDRESS, mips1.lisp: BadVAddr, then the
     exception): what the exception records happens only when it is
     raised, so it belongs to the trap, not to the instruction's result"
    (and (consp x)
         (or (and (eq (car x) 'setf) (= (length x) 3)
                  (consp (second x)) (string= (symbol-name (car (second x))) "MIPS-EXC"))
             (and (eq (car x) 'progn) (cdr x)
                  (raise-form-p (car (last x)))
                  (every (lambda (y) (and (consp y) (eq (car y) 'setf))) (butlast (cdr x)))))))

  (defun mips-trap (test)
    "a marker: symexec records the call (with TEST over the instruction's
     inputs) as an effect, which MIPS-WRITES takes out as a trap condition"
    test)

  (defun mips-split-traps (forms)
    "FORMS with each (if TEST (raise ...) ELSE) replaced by (progn
     (mips-trap TEST) ELSE)"
    (labels ((walk (x)
               (cond ((atom x) x)
                     ((eq (car x) 'quote) x)
                     ((and (eq (car x) 'if) (= (length x) 4) (raise-form-p (third x)))
                      (list 'progn (list 'mips-trap (walk (second x))) (walk (fourth x))))
                     (t (mapcar #'walk x)))))
      (mapcar #'walk forms)))

  (defun mips-writes (insn &optional (assume (mips-assumptions insn)))
    "what INSN writes when no trap condition holds (symexec under the field
     values ASSUME), latest first, and its trap conditions (expressions over
     its inputs, as symexec computed them)"
    (let* ((*assume* assume)
           (w (symexec (mips-split-traps (insn-canon insn)))))
      (values (remove-if (lambda (x) (equal (car x) '(:effect mips-trap))) w)
              (loop for x in (reverse w)
                    when (equal (car x) '(:effect mips-trap))
                      collect (if (eq (cdr x) :unknown) :unknown (second (cdr x)))))))

  ;; ---- the normal form -----------------------------------------------------------

  (defun strip-low (x n)
    "X with the wraps and sign extensions of width >= N removed where only
     X's low N bits are read: through + - * and the logic operations and
     left shifts by a constant"
    (cond ((atom x) x)
          ((and (member (car x) '(wrap sext)) (integerp (second x)) (>= (second x) n))
           (strip-low (third x) n))
          ((member (car x) '(+ - * logand logior logxor lognot))
           (cons (car x) (mapcar (lambda (y) (strip-low y n)) (cdr x))))
          ((and (eq (car x) 'ash) (integerp (third x)) (>= (third x) 0))
           (list 'ash (strip-low (second x) n) (third x)))
          (t x)))

  (defun mips-tidy (x)
    "X in MIPS normal form (see the header), bottom up"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          (t (let ((x (cons (car x) (mapcar #'mips-tidy (cdr x)))))
               (cond ((and (member (car x) '(wrap sext)) (integerp (second x)))
                      (let* ((n (second x)) (y (strip-low (third x) n)) (w (uwidth y)))
                        (cond ((and (eq (car x) 'sext) w (< w n)) y)
                              ((and (eq (car x) 'wrap) w (<= w n)) y)
                              (t (list (car x) n y)))))
                     (t x))))))

  (defun mips-uwidth-leaf (insn)
    (lambda (x)
      (cond ((and (consp x) (eq (car x) :reg)) 64)
            ((symbolp x) (third (find x (insn-fields insn) :key #'first)))
            (t nil))))

  (defun mips-normal (e insn)
    "E as a register value (or a store) in normal form: (:reg r) is 64 bits,
     a field of INSN as wide as it is"
    (let ((*uwidth-leaf* (mips-uwidth-leaf insn)))
      (flet ((norm (x) (let ((y (simp (mips-tidy (simp x)))))
                         (loop for z = (simp (mips-tidy y)) until (equal z y) do (setq y z))
                         y)))
        (if (and (consp e) (eq (car e) 'mem-write))
            (list (first e) (second e) (norm (third e)) (norm `(wrap ,(second e) ,(fourth e))))
            (norm `(wrap 64 ,e))))))

  ;; ---- tiles ---------------------------------------------------------------------

  (defun reads-other-state-p (x)
    "does X read a register other than a GPR ((:rf F ...), (:flag F ...): HI,
     LO, coprocessor registers), which MIPS tiles and pairs do not carry as operands?"
    (and (consp x) (not (eq (car x) 'quote))
         (or (member (car x) '(:rf :flag)) (some #'reads-other-state-p x))))

  (defun mips-result (insn)
    "-> the key of INSN's one write ((:reg f) or (:effect mem-write)), its
     value, and the trap conditions; nil when it writes anything else, or
     reads a register other than a GPR"
    (multiple-value-bind (w traps) (mips-writes insn)
      (let ((key (car (first w))) (e (cdr (first w))))
        (when (and (= (length w) 1) (not (eq e :unknown)) (consp key) (not (member :unknown traps))
                   (not (reads-other-state-p e)) (notany #'reads-other-state-p traps)
                   (or (and (eq (car key) :reg) (symbolp (second key)))
                       (and (eq (car key) :effect) (eq (second key) 'mem-write) (consp e))))
          (values key e traps)))))

  (defun mips-tile (insn)
    "the tile of INSN (a DEFMIPS instruction of any model), or nil"
    (multiple-value-bind (key e traps) (mips-result insn)
      (when key
        (let* ((store (eq (car key) :effect))
               (body (mips-normal e insn))
               (tr (mapcar (lambda (x) (mips-normal `(b2i ,x) insn)) traps))
               (regs (loop for f in (insn-fields insn)
                           when (or (tree-has (list :reg (first f)) body) (tree-has (list :reg (first f)) tr))
                             collect (first f)))
               (imms (loop for f in (insn-fields insn)
                           when (and (not (member (first f) regs))
                                     (or (tree-has (first f) body) (tree-has (first f) tr)))
                             collect f))
               (vars (mapcar (lambda (r) (cons (list :reg r) r)) regs)))
          (list :op (insn-name insn)
                :rkind (if store :effect :i64)
                :params (append regs (mapcar #'first imms))
                :okinds (append (mapcar (lambda (r) (declare (ignore r)) :i64) regs)
                                (mapcar (lambda (f) (list :field (third f))) imms))
                :body (sublis vars body :test #'equal)
                :traps (sublis vars tr :test #'equal))))))

  (defvar *mips-tiles* (make-hash-table :test 'eq) "model ISA -> its tiles")

  (defun mips-tiles (isa)
    "the tiles of the MIPS model ISA (r5900, r3000a ...)"
    (or (gethash isa *mips-tiles*)
        (setf (gethash isa *mips-tiles*) (remove nil (mapcar #'mips-tile (isa-insn-list isa))))))

  (defvar *mips-host* nil "the host model's ISA (r5900 ...), bound by a pair")

  (defun mips-tile-cost (op kind)
    "no MIPS cost model yet: 1 per tile of *MIPS-HOST*; 2 for one that can trap"
    (declare (ignore kind))
    (let ((tl (find op (mips-tiles *mips-host*) :key (lambda (x) (getf x :op)))))
      (if (and tl (getf tl :traps)) 2 1)))

  (defun mips-leaf-p (expr kind fields)
    "is EXPR a free operand of KIND: a register for :i64; for (:field w) a
     guest field of at most w bits (FIELDS: ((name . width) ...)) or a
     constant in [0, 2^w)"
    (cond ((eq kind :i64) (and (consp expr) (eq (car expr) :reg)))
          ((and (consp kind) (eq (car kind) :field))
           (or (and (integerp expr) (<= 0 expr) (< expr (ash 1 (second kind))))
               (and (symbolp expr) (let ((w (cdr (assoc expr fields)))) (and w (<= w (second kind)))))))
          (t nil)))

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
                        (simp (mips-tidy `(wrap 64 (sext 32 ,sub))))))
                     ((and (integerp u) (<= u 64)) `(wrap 64 ,sub))
                     (t :reject)))))))
