;;;; ppcx86.lisp - PowerPC -> x86-64: covering what a PPC instruction writes with x86-64 forms.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The pair front-end of the PowerPC ISA (src/isa/ppc) as a guest and
;;;; x86-64 (src/isa/x86) as a host, over the generic matcher (match.lisp,
;;;; tile.lisp, symexec.lisp), on scalar 64-bit values:
;;;;
;;;;  - a PPU instruction is run symbolically (symexec.lisp) with rc = oe = 0
;;;;    and nonzero, distinct register fields; it must write exactly one GPR,
;;;;    whose new value is the expression to cover;
;;;;  - an x86-64 tile is a form with one 64-bit GPR result and 64-bit GPR or
;;;;    immediate inputs, its result expression found by running its body
;;;;    symbolically (flags the guest does not read fall away); only forms the
;;;;    build CPU runs (src/isa/x86/hostcpu.lisp) and the selected cost model
;;;;    prices (docs/cost.md) are used;
;;;;  - a GPR input binds any subtree, covered in turn; an immediate binds only
;;;;    a constant whose range fits it (CONST-RANGE: fields, sext, ash, +,
;;;;    wrap); PPU registers and constants are free leaves;
;;;;  - two-address forms (ADD dest, src) read their destination: the emitter
;;;;    copies the first input into the result register when they differ.
;;;;
;;;; Each covering is checked against the PPU instruction on random inputs.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  ;; for the recompiler (src/rec/ppcx86.lisp)
  (export '(ppu-x86-tilings ppu-writes ppu-guards print-ppu-x86 dump-ppu-x86-tilings))

  ;; the x86-64 host layer (x86.lisp): its tiles, flags, costs
  (defun ppu-uwidth-leaf (x)
    (cond ((and (consp x) (member (car x) '(:reg :fpr))) 64)
          ((and (consp x) (eq (car x) :slot)) (cdr (assoc (second x) *ppu-slots*)))
          ((symbolp x) (cdr (assoc x *field-widths*)))
          ((and (consp x) (static-p x))
           (multiple-value-bind (lo hi) (const-range x)
             (and lo (>= lo 0) (max 1 (integer-length hi)))))
          ;; a shift by a static count
          ((and (consp x) (eq (car x) 'ash) (static-p (third x)) (not (integerp (third x))))
           (let ((w (uwidth (second x))))
             (multiple-value-bind (lo hi) (const-range (third x))
               (and w lo (max 1 (+ w hi))))))
          ;; a field put in at a static place
          ((and (consp x) (eq (car x) 'dpb) (consp (third x)) (eq (car (third x)) 'byte)
                (integerp (second (third x))) (static-p (third (third x))))
           (let ((w (uwidth (fourth x))))
             (multiple-value-bind (lo hi) (const-range (third (third x)))
               (and w lo (>= lo 0) (max w (+ (second (third x)) hi))))))
          (t nil)))


  ;; ---- PPU instructions -----------------------------------------------------------

  (defparameter *ppu-assume*
    '(("RC" . 0) ("OE" . 0) ("LK" . 0) ("AA" . 0)
      ("RT" . 1) ("RA" . 2) ("RB" . 3) ("RS" . 4) ("RC2" . 5)))

  (defparameter *ppu-slots*
    '((cr . 32) (xer . 64) (lr . 64) (ctr . 64) (npc . 64) (vrsave . 32))
    "the PPU state slots plans read ((:slot name) leaves) and write ((:slot
     name width) targets), with their widths (src/isa/ppc/state.lisp)")

  (defparameter *ppu-scratch-slots* '(fpx)
    "slots that hold nothing between instructions (fpu.lisp's flags of the
     last operation): their writes are dropped")

  (defparameter *ppu-readers*
    '("PPU-GPR" "PPU-FPR" "PPU-VR" "PPU-CR" "PPU-LR" "PPU-CTR" "PPU-XER" "PPU-FPSCR" "PPU-VSCR"
      "PPU-PC" "PPU-NPC" "PPU-VRSAVE" "PPU-FPX" "PPU-EXC" "PPU-RESERVE-ADDR" "PPU-RESERVE-VALID"
      "PPU-RESERVE-DATA")
    "the PPU state struct's readers: calls to them are values (symexec)")

  (defun ppu-readers ()
    (mapcar (lambda (n) (find-symbol n :isa.ppc)) *ppu-readers*))

  (defun ppu-sym (name) (find-symbol name :isa.ppc))

  (defun ppu-slot-of (form)
    "the slot name (a symbol of *PPU-SLOTS* or *PPU-SCRATCH-SLOTS*, or PC) that
     FORM, (ppu-<slot> cpu), reads; else nil"
    (when (and (consp form) (symbolp (car form)) (= (length form) 2)
               (eq (second form) (ppu-sym "CPU")))
      (let ((n (symbol-name (car form))))
        (when (and (> (length n) 4) (string= (subseq n 0 4) "PPU-"))
          (let ((slot (subseq n 4)))
            (or (find slot (append (mapcar #'car *ppu-slots*) *ppu-scratch-slots* '(pc))
                      :key #'symbol-name :test #'string=)))))))

  (defun ppu-fpr-of (form)
    "the FPR number (an expression on fields) FORM, (aref (ppu-fpr cpu) n),
     reads or names; else nil"
    (when (and (consp form) (eq (car form) 'aref) (= (length form) 3)
               (equal (second form) (list (ppu-sym "PPU-FPR") (ppu-sym "CPU"))))
      (third form)))

  ;; The PowerPC is described in docs/norm.md's forms (state.lisp's
  ;; DEFREGS), which CANON reads as places: (:rf F n), (:rf F), (:flag F f
  ;; [i]). The pair's plans name the state as before: an FPR (:fpr n), a
  ;; register of *PPU-SLOTS* (:slot s), a field the bits of its slot; and
  ;; the writes of a slot's fields are one write of the slot.

  (defun ppu-norm-slot (name)
    "the *PPU-SLOTS* name of register file NAME (any package), or nil"
    (car (find (symbol-name name) *ppu-slots* :key (lambda (s) (symbol-name (car s))) :test #'string=)))

  (defun ppu-field-of (place)
    "-> slot, width and position (a number or an expression on fields) of
     PLACE, (:flag F f [i]) of a slot register; else nil"
    (let ((slot (and (consp place) (eq (car place) :flag) (ppu-norm-slot (second place)))))
      (when slot
        (destructuring-bind (name lsb width count stride)
            (core::rf-field (core::regs-file 'isa.ppc::ppu (second place)) (third place))
          (declare (ignore name))
          (let ((i (fourth place)))
            (values slot width
                    ;; element i of an arrayed field, as the manual's MSB-0
                    ;; arithmetic spells it ((- 31 bi) for CR bit bi)
                    (cond ((null count) lsb)
                          ((integerp i) (+ lsb (* i stride)))
                          ((= stride -1) `(- ,lsb ,i))
                          ((< stride 0) `(- ,lsb (* ,(- stride) ,i)))
                          ((= stride 1) `(+ ,lsb ,i))
                          (t `(+ ,lsb (* ,stride ,i))))))))))

  (defun ppu-merge-fields (w)
    "W (SYMEXEC's writes, newest first) with each slot register's field
     writes folded into one write of the register, (:place (:rf F)), at the
     place of its last write: the register as the instruction leaves it"
    (let ((regs nil))
      (dolist (p w)
        (multiple-value-bind (slot) (ppu-field-of (and (consp (car p)) (eq (car (car p)) :place) (second (car p))))
          (when slot (pushnew (second (second (car p))) regs :test #'equal))))
      (dolist (f regs w)
        (let* ((mine (lambda (p) (and (consp (car p)) (eq (car (car p)) :place) (consp (second (car p)))
                                      (member (car (second (car p))) '(:rf :flag))
                                      (equal (second (second (car p))) f))))
               (value (list :rf f)))
          ;; in program order: a whole write replaces, a field write puts its bits in
          (dolist (p (reverse (remove-if-not mine w)))
            (if (eq (car (second (car p))) :rf)
                (setq value (cdr p))
                (multiple-value-bind (slot width pos) (ppu-field-of (second (car p)))
                  (declare (ignore slot))
                  (setq value `(dpb ,(cdr p) (byte ,width ,pos) ,value)))))
          (let ((at (position-if mine w)))
            (setq w (append (remove-if mine (subseq w 0 at))
                            (list (cons (list :place (list :rf f)) value))
                            (remove-if mine (subseq w at)))))))))

  (defun ppu-state-view (x)
    "X with the guest state it reads as plan leaves: (ppu-cr cpu) or (:rf cr)
     as (:slot cr), a field of it its bits; an FPR (:fpr n); (ppu-pc cpu) as
     PC, the instruction's address, known when it is translated"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          ((and (eq (car x) :rf) (string= (symbol-name (second x)) "FPR") (cddr x))
           (list :fpr (ppu-state-view (third x))))
          ((and (eq (car x) :rf) (null (cddr x)) (ppu-norm-slot (second x)))
           (list :slot (ppu-norm-slot (second x))))
          ((ppu-field-of x)
           (multiple-value-bind (slot width pos) (ppu-field-of x)
             (let ((pos (ppu-state-view pos)))
               (if (= width 1) `(bit-at (:slot ,slot) ,pos) `(bit-field (:slot ,slot) ,pos ,width)))))
          ((ppu-fpr-of x) (list :fpr (ppu-fpr-of x)))
          ((ppu-slot-of x)
           (let ((s (ppu-slot-of x))) (if (eq s 'pc) 'pc (list :slot s))))
          (t (cons (car x) (mapcar #'ppu-state-view (cdr x))))))

  (defun ppu-assumptions (insn)
    (loop for f in (insn-fields insn)
          for a = (assoc (symbol-name (first f)) *ppu-assume* :test #'string=)
          when a collect (cons (first f) (cdr a))))

  (defun guest-memory-model (x)
    "X with the guest's accesses written in the host's terms (the memory
     model above): a big-endian guest read of n bits at a is the byte swap of
     the host's little-endian read at the same offset from membase, (bswap n
     (x86-mem n (wrap 32 a))); a write likewise"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          ((and (eq (car x) 'mem-read) (integerp (second x)))
           (let ((n (second x)) (a `(wrap 32 ,(guest-memory-model (third x)))))
             (if (= n 8) `(x86-mem 8 ,a) `(bswap ,n (x86-mem ,n ,a)))))
          ((and (eq (car x) 'mem-write) (integerp (second x)))
           (let ((n (second x)) (a `(wrap 32 ,(guest-memory-model (third x))))
                 (v (guest-memory-model (fourth x))))
             `(x86-store ,n ,a ,(if (= n 8) `(wrap 8 ,v) `(bswap ,n ,v)))))
          (t (cons (car x) (mapcar #'guest-memory-model (cdr x))))))

  (defun ppu-writes (insn &optional (assume (ppu-assumptions insn)))
    "what INSN writes (symexec) under the field values ASSUME"
    (let ((*assume* assume) (*pure-fns* (ppu-readers)))
      (symexec (insn-canon insn))))

  (defun ppu-default-npc ()
    `(wrap 64 (+ (,(ppu-sym "PPU-PC") ,(ppu-sym "CPU")) 4)))

  (defun ppu-effects (insn assume &optional (memory-model #'guest-memory-model))
    "-> what INSN does under the field values ASSUME, as ((target . expr) ...),
     in the order the instruction writes them (the last write of a place;
     two writes of one register, an invalid form such as lwaux rt = ra, end
     as the instruction leaves them), or :fail. The step sets the next pc to
     pc + 4 first (exec.lisp), so a
     branch's npc is chosen between its target and that. TARGET: (:gpr
     field), (:slot name width), (:store); a store's expression is its
     x86-store effect. Scratch slots are dropped; anything else (an
     exception, a host call, a place no target names) fails. MEMORY-MODEL
     puts the guest's accesses in the host's terms (the prover passes
     #'identity: it proves the model too)"
    (let* ((*assume* assume) (*pure-fns* (ppu-readers))
           (*static-test-p* #'static-p) (*static-guards* nil)
           (w (ppu-merge-fields
               (symexec (cons `(setf (,(ppu-sym "PPU-NPC") ,(ppu-sym "CPU")) ,(ppu-default-npc))
                              (insn-canon insn)))))
           (seen nil) (out nil) (guards (reverse *static-guards*)))
      (dolist (p w (values out (nreverse guards)))
        (let ((place (car p)) (v (cdr p)))
          (unless (member place seen :test #'equal)
            (push place seen)
            (let ((target
                    (cond ((eq place :unsupported) :fail)
                          ((eq (car place) :reg) (list :gpr (second place)))
                          ((equal place '(:effect mem-write)) '(:store))
                          ((eq (car place) :effect) :fail)
                          ((and (eq (car place) :place) (ppu-fpr-of (second place)))
                           (list :fpr (ppu-fpr-of (second place))))
                          ((and (eq (car place) :place) (consp (second place)) (eq (car (second place)) :rf))
                           (let ((r (second place)))
                             (cond ((and (string= (symbol-name (second r)) "FPR") (cddr r))
                                    (list :fpr (ppu-state-view (third r))))
                                   ((and (null (cddr r)) (ppu-norm-slot (second r)))
                                    (let ((s (ppu-norm-slot (second r)))) (list :slot s (cdr (assoc s *ppu-slots*)))))
                                   (t :fail))))
                          ((eq (car place) :place)
                           (let ((s (ppu-slot-of (second place))))
                             (cond ((member s *ppu-scratch-slots*) :drop)
                                   ((and (eq s 'npc) (equal v (ppu-default-npc))) :drop)
                                   ((assoc s *ppu-slots*) (list :slot s (cdr (assoc s *ppu-slots*))))
                                   (t :fail))))
                          (t :fail))))
              (cond ((eq target :drop))
                    ((or (eq v :unknown) (mentions-p v '(:unknown))) (return (values :fail nil)))
                    ((and (eq target :fail) (eq (car place) :place)
                          (static-unchanged (second place) v))
                     ;; a place written only under static conditions (an
                     ;; exception for an unknown SPR): not native then
                     (let ((g (static-unchanged (second place) v)))
                       (unless (eq g t) (push g guards))))
                    ((eq target :fail) (return (values :fail nil)))
                    (t (push (cons target (funcall memory-model (ppu-state-view v))) out)))))))))

  (defun static-unchanged (old v)
    "a static test under which V, a place's new value, is its OLD value (t:
     always), or nil when there is none"
    (cond ((equal v old) t)
          ((and (consp v) (eq (car v) 'if) (= (length v) 4) (static-p (second v)))
           (let ((a (static-unchanged old (third v))) (b (static-unchanged old (fourth v))))
             (cond ((and (eq a t) (eq b t)) t)
                   ((and (null a) (null b)) nil)
                   ((null a) (if (eq b t) `(not ,(second v)) `(and (not ,(second v)) ,b)))
                   ((null b) (if (eq a t) (second v) `(and ,(second v) ,a)))
                   (t `(if ,(second v) ,a ,b)))))
          (t nil)))

  (defparameter *ppu-flag-fields* '("RC" "OE" "LK" "AA"))

  (defun ppu-flag-field-p (f) (member (symbol-name f) *ppu-flag-fields* :test #'string=))

  (defun ppu-guards (insn &optional (base (ppu-assumptions insn)))
    "the tests on INSN's fields under which what it writes is what the
     assumptions BASE (by default rc = oe = 0, register fields nonzero and
     distinct) gave: each assumption is changed in turn (a flag to its other
     value, a nonzero register field to 0 and to each other register field,
     a zero one to nonzero), and one that changes the writes becomes a guard:
     (= rc 0), (/= ra 0), (/= ra rt), (= ra 0)"
    (let ((w0 (ppu-writes insn base)) (guards nil))
      (dolist (a base (nreverse guards))
        (let ((f (car a)) (v (cdr a)))
          (flet ((try (alt guard)
                   (unless (or (member guard guards :test #'equal)
                               (equal (ppu-writes insn (cons (cons f alt) (remove a base))) w0))
                     (push guard guards))))
            (cond ((ppu-flag-field-p f) (try (- 1 v) `(= ,f ,v)))
                  ((= v 0) (try 7 `(= ,f 0)))
                  (t
                   (try 0 `(/= ,f 0))
                   (dolist (b base)
                     (unless (or (eq b a) (ppu-flag-field-p (car b)) (= (cdr b) 0))
                       (try (cdr b) (if (string< (symbol-name f) (symbol-name (car b)))
                                        `(/= ,f ,(car b))
                                        `(/= ,(car b) ,f))))))))))))

  (defun ppu-variant-assumptions (insn)
    "the assumptions plans are made under: the base ones, and each with one
     field changed (a flag field set, a register field 0: (RA|0) is 0)"
    (let ((base (ppu-assumptions insn)))
      (cons base
            (loop for a in base
                  collect (cons (cons (car a) (if (ppu-flag-field-p (car a)) 1 0)) (remove a base))))))

  (defun ppu-field-widths (insn)
    (cons (cons 'pc 64) (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn))))

  (defvar *ppu-x86-tilings* nil
    "the plans, when a build computed them before (<build>/gen/ppcx86pl.lisp,
     cmake/isplans.cmake: the kit's emitters do not search again)")

  (defun ppu-x86-tilings ()
    "PPU-X86-SEARCH's result, from the build's file when there is one"
    (or *ppu-x86-tilings* (ppu-x86-search)))

  (defun dump-ppu-x86-tilings ()
    "print the plans as a file that sets *ppu-x86-tilings* (every symbol
     with its package)"
    (let ((ts (ppu-x86-search)) (*print-pretty* nil))
      (format t ";;;; ppcx86pl.lisp - the PPU -> x86-64 plans of this build (cmake/isplans.cmake). GENERATED.~%")
      (format t "(in-package :isel)~%")
      (let ((*package* (find-package :keyword)))
        (format t "(setq isel::*ppu-x86-tilings* '")
        (prin1 ts)
        (format t ")~%")
        ;; the tiles they use (x86-tile-of)
        (format t "(setq isel::*x86-plan-tiles* '")
        (prin1 (x86-plan-tiles (loop for x in ts append (loop for v in (cdr x) append (mapcar #'cdr (third v))))))
        (format t ")~%"))))

  (defmacro with-ppu-x86 (&body body)
    "BODY with the cover's hooks bound to the x86-64 host layer and the PPU"
    `(let ((*tile-source* #'x86-tiles) (*leaf-p* #'x86-leaf-p) (*tile-cost* #'x86-cost) (*leaf-cost* #'x86-leaf-cost)
           (*alternatives* #'x86-alternatives) (*static-p* #'static-p) (*unify-hook* #'x86-unify-hook)
           (*bind-target* #'x86-bind-target) (*uwidth-leaf* #'ppu-uwidth-leaf)
           (*pure-fns* (ppu-readers)))
       ,@body))

  (defun ppu-x86-search (&optional names)
    "for each PPU instruction (of NAMES, or all), (name variant ...); a
     variant is (cost guards writes assume): WRITES ((target . plan) ...)
     does what the instruction does under the field values ASSUME, and
     GUARDS (PPU-GUARDS, with the static choices' conditions) are the field
     tests under which it holds. The first variant whose guards hold is
     used; an instruction with none is not native. TARGET as PPU-EFFECTS:
     (:gpr field), (:slot name width), (:store)"
    (with-ppu-x86
     (let ((memos (make-hash-table :test 'equal))
          (out nil))
      (dolist (insn (if names
                        (remove-if-not (lambda (i) (member (insn-name i) names)) (isa-insn-list 'isa.ppc::ppu))
                        (isa-insn-list 'isa.ppc::ppu)))
        (let ((*field-widths* (ppu-field-widths insn)) (variants nil) (seen nil)
              ;; one table for every instruction whose fields have these widths
              (memo (let ((k (sort (mapcar (lambda (f) (format nil "~A:~D" (car f) (cdr f))) (ppu-field-widths insn))
                                   #'string<)))
                      (or (gethash k memos) (setf (gethash k memos) (make-hash-table :test 'equal))))))
          (dolist (assume (ppu-variant-assumptions insn))
            (multiple-value-bind (effects static-guards) (ppu-effects insn assume)
              (unless (or (eq effects :fail) (member effects seen :test #'equal))
                (push effects seen)
                (let ((writes nil) (cost 0) (ok t))
                  (dolist (e effects)
                    (when ok
                      (let ((x (static-split (simp (if (eq (car (car e)) :store) (cdr e) `(wrap 64 ,(cdr e)))))))
                        (multiple-value-bind (c plan) (cover x (if (eq (car (car e)) :store) :effect :i64) nil memo)
                          (if c
                              (progn (incf cost c) (push (cons (car e) plan) writes))
                              (setq ok nil))))))
                  (when ok
                    (setq writes (nreverse writes))
                    (push (list cost
                                (append (ppu-guards insn assume) static-guards
                                        (mapcan (lambda (w) (plan-static-guards (cdr w))) writes))
                                writes assume)
                          variants))))))
          (push (cons (insn-name insn) (nreverse variants)) out)))
      (nreverse out))))

  ;; ---- verification ------------------------------------------------------------

  (defvar *x86-op-fns* nil)
  (defun x86-op-fn (op)
    (or (cdr (assoc op *x86-op-fns* :test #'equal))
        (let* ((tile (find op (x86-tiles) :key (lambda (x) (getf x :op)) :test #'equal))
               (f (eval `(function (lambda ,(getf tile :params) ,(getf tile :body))))))
          (push (cons op f) *x86-op-fns*)
          f)))

  (defun eval-static (x fields)
    (eval `(let ,(mapcar (lambda (f) (list (car f) (cdr f))) fields) ,x)))

  (defun eval-x86-plan (plan regs fields &optional slots fprs)
    "PLAN's value for guest registers REGS (number -> value), FIELDS (field
     -> value, with PC), state SLOTS (name -> value) and float registers
     FPRS (number -> bits); :none when a static choice takes a branch with
     no cover"
    (cond ((null plan) :none)
          ((eq (car plan) :leaf)
           (let ((x (second plan)))
             (cond ((and (consp x) (eq (car x) :reg)) (cdr (assoc (cdr (assoc (second x) fields)) regs)))
                   ((and (consp x) (eq (car x) :slot)) (cdr (assoc (second x) slots)))
                   ((and (consp x) (eq (car x) :fpr)) (cdr (assoc (eval-static (second x) fields) fprs)))
                   (t (eval-static x fields)))))
          ((eq (car plan) :static)
           (eval-x86-plan (if (eval-static (second plan) fields) (third plan) (fourth plan)) regs fields slots fprs))
          (t
           (let ((args (mapcar (lambda (p) (eval-x86-plan p regs fields slots fprs)) (cddddr plan))))
             (if (member :none args) :none (apply (x86-op-fn (second plan)) args))))))

  (defun eval-guest (x regs fields)
    "the value of guest expression X for register values REGS and FIELDS"
    (eval `(let ,(mapcar (lambda (f) (list (car f) (cdr f))) fields)
             ,(sublis (loop for f in fields
                            for r = (cdr (assoc (cdr f) regs))
                            when r collect (cons (list :reg (car f)) r))
                      x :test #'equal))))

  (defun guest-accesses (x)
    "the (mem-read n a) and (mem-write n a v) forms in X"
    (cond ((atom x) nil)
          ((and (member (car x) '(mem-read mem-write)) (consp (cdr x)) (consp (cddr x))) (list x))
          (t (append (guest-accesses (car x)) (guest-accesses (cdr x))))))

  (defun ppu-slot-value (cpu name)
    (funcall (ppu-sym (concatenate 'string "PPU-" (symbol-name name))) cpu))

  (defun verify-ppu (name variant samples)
    "-> how many of SAMPLES random runs of PPU instruction NAME, under
     VARIANT's field values (the other fields random), its plans do alike:
     the same GPRs and state slots, the same bytes stored (a load reads
     random bytes); and how many samples the plans applied to (a static
     choice may leave the instruction to the interpreter)"
    (destructuring-bind (cost guards writes assume) variant
      (declare (ignore cost))
      (let* ((insn (find-insn 'isa.ppc::ppu name)) (ok 0) (applied 0)
             (accesses (guest-accesses (let ((*assume* assume) (*pure-fns* (ppu-readers)))
                                         (symexec (insn-canon insn))))))
        (dotimes (s samples (values ok applied))
          (let* ((fields (flet ((draw ()
                                  (mapcar (lambda (f)
                                            (let ((a (assoc (first f) assume)))
                                              (cons (first f) (if a (cdr a) (rnd (third f))))))
                                          (insn-fields insn))))
                           ;; fields under which the guards hold (a few tries)
                           (let ((fs (draw)))
                             (dotimes (i 256 fs)
                               (when (eval-static `(and ,@guards) fs) (return fs))
                               (setq fs (draw))))))
                 (pc (+ #x10000 (* 4 (rnd 16))))
                 (fields (cons (cons 'pc pc) fields))
                 (regs (loop for r from 1 to 5 collect (cons r (rnd 64))))
                 (regs (if (oddp s)
                           (mapcar (lambda (r) (if (= (car r) 3) (cons 3 (cdr (assoc 2 regs))) r)) regs)
                           regs))
                 (regs (cons (cons 0 (rnd 64)) regs))
                 (slots (mapcar (lambda (sl) (cons (car sl) (if (eq (car sl) 'npc) (+ pc 4) (rnd (cdr sl)))))
                                *ppu-slots*))
                 (fprs (loop for r below 32 collect (cons r (rnd 64))))
                 (spans (mapcar (lambda (m) (cons (ldb (byte 32 0)
                                                       (eval-guest (ppu-state-view (third m)) regs (remove 'pc fields :key #'car)))
                                                  (floor (second m) 8)))
                                accesses))
                 (cpu (isa.ppc:make-ppu)))
            (flet ((fill-spans (random)
                     (dolist (sp spans)
                       (dotimes (i (cdr sp)) (mem-write 8 (+ (car sp) i) (if random (rnd 8) 0)))))
                   (span-bytes ()
                     (mapcar (lambda (sp) (loop for i below (cdr sp) collect (mem-read 8 (+ (car sp) i))))
                             spans)))
              (fill-spans t)
              (dolist (r regs) (setf (aref (isa.ppc:ppu-gpr cpu) (car r)) (cdr r)))
              (dolist (r fprs) (setf (aref (funcall (ppu-sym "PPU-FPR") cpu) (car r)) (cdr r)))
              (dolist (sl slots)
                (funcall (eval `(lambda (c v) (setf (,(ppu-sym (concatenate 'string "PPU-" (symbol-name (car sl)))) c) v)))
                         cpu (cdr sl)))
              (setf (isa.ppc:ppu-pc cpu) pc)
              ;; the plans first (a store's bytes are compared with the instruction's)
              (let* ((values (mapcar (lambda (w) (if (eq (car (car w)) :store)
                                                     :store
                                                     (eval-x86-plan (cdr w) regs fields slots fprs)))
                                     writes)))
                (unless (or (member :none values) (not (eval-static `(and ,@guards) fields)))
                  (incf applied)
                  (funcall (insn-fn insn) cpu
                           (apply #'isa-encode 'isa.ppc::ppu name
                                  (loop for f in (cdr fields)
                                        append (list (intern (symbol-name (car f)) :keyword) (cdr f)))))
                  ;; the whole state: what the plans write, and the rest unchanged
                  (let ((want (span-bytes)) (good (= (isa.ppc:ppu-exc cpu) 0))
                        (gprs (mapcar (lambda (r) (cons (car r) (cdr r))) regs))
                        (sl (mapcar (lambda (x) (cons (car x) (cdr x))) slots))
                        (fs (mapcar (lambda (x) (cons (car x) (cdr x))) fprs)))
                    (loop for w in writes for v in values
                          do (let ((target (car w)))
                               (case (car target)
                                 (:gpr (setf (cdr (assoc (cdr (assoc (second target) fields)) gprs)) (ldb (byte 64 0) v)))
                                 (:slot (setf (cdr (assoc (second target) sl)) (ldb (byte (third target) 0) v)))
                                 (:fpr (setf (cdr (assoc (eval-static (second target) fields) fs)) (ldb (byte 64 0) v)))
                                 (:store
                                  (fill-spans nil)
                                  (when (eq (eval-x86-plan (cdr w) regs fields slots fprs) :none) (setq good nil))
                                  (unless (equal (span-bytes) want) (setq good nil))))))
                    (dolist (r gprs)
                      (unless (= (aref (isa.ppc:ppu-gpr cpu) (car r)) (cdr r)) (setq good nil)))
                    (dolist (x sl)
                      (unless (= (ppu-slot-value cpu (car x)) (cdr x)) (setq good nil)))
                    (dolist (r fs)
                      (unless (= (aref (funcall (ppu-sym "PPU-FPR") cpu) (car r)) (cdr r)) (setq good nil)))
                    (when good (incf ok)))))))))))

  (defun print-ppu-x86 (&optional (samples 0))
    (let ((ts (ppu-x86-tilings)) (*print-pretty* nil))
      (format t "x86 tiles: ~D (cost model ~(~A~))~%" (length (x86-tiles)) *cost-cpu*)
      (dolist (x ts)
        (dolist (v (cdr x))
          (destructuring-bind (cost guards writes assume) v
            (declare (ignore assume))
            (format t "~(~A~) [~D]" (first x) cost)
            (dolist (w writes)
              (format t " ~S:~{ ~S~}" (car w)
                      (or (plan-ssa (cdr w)) (list (list :leaf (second (cdr w)))))))
            (when guards (format t " when~{ ~S~}" guards))
            (when (> samples 0)
              (multiple-value-bind (ok n) (verify-ppu (first x) v samples)
                (format t " verified ~D/~D" ok n)))
            (terpri))))
      (format t "ppu: ~D instructions, ~D with native code~%" (length ts) (count-if #'cdr ts))
      (format t "not native:~{ ~(~A~)~}~%" (mapcar #'first (remove-if #'cdr ts))))))
