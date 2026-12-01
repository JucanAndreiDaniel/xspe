;;;; mipsmips.lisp - MIPS guests on a MIPS host: R5900 -> R5900 and R3000A -> R5900 (the PS1's code on the PS2's EE), covered and verified.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The pairs of src/isa/mips with itself, the host side being mips.lisp's
;;;; tiles of the host model (the R5900): one description in both roles
;;;; (docs/isa.md). For each guest instruction with one GPR result, or a
;;;; store and nothing else, the guest side gives the expression to cover in
;;;; the host's terms; the generic matcher covers it with the host model's
;;;; tiles; VERIFY-MIPS runs the guest instruction (its interpreter
;;;; function) and the plan (the tiles' bodies) on random registers, fields
;;;; and memory, and compares.
;;;;
;;;;  - R5900 -> R5900: the identity; host registers are the guest's.
;;;;  - R3000A -> R5900: a guest register (32 bits) lives in a host register
;;;;    as its image, the value sign-extended to 64 bits, which is what the
;;;;    R5900's 32-bit instructions write ([MIPSIV] 1.4). A guest read of
;;;;    register r is (wrap 32 R) for the host register R; a guest result v
;;;;    is to be written as (wrap 64 (sext 32 v)); and because the images
;;;;    are sign extensions, (sext 32 R) = (sext 64 R), and comparing two
;;;;    32-bit values signed or unsigned is comparing their images
;;;;    (sign extension preserves both orders): MIPS-IMAGE rewrites the guest
;;;;    expression so, and the R3000A's slt, sltu, lw ... are then covered by
;;;;    the R5900's own.
;;;;
;;;; Loads and the R3000A's load delay. A load on the R3000A does not write
;;;; its register: it leaves the value in flight (mips-ldr, mips-ldv), which
;;;; lands after the next instruction (src/isa/mips/exec.lisp). The delay is
;;;; a property of the guest's step, not of the instruction's value: the
;;;; pair covers the value the load delivers to its register (the plan is
;;;; the load's), and when that value becomes visible is the translator's
;;;; business, as the step is the interpreter's: a recompiler for this pair
;;;; writes the loaded value to a host temporary and moves it into the
;;;; register after the next guest instruction (or loads straight into the
;;;; register when that instruction neither reads nor writes it).
;;;; Verification compares the plan with the value in flight.
;;;;
;;;; Traps (mips.lisp): a guest instruction that can raise an exception on
;;;; data (lw's address error, add's overflow) is covered for the case where
;;;; it does not; its trap conditions are part of the plan (printed after
;;;; "unless"); verification checks that they hold exactly when the guest
;;;; raises, and that no host tile of the plan traps when the guest does
;;;; not.
;;;;
;;;; The pairs cover whatever instructions have semantics when they run:
;;;; adding DEFMIPS forms to a model adds guest instructions and host tiles
;;;; with no change here.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(mips-mips-tilings verify-mips print-mips-mips))

  (defun mips-model-key (isa) (intern (symbol-name isa) :keyword))

  (defun mips-xlen (isa) (isa.mips:mips-model-prop :xlen (mips-model-key isa)))

  ;; ---- the guest side ------------------------------------------------------------

  (defun drop-place-reads (w)
    "the writes W without the accessor calls symexec records for the places
     of (setf (accessor cpu) ...) (an (:effect f) whose value is (f cpu)
     when (:place (f cpu)) is written)"
    (remove-if (lambda (x)
                 (and (consp (car x)) (eq (car (car x)) :effect) (consp (cdr x))
                      (assoc (list :place (cdr x)) w :test #'equal)))
               w))

  (defun mips-guest-raw (insn)
    "-> the register field INSN writes (nil for a store), its value, its
     trap conditions, all in the guest's terms; nil when it writes anything
     else, or reads a register other than a GPR. A load in flight (the
     R3000A's mips-ldr/mips-ldv) counts as writing its register."
    (multiple-value-bind (w traps) (mips-writes insn)
      (let* ((w (drop-place-reads w))
             (ldr (find '(:place (isa.mips:mips-ldr cpu)) w :key #'car :test #'equal))
             (ldv (find '(:place (isa.mips:mips-ldv cpu)) w :key #'car :test #'equal)))
        (unless (or (member :unknown traps) (some (lambda (p) (reads-other-state-p (cdr p))) w)
                    (some #'reads-other-state-p traps))
          (cond
            ((and ldr ldv (= (length w) 2) (symbolp (cdr ldr)) (not (eq (cdr ldv) :unknown)))
             (values (cdr ldr) (cdr ldv) traps t))
            ((and (= (length w) 1) (not (eq (cdr (first w)) :unknown)) (consp (car (first w))))
             (let ((key (car (first w))) (e (cdr (first w))))
               (cond ((and (eq (car key) :reg) (symbolp (second key))) (values (second key) e traps t))
                     ((and (eq (car key) :effect) (eq (second key) 'mem-write) (consp e))
                      (values nil e traps t))))))))))

  (defun mips-image (x)
    "a 32-bit guest's expression X (registers read as (wrap 32 (:reg r)))
     with comparisons of 32-bit values made comparisons of their 64-bit
     images (header)"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          (t (let ((x (cons (car x) (mapcar #'mips-image (cdr x)))))
               (flet ((form-p (y op) (and (consp y) (eq (car y) op) (eql (second y) 32))))
                 (cond ((and (member (car x) '(< <= > >= = /=)) (= (length x) 3)
                             (every (lambda (y) (form-p y 'wrap)) (cdr x)))
                        (cons (car x) (mapcar (lambda (y) `(wrap 64 (sext 32 ,y))) (cdr x))))
                       ((and (member (car x) '(< <= > >= = /=)) (= (length x) 3)
                             (every (lambda (y) (form-p y 'sext)) (cdr x)))
                        (cons (car x) (mapcar (lambda (y) `(sext 64 (wrap 64 ,y))) (cdr x))))
                       (t x)))))))

  (defun image-bits-p (x)
    "is X, made of host registers holding images, an image itself: bits
     63..31 all equal? Registers are; and, or, xor of images and of values
     below 2^31, and the complement of an image, are"
    (cond ((and (consp x) (eq (car x) :reg)) t)
          ((and (consp x) (member (car x) '(logand logior logxor)))
           (and (some #'image-bits-p (cdr x))
                (every (lambda (y) (or (image-bits-p y) (let ((w (uwidth y))) (and w (<= w 31))))) (cdr x))))
          ((and (consp x) (eq (car x) 'lognot)) (image-bits-p (second x)))
          (t nil)))

  (defun sext-images (x)
    "X with the sign extensions of 32 bits that the images make redundant:
     (sext 32 (:reg r)) is (sext 64 (:reg r)), (sext 32 y) of an image y is
     (wrap 64 y)"
    (cond ((atom x) x)
          ((and (eq (car x) 'sext) (eql (second x) 32) (consp (third x)) (eq (car (third x)) :reg))
           (list 'sext 64 (third x)))
          ((and (eq (car x) 'sext) (eql (second x) 32) (image-bits-p (third x)))
           (list 'wrap 64 (sext-images (third x))))
          (t (mapcar #'sext-images x))))

  (defun mips-to-host (guest e insn)
    "E, a value or a store of GUEST's instruction INSN, in the host's terms
     (normal form)"
    (if (= (mips-xlen guest) 64)
        (mips-normal e insn)
        (let* ((regs (loop for f in (insn-fields insn) collect (cons (list :reg (first f)) `(wrap 32 (:reg ,(first f))))))
               (x (mips-image (sublis regs e :test #'equal)))
               (x (if (and (consp x) (eq (car x) 'mem-write)) x `(sext 32 ,x))))
          (mips-normal (let ((*uwidth-leaf* (mips-uwidth-leaf insn))) (sext-images (mips-normal x insn))) insn))))

  (defun mips-guest-result (guest insn)
    "-> the register field written (nil for a store), the value in the host's
     terms, the trap conditions in the host's terms; nil when INSN has no
     such result"
    (multiple-value-bind (dest e traps ok) (mips-guest-raw insn)
      (when ok
        (values dest (mips-to-host guest e insn)
                (mapcar (lambda (tr) (mips-to-host guest `(b2i ,tr) insn)) traps)))))

  (defun mips-guards (insn)
    "the field tests under which what INSN writes is what the assumptions
     (register fields nonzero and distinct) gave"
    (let* ((base (mips-assumptions insn)) (w0 (mips-writes insn base)) (guards nil))
      (dolist (a base (nreverse guards))
        (flet ((try (alt guard)
                 (unless (or (member guard guards :test #'equal)
                             (equal (mips-writes insn (cons (cons (car a) alt) (remove a base))) w0))
                   (push guard guards))))
          (try 0 `(/= ,(car a) 0))
          (dolist (b base)
            (unless (eq b a)
              (try (cdr b) (if (string< (symbol-name (car a)) (symbol-name (car b)))
                               `(/= ,(car a) ,(car b))
                               `(/= ,(car b) ,(car a))))))))))

  (defun mips-mips-tilings (guest host)
    "for each instruction of model GUEST with one GPR result, or a store and
     nothing else: (name cost plan dest guards traps), cost and plan nil when
     the tiles of model HOST cover none"
    (let* ((*mips-host* host)
           (all (mips-tiles host))
           (safe (remove-if (lambda (tl) (getf tl :traps)) all))
           (*leaf-p* #'mips-leaf-p) (*bind-target* #'mips-bind-target) (*tile-cost* #'mips-tile-cost)
           (out nil))
      (dolist (insn (isa-insn-list guest) (nreverse out))
        (multiple-value-bind (dest e traps) (mips-guest-result guest insn)
          (when e
            (let ((*tile-source* (if traps (lambda () all) (lambda () safe)))
                  (*uwidth-leaf* (mips-uwidth-leaf insn)))
              (multiple-value-bind (cost plan)
                  (cover e (if dest :i64 :effect)
                         (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))
                         (make-hash-table :test 'equal))
                (push (list (insn-name insn) cost plan dest (and plan (mips-guards insn)) traps) out))))))))

  ;; ---- verification ----------------------------------------------------------------
  ;; Each expression (the trap conditions, the plan made of the tiles' bodies)
  ;; is compiled once into a function of the instruction's fields and of the
  ;; host values of its register fields, then called on every sample.

  (defun reg-var (f) (intern (format nil "REG-~A" (symbol-name f)) :isel))

  (defvar *mips-host-trapped* nil "set when a host tile of a plan being evaluated trapped")

  (defun plan-expr (host plan)
    "PLAN as one expression: each tile's body applied to its operands' values,
     its trap conditions setting *MIPS-HOST-TRAPPED*"
    (if (eq (car plan) :leaf)
        (second plan)
        (let ((tile (find (second plan) (mips-tiles host) :key (lambda (x) (getf x :op)))))
          `((lambda ,(getf tile :params)
              ,@(when (getf tile :traps)
                  `((when (or ,@(mapcar (lambda (tr) `(= ,tr 1)) (getf tile :traps)))
                      (setq *mips-host-trapped* t))))
              ,(getf tile :body))
            ,@(mapcar (lambda (p) (plan-expr host p)) (cddddr plan))))))

  (defun mips-compile (x insn)
    "X, over INSN's fields and (:reg f), as a function of the fields' values
     then the register fields' host values (in field order)"
    (let ((fs (mapcar #'first (insn-fields insn))))
      (eval `(function (lambda (,@fs ,@(mapcar #'reg-var fs))
                         (declare (ignorable ,@fs ,@(mapcar #'reg-var fs)))
                         ,(sublis (mapcar (lambda (f) (cons (list :reg f) (reg-var f))) fs) x :test #'equal))))))

  (defun mips-accesses (x)
    (cond ((atom x) nil)
          ((member (car x) '(mem-read mem-write)) (list x))
          (t (mapcan #'mips-accesses (cdr x)))))

  (defun verify-mips (guest host name plan dest traps samples)
    "how many of SAMPLES random runs of GUEST instruction NAME agree with
     PLAN on HOST: the trap conditions TRAPS hold exactly when the guest
     raises an exception, and when it does not, the plan traps nowhere and
     gives the same value of register field DEST (its image, for a 32-bit
     guest) or (DEST nil) the same bytes in memory; loads read random bytes"
    (let* ((insn (find-insn guest name)) (ok 0) (x32 (= (mips-xlen guest) 32))
           (trap-fn (mips-compile `(or ,@(mapcar (lambda (tr) `(= ,tr 1)) traps)) insn))
           (plan-fn (mips-compile (plan-expr host plan) insn))
           (span-fns (mapcar (lambda (m) (cons (mips-compile (third m) insn) (floor (second m) 8)))
                             (mips-accesses (nth-value 1 (mips-guest-result guest insn))))))
      (flet ((image (v) (if x32 (ldb (byte 64 0) (sext 32 v)) v)))
        (dotimes (s samples ok)
          (let* ((fields (mapcar (lambda (f)
                                   (let ((a (assoc (first f) (mips-assumptions insn))))
                                     (cons (first f) (if a (cdr a) (rnd (third f))))))
                                 (insn-fields insn)))
                 (w (if x32 32 64))
                 ;; r2 (rs, the base of loads and stores) an address, misaligned one time in
                 ;; four, or any value; r3 (rt) equal to it every other time
                 (addr (+ #x100000 (* 8 (rnd 16)) (if (= (mod s 4) 3) (1+ (rnd 2)) 0)))
                 (g (list (cons 1 (rnd w)) (cons 2 (if (< (mod s 8) 6) addr (rnd w))) (cons 3 (rnd w))))
                 (g (if (oddp s) (list (first g) (second g) (cons 3 (cdr (second g)))) g))
                 (args (append (mapcar #'cdr fields)
                               (mapcar (lambda (f) (image (or (cdr (assoc (cdr f) g)) 0))) fields)))
                 (spans (mapcar (lambda (sp) (cons (ldb (byte 32 0) (apply (car sp) args)) (cdr sp))) span-fns))
                 (cpu (isa.mips:make-mips))
                 (before nil))
            (labels ((fill-spans ()
                       (dolist (sp spans)
                         (dotimes (i (cdr sp)) (mem-write 8 (+ (car sp) i) (rnd 8)))))
                     (span-bytes ()
                       (mapcar (lambda (sp) (loop for i below (cdr sp) collect (mem-read 8 (+ (car sp) i))))
                               spans))
                     (restore (bytes)
                       (loop for sp in spans for bs in bytes
                             do (loop for b in bs for i from 0 do (mem-write 8 (+ (car sp) i) b)))))
              (fill-spans)
              (dolist (r g) (setf (aref (isa.mips:mips-gpr cpu) (car r)) (ldb (byte 64 0) (cdr r))))
              (setq before (span-bytes))
              (funcall (insn-fn insn) cpu
                       (apply #'isa-encode guest name
                              (loop for f in fields append (list (intern (symbol-name (car f)) :keyword) (cdr f)))))
              (let ((raised (/= (isa.mips:mips-exc cpu) 0))
                    (trap (and (apply trap-fn args) t))
                    (*mips-host-trapped* nil))
                (cond
                  ((not (eq raised trap)))      ; the conditions are wrong: not ok
                  (raised (incf ok))
                  (dest
                   (let* ((d (cdr (assoc dest fields)))
                          (got (if (and x32 (= (isa.mips:mips-ldr cpu) d))
                                   (isa.mips:mips-ldv cpu)
                                   (aref (isa.mips:mips-gpr cpu) d))))
                     (when (and (= (image got) (apply plan-fn args)) (not *mips-host-trapped*))
                       (incf ok))))
                  (t
                   ;; memory as the guest found it (a store may merge with it: sdl)
                   (let ((want (span-bytes)))
                     (restore before)
                     (apply plan-fn args)
                     (when (and (equal (span-bytes) want) (not *mips-host-trapped*))
                       (incf ok))))))))))))

  (defun print-mips-mips (guest host &optional (samples 0))
    "every plan of GUEST on HOST (model ISAs), verified on SAMPLES random inputs"
    (let ((ts (mips-mips-tilings guest host)) (*print-pretty* nil))
      (format t "~(~A -> ~A~): ~D ~(~A~) tiles (no MIPS cost model: each costs 1, 2 if it can trap)~%"
              guest host (length (mips-tiles host)) host)
      (dolist (x ts)
        (when (second x)
          (format t "~(~A~) [~D]~{ ~(~A~)~}~@[ when~{ ~(~A~)~}~]~@[ unless~{ ~(~A~)~}~]~@[ verified ~A~]~%"
                  (first x) (second x) (plan-ssa (third x)) (fifth x)
                  (mapcar (lambda (tr) (if (and (consp tr) (eq (car tr) 'b2i)) (second tr) tr)) (sixth x))
                  (and (> samples 0)
                       (format nil "~D/~D" (verify-mips guest host (first x) (third x) (fourth x) (sixth x) samples)
                               samples)))))
      (format t "~(~A~): ~D instructions with one GPR result or a store, ~D covered~%"
              guest (length ts) (count-if #'second ts))
      (format t "not covered:~{ ~(~A~)~}~%" (mapcar #'first (remove-if #'second ts)))
      (format t "no result to cover (control flow, other state...):~{ ~(~A~)~}~%"
              (loop for i in (isa-insn-list guest)
                    unless (find (insn-name i) ts :key #'first) collect (insn-name i))))))
