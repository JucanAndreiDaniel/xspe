;;;; flagfuse.lisp - universal lazy flags and producer-reader flag fusion (Gap 3).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Host-neutral and guest-neutral flag optimisation derived strictly from
;;;; ISA semantics (DEFREGS, DEFINSN; DEFX86 through flagx86.lisp), block-level
;;;; per-flag liveness (src/isel/liveness.lisp), the hosts' flag models
;;;; (HOST-FLAG-MODEL) and bit-exact SAT verification (src/isel/prove.lisp).
;;;;
;;;; Two universal solver-backed mechanisms:
;;;;
;;;;   1. Producer-Reader Flag Fusion:
;;;;      Given a guest basic block and its backward liveness (BLOCK-LIVENESS),
;;;;      identifies (producer, consumer) def-use chains where a flag-setting
;;;;      instruction (ALU, CMP, TEST, ADD, SUB, AND, INC, DEC, LDA, CLC, SEC,
;;;;      ADDS, SUBS...) writes flags whose ONLY consumer is a branch, setcc,
;;;;      cmov/csel, or carry-in arithmetic op (ADC/SBB/ADCS/SBCS).
;;;;      Symbolically substitutes the producer's exact flag expressions into
;;;;      the consumer, canonicalises the composed semantics into a fused
;;;;      predicate or carry-chain IR node, lowers it according to the target
;;;;      host's declarative capability model, and proves bit-exact equivalence
;;;;      by SAT (PROVE-SAME).
;;;;
;;;;   2. Lazy Flag Materialisation (Deferred Flag Representation):
;;;;      When flags are live across multiple consumers (e.g. CMP; JE; JL or
;;;;      SUB; JZ; JB) or escape at block exit, compares eager flag computation
;;;;      against deferred lazy representations (:lazy-res for Z/N/P-only live
;;;;      sets, :lazy-op storing (op, width, lhs, rhs, [cin]) for full flag
;;;;      sets), tracking per-flag provenance across partial flag updates (such
;;;;      as INC/DEC preserving CF). Every deferred individual flag formula
;;;;      (ZF, SF, CF, OF, PF, AF) and direct compound predicate (E, NE, L, GE,
;;;;      LE, G, B, AE, BE, A) is SAT-proved against the guest instruction's
;;;;      exact symbolic semantics.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(;; the host's flag and branch model
            host-flag-model host-eager-flag-cost
            ;; Universal guest step semantic extraction
            extract-step-semantics extract-block-semantics
            ;; Producer-reader flag fusion & carry-chain fusion (SAT-proved)
            flag-fusion-candidates fuse-flag-predicate fuse-carry-chain
            ;; Lazy flag representation, deferred formulas & SAT verification
            make-lazy-flag-state lazy-flag-formula prove-lazy-flag-formula
            verify-lazy-flag-suite
            ;; Block-level cost-driven optimiser & reporting
            trace-flag-consumers optimize-block-flags flagfuse-report)))

(eval-when (:compile-toplevel :load-toplevel :execute)

  ;;; ============================================================================
  ;;; Part 1: the host's flag and branch model
  ;;; ============================================================================

  (defun host-branches (isa)
    "((name regs cond) ...): each conditional branch of ISA, from its semantics. REGS are the :gpr operands its
     condition COND reads, :FLAGS for one that reads flags"
    (let ((*pure-fns* (guest-readers isa))
          (places (liveness-control-places isa))
          (out nil))
      (dolist (insn (isa-insn-list isa) (reverse out))
        (when (and (insn-body insn) (mentions-p (insn-canon insn) (mapcar #'car places)))
          (loop for (place . value) in (latest-writes (guest-writes insn (guest-assumptions insn) :static-pc t))
                for p = (if (and (consp place) (eq (car place) :place)) (second place) place)
                when (or (member p places :test #'equal)
                         (and (consp p) (eq (car p) :slot) (eq (liveness-sym (second p)) 'npc)))
                  do (let ((c (extract-if-cond value))
                           (regs nil))
                       ;; a taken arm second: the value is the next pc kept when the test holds
                       (when (and c (consp value) (eq (car value) 'if) (equal (third value) p))
                         (setq c `(not ,c)))
                       (labels ((walk (x)
                                  (when (and (consp x) (not (eq (car x) 'quote)))
                                    (cond ((or (eq (car x) :reg) (and (eq (car x) :rf) (cddr x) (symbolp (third x))))
                                           (pushnew x regs :test #'equal))
                                          (t (mapc #'walk (cdr x)))))))
                         (cond ((null c))
                               ((expr-contains-flag-p c) (push (list (insn-name insn) :flags c) out))
                               (t (walk c)
                                  (when (<= 1 (length regs) 2)
                                    (push (list (insn-name insn) (reverse regs) c) out)))))))))))

  (defun gpr-operand-p (isa leaf)
    "is LEAF, a register a branch of ISA reads, a whole general register? (the 6600's branches on B compare 18 bits)"
    (or (eq (car leaf) :reg)
        (let ((f (find (second leaf) (core::find-regs isa nil) :key #'core::rf-name :test #'core::same-name-p)))
          (and f (eql (file-value-width isa f) (host-gpr-width isa))))))

  (defun host-flag-model (host)
    "what the flag optimiser knows of HOST, a host table's name, all from its ISA (the table's :ISA): the register
     width, a flags register, condition codes (DEFREGS :codes: one compare answers both orders), its branches
     (HOST-BRANCHES) and the carry widths (HOST-CARRY-CHAINS). What a job costs and the instructions that do it
     come from the table's own cover (HOST-JOB), priced by the table's :COST; :TABLE is that table where it
     is not (ISEL-HOST HOST)"
    (let ((isa (host-fact host :isa)))
      (unless isa (error "flagfuse: host ~S declares no :ISA" host))
      (let* ((branches (host-branches isa))
             (arities (loop for b in branches unless (eq (second b) :flags) collect (length (second b))))
             (zero-p (some (lambda (r) (or (core::rf-zero r) (core::rf-zero-reads r))) (core::find-regs isa)))
             (chains (host-carry-chains host)))
        (list :name host
              :isa isa
              :gpr-width (host-gpr-width isa)
              :has-flags-p (and (isa-flag-registers isa :include-fielded t) t)
              :unified-cc-p (core:regs-codes-p isa)
              :has-cmp-branch-p (and (member 2 arities) t)
              :has-cbz-p (and (or (member 1 arities) (and (member 2 arities) zero-p)) t)
              :hw-carry-widths (sort (remove-duplicates
                                      (loop for ch in chains unless (getf ch :chained-in) collect (getf ch :width)))
                                     #'<)
              :flag-alu-p (and chains t) ; a carry's producer writes its result and a flag
              :branches branches
              :memo (make-hash-table :test 'equal)))))

  ;;; ---- a job: the host's cover of an expression, priced by its cost model --------------------

  (defun plan-names (plan)
    "the instructions of a cover PLAN, operands first"
    (when (and (consp plan) (eq (car plan) :op))
      (append (mapcan #'plan-names (cddddr plan)) (list (second plan)))))

  (defun host-table (host)
    (let ((own (host-fact (getf host :name) :table)))
      (if own (funcall own) (isel-host (getf host :name)))))

  (defun host-cover (host expr width &optional none-ok)
    "(cost . instructions) of HOST's cheapest cover of EXPR over registers (:reg x) of WIDTH bits; where it has
     none, :NONE when NONE-OK is true (returned as nil), else an error"
    (let* ((key (list expr width))
           (hit (or (gethash key (getf host :memo))
                    (setf (gethash key (getf host :memo))
                          (let ((*uwidth-leaf* (lambda (x) (and (consp x) (eq (car x) :reg) width))))
                            (with-isel-host ((host-table host))
                              (multiple-value-bind (cost plan)
                                  (cover (simp expr) :i64 nil (make-hash-table :test 'equal))
                                (if plan (cons cost (plan-names plan)) :none))))))))
      (cond ((not (eq hit :none)) hit)
            ((not none-ok) (error "flagfuse: host ~S covers no ~S" (getf host :name) expr)))))

  (defun host-spellings (host exprs width &optional none-ok)
    "HOST-COVER of the cheapest of EXPRS, equal spellings of one value; one instruction ends the search"
    (let ((best nil))
      (dolist (e exprs)
        (when (and best (null (cddr best))) (return))
        (let ((c (host-cover host e width t)))
          (when (and c (or (null best) (< (car c) (car best)))) (setq best c))))
      (or best (host-cover host (first exprs) width none-ok))))

  (defun host-count (host cost)
    "COST (of the host's :COST) in logical ANDs of the host, its one-instruction operation, at least one"
    (let* ((w (getf host :gpr-width))
           (unit (car (host-cover host '(logand (:reg a) (:reg b)) w))))
      (max 1 (floor (+ cost (floor unit 2)) unit))))

  (defun branch-holds-p (host br xs pred width)
    "does BR's condition, its registers the expressions XS over (:reg a) and (:reg b) of WIDTH bits, SAT-prove
     equal to PRED?"
    (let ((gpr (getf host :gpr-width)))
      (eq (car (prove-same `(b2i ,(sublis (mapcar #'cons (second br) xs) (third br) :test #'equal)) `(b2i ,pred)
                           :reg-width gpr :isa (getf host :isa)
                           :assume (and (< width gpr) `(and (< (:reg a) ,(ash 1 width)) (< (:reg b) ,(ash 1 width))))))
          :proved)))

  (defun value-tiles (host)
    "((cost name body params) ...): the instructions of HOST that make a register of two registers by arithmetic
     alone, the cheapest first"
    (with-isel-host ((host-table host))
      (labels ((arith-p (x)
                 (or (atom x)
                     (and (member (car x) '(wrap sext logand logior logxor lognot + - ash b2i < = if rotl))
                          (every #'arith-p (cdr x))))))
        (stable-sort (loop for tl in (funcall *tile-source*)
                           when (and (equal (getf tl :okinds) '(:i64 :i64)) (eq (getf tl :rkind) :i64)
                                     (not (getf tl :traps)) (arith-p (getf tl :body)))
                             collect (list (funcall *tile-cost* (getf tl :op) :i64) (getf tl :op) (getf tl :body)
                                           (getf tl :params)))
                     #'< :key #'first))))

  (defun host-branch (host pred width)
    "-> (values count names) of a branch on PRED, a predicate over (:reg a) and (:reg b) of WIDTH bits: a branch
     whose own condition SAT-proves equal to it; else, on a host with flags, the compare of PRED's cover (a
     subtraction where the cover names none, a logical AND for a test of one) and a branch on flags; else, on a
     host with no flags, one instruction of the operands and a branch on its result; else, and for a carry or an
     overflow where a compare does not leave it, PRED in a register and a branch on it, or nil where the host has
     no cover of PRED. A branch or a compare counts one: no host table prices them"
    (let* ((isa (getf host :isa))
           (args '((:reg a) (:reg b) 0))
           (branches (remove-if (lambda (br) (or (eq (second br) :flags)
                                                 (notevery (lambda (r) (gpr-operand-p isa r)) (second br))))
                                (getf host :branches)))
           (direct (dolist (br branches)
                     (when (some (lambda (xs) (branch-holds-p host br xs pred width))
                                 (if (cdr (second br))
                                     (loop for x in args nconc (loop for y in args collect (list x y)))
                                     (mapcar #'list args)))
                       (return (first br)))))
           (made (and (not direct) (not (getf host :has-flags-p))
                      (dolist (tl (value-tiles host))
                        (destructuring-bind (cost name body params) tl
                          (let ((br (some (lambda (xs)
                                            (let ((v (sublis (mapcar #'cons params xs) body)))
                                              (find-if (lambda (br) (and (not (cdr (second br)))
                                                                         (branch-holds-p host br (list v) pred width)))
                                                       branches)))
                                          '(((:reg a) (:reg b)) ((:reg b) (:reg a))))))
                            (when br (return (list (host-count host cost) name (first br))))))))))
      (cond
        (direct (values 1 (list direct)))
        (made (values (1+ (first made)) (rest made)))
        (t
          (let* ((flag-br (find :flags (getf host :branches) :key #'second))
                 (br (if flag-br (first flag-br) :branch))
                 (set (and (getf host :has-flags-p)
                           (cdr (host-spellings host (predicate-spellings pred width (getf host :gpr-width)) width t))))
                 (cc (car (last set)))
                 (own (mentions-p pred '(carry-out borrow-out add-overflow sub-overflow)))
                 ;; do the codes of a sum or a difference of WIDTH bits answer every predicate?
                 (sum-cc (and (getf host :unified-cc-p) (member width (getf host :hw-carry-widths)))))
            (cond ((or (not (getf host :has-flags-p)) (and own (not sum-cc)))
                   (let ((c (host-spellings host (predicate-spellings pred width (getf host :gpr-width)) width t)))
                     (when c
                       (multiple-value-bind (n names) (if (equal pred '(/= (:reg a) 0))
                                                          (values 1 (list br))
                                                          (host-branch host '(/= (:reg a) 0) width))
                         (values (+ n (host-count host (car c))) (append (cdr c) names))))))
                  ((and (consp cc) (eq (car cc) :cc) (not own))
                   ;; (what comes before the compare extends its operands)
                   (values (1+ (length set)) (append (butlast set) (list (second cc) br))))
                  ((or sum-cc (mentions-p pred '(logand)))
                   (let ((c (host-cover host (cond ((mentions-p pred '(logand)) '(logand (:reg a) (:reg b)))
                                                     ((mentions-p pred '(carry-out add-overflow))
                                                      `(wrap ,width (+ (:reg a) (:reg b))))
                                                     (t `(wrap ,width (- (:reg a) (:reg b)))))
                                          width)))
                       (values (1+ (host-count host (car c))) (append (cdr c) (list br)))))))))))

  (defun software-carry-extra (host sw w)
    "what SW, the cover of a high half with its carry computed, costs over the plain sum of the high half and
     the low sum, the producer's own instruction"
    (let ((plain (car (host-cover host `(wrap ,w (+ (:reg c) (:reg d))) w))))
      (max 0 (- (host-count host (car sw)) (host-count host plain) 1))))

  (defun flag-atom-name (atom)
    "Canonical flag field symbol (in :isel) of ATOM (:flag R f [i]), or nil."
    (when (and (consp atom) (eq (car atom) :flag) (third atom))
      (liveness-sym (third atom))))

  (defun host-eager-flag-cost (host flag-atom &optional guest-isa width)
    "Cost (in host instructions) of eagerly materialising FLAG-ATOM of a WIDTH-bit operation on HOST."
    (if (eq (getf host :isa) guest-isa)
        0                               ; the guest's flags are the host's own
        (let ((w (or width (getf host :gpr-width))))
          (host-count host (car (host-spellings host (flag-formulas (flag-atom-name flag-atom) w) w))))))

  ;;; ============================================================================
  ;;; Part 2: Universal Guest Step Semantic Extractor (DEFINSN + DEFX86 + Plists)
  ;;; ============================================================================

  (defun expr-contains-flag-p (expr)
    "True when EXPR references any (:flag ...) atom."
    (cond ((atom expr) nil)
          ((eq (car expr) 'quote) nil)
          ((eq (car expr) :flag) t)
          (t (some #'expr-contains-flag-p (cdr expr)))))

  (defun canon-flag-atom (x)
    "Canonicalize a (:flag R f [i]) form into :isel symbols so cross-package flag
     references (e.g. ISA.M6502::P vs ISEL::P) match uniformly."
    (when (and (consp x) (eq (car x) :flag))
      (if (fourth x)
          (list :flag (liveness-sym (second x)) (liveness-sym (third x)) (fourth x))
          (list :flag (liveness-sym (second x)) (liveness-sym (third x))))))

  (defun expr-flag-atoms (expr)
    "List of unique canonical (:flag ...) atoms referenced in EXPR."
    (let ((out nil))
      (labels ((walk (x)
                 (when (and (consp x) (not (eq (car x) 'quote)))
                   (if (eq (car x) :flag)
                       (pushnew (canon-flag-atom x) out :test #'equal)
                       (dolist (sub (cdr x)) (walk sub))))))
        (walk expr)
        (nreverse out))))

  (defun expr-reg-leaves (expr)
    "List of unique (:reg ...) leaves referenced in EXPR."
    (let ((out nil))
      (labels ((walk (x)
                 (when (and (consp x) (not (eq (car x) 'quote)))
                   (if (eq (car x) :reg)
                       (pushnew x out :test #'equal)
                       (dolist (sub (cdr x)) (walk sub))))))
        (walk expr)
        (nreverse out))))

  (defun expr-field-symbols (expr known-fields)
    "List of unique symbols in EXPR belonging to KNOWN-FIELDS alist ((sym . width) ...)."
    (let ((out nil))
      (labels ((walk (x)
                 (cond ((symbolp x)
                        (when (assoc x known-fields)
                          (pushnew x out :test #'eq)))
                       ((and (consp x) (not (eq (car x) 'quote)))
                        (dolist (sub (cdr x)) (walk sub))))))
        (walk expr)
        (nreverse out))))

  (defun dissect-flag-or-expr (isa reg-sym expr bmap)
    "Dissect a whole-flag-register write EXPR built from (logior (ash v pos) ...)
     into ((flag-atom . bit-expr) ...) using BMAP, or nil if not of that shape."
    (labels ((flatten-or (x)
               (if (and (consp x) (eq (car x) 'logior))
                   (loop for a in (cdr x) append (flatten-or a))
                   (list x)))
             (term-bit (x)
               (cond ((and (consp x) (eq (car x) 'ash) (= (length x) 3) (integerp (third x)) (>= (third x) 0))
                      (values (third x) (second x)))
                     (t (values 0 x)))))
      (when (and (consp expr) (eq (car expr) 'logior))
        (let ((out nil) (ok t))
          (dolist (term (flatten-or expr))
            (multiple-value-bind (pos val) (term-bit term)
              (let ((atoms (atoms-for-bit-range reg-sym pos 1 bmap)))
                (if (= (length atoms) 1)
                    (push (cons (first atoms) (simp val)) out)
                    (setq ok nil)))))
          (when (and ok out) (nreverse out))))))

  (defun dissect-flag-dpb-values (isa reg-sym expr bmap)
    "Like DISSECT-FLAG-DPB in liveness.lisp, returning ((flag-atom . val-expr) ...)
     for each 1-bit field written by a DPB chain rooted at REG-SYM (or a constant),
     or nil when not a clean DPB chain."
    (let ((pairs nil) (cur expr) (any nil))
      (loop while (and (consp cur) (eq (car cur) 'dpb) (= (length cur) 4)
                       (consp (third cur)) (eq (car (third cur)) 'byte)
                       (integerp (second (third cur))) (integerp (third (third cur))))
            do (let* ((v (simp (second cur)))
                      (w (second (third cur)))
                      (pos (third (third cur)))
                      (atoms (atoms-for-bit-range reg-sym pos w bmap)))
                 (setq any t)
                 (when (= (length atoms) 1)
                   (unless (assoc (first atoms) pairs :test #'equal)
                     (push (cons (first atoms) v) pairs)))
                 (setq cur (fourth cur))))
      (when (and any (or (place-expr-match-p cur reg-sym isa) (integerp cur)))
        (nreverse pairs))))

  (defvar *form-semantics* nil
    "a function of a step plist (:FORM name ...) -> its descriptor, or nil when it has no such form: a
     description that is no DEFINSN (flagx86.lisp, DEFX86)")

  (defun extract-if-cond (expr)
    "If EXPR is (if cond then else), (wrap w (if cond then else)), or (b2i cond),
     return (values cond then else kind)."
    (cond ((and (consp expr) (eq (car expr) 'wrap) (= (length expr) 3))
           (extract-if-cond (third expr)))
          ((and (consp expr) (eq (car expr) 'if) (= (length expr) 4))
           (values (second expr) (third expr) (fourth expr) :if))
          ((and (consp expr) (eq (car expr) 'b2i) (= (length expr) 2))
           (values (second expr) 1 0 :b2i))
          (t (values nil nil nil nil))))

  (defun flag-step-kind (flags result lhs rhs cin w fields isa)
    "-> (values kind borrow-inverted undecided): the operation whose deferred formulas (LAZY-FLAG-FORMULA) SAT proves
     equal to the step's: its RESULT and carry, or for a step with no result its zero, sign and carry. FLAGS are its
     flag writes, CIN the flag its result reads. :OTHER when none is: its flags have no formula and stay eager.
     UNDECIDED are then the kinds *PROVE-BUDGET* left :UNKNOWN"
    (let ((undecided nil))
      (labels ((flag (q)
                 (let ((names (case q (:zf '(zf z)) (:sf '(sf n)) (:cf '(cf c)))))
                   (cdr (find-if (lambda (fw) (member (flag-atom-name (car fw)) names :test #'core::same-name-p))
                                 flags))))
               (same (kind a b)
                 (let ((r (car (prove-flag-expr-same a b :fields fields :isa isa))))
                   (when (eq r :unknown) (pushnew kind undecided))
                   (eq r :proved))))
        (let ((cf (flag :cf)))
          (if (and (integerp cf) (null result) (null lhs))
              (values (if (= cf 1) :sec :clc) nil)
              (dolist (kind (if result '(:add :adc :sub :sbb :sbc :and :or :xor :inc :dec :mov-nz) '(:cmp :test))
                            (values :other nil (reverse undecided)))
                (dolist (inv (if (member kind '(:sub :cmp)) '(nil t) '(nil)))
                  (when (and lhs
                             (if (member kind '(:inc :dec :mov-nz)) (and (not rhs) (not cf)) rhs)
                             (or cin (not (member kind '(:adc :sbb :sbc)))))
                    (let ((st (make-lazy-flag-state :op-kind kind :width w :lhs lhs :rhs rhs :cin (or cin 0)
                                                    :borrow-inverted inv)))
                      (when (and (or (not result) (same kind `(wrap ,w ,result) (lazy-state-result-expr st)))
                                 (every (lambda (q) (or (not (flag q)) (same kind `(wrap 1 ,(flag q)) (lazy-flag-formula st q))))
                                        (if result '(:cf) '(:zf :sf :cf))))
                        (return-from flag-step-kind
                          (values kind (or inv (eq kind :sbc))))))))))))))

  (defun step-descriptor (&rest step &key flag-writes reg-writes lhs rhs result width fields isa consumer-kind
                          &allow-other-keys)
    "STEP with what its semantics say it is: :OP-KIND, :BORROW-INVERTED, :BASE-INSNS (0 for a step that only
     writes flags or branches), the kinds SAT left :UNDECIDED, and the :CARRY-OP consumer's carry"
    (let* ((read (and result (expr-flag-atoms result)))
           (cin (and (= (length read) 1) (first read))))
      (multiple-value-bind (kind inverted undecided) (flag-step-kind flag-writes result lhs rhs cin width fields isa)
        (append (and undecided (list :undecided undecided))
                (and cin (not consumer-kind) (member kind '(:adc :sbb :sbc))
                     (list :consumer-kind :carry-op :carry-flag cin :carry-write (first reg-writes)))
                (list :op-kind kind
                      :borrow-inverted inverted
                      :base-insns (if (and (null reg-writes) (or flag-writes (eq consumer-kind :branch))) 0 1))
                step))))

  (defun extract-definsn-step-semantics (isa insn &key assume static-flags extra-readers op-label)
    "Extract uniform semantic descriptor from any DEFINSN instruction of ISA via
     GUEST-WRITES and INSN-LIVENESS-INFO."
    (let* ((bmap (isa-flag-bit-map isa :include-fielded t))
           (scratch (liveness-scratch-names isa))
           (ctrl-places (liveness-control-places isa))
           (asm (or assume (guest-assumptions insn)))
           (rfields (guest-register-fields insn))
           (field-subs (remove-if (lambda (a) (or (member (car a) rfields) (not (integerp (cdr a))))) asm))
           (pure (guest-readers isa :extra extra-readers))
           (w0 (let ((*pure-fns* pure))
                 (latest-writes (guest-writes insn asm :static-pc t))))
           (gpr-w (or (gpr-slot-width insn) 64))
           (flag-writes nil)
           (reg-writes nil)
           (consumer-kind nil)
           (cond-expr nil)
           (select-true nil)
           (select-false nil)
           (fields (loop for f in (insn-fields insn)
                         unless (or (member (first f) rfields) (assoc (first f) field-subs))
                           collect (cons (first f) (third f)))))
      (multiple-value-bind (reads writes clobbers)
          (insn-liveness-info isa insn :assume asm :static-flags static-flags
                              :extra-readers extra-readers :include-fielded t)
        (dolist (p w0)
          (let* ((raw-place (car p))
                 (raw-val (cdr p))
                 (place (if (and (consp raw-place) (eq (car raw-place) :place))
                            (second raw-place)
                            raw-place)))
            (cond
              ((eq raw-place :unsupported) nil)
              ((and (consp place) (member (car place) '(:rf :flag))
                    (member (second place) scratch :test #'core::same-name-p))
               nil)
              ((and (consp raw-place) (eq (car raw-place) :effect)
                    (not (member (second raw-place) '(mem-write wmem-write smem-write))))
               nil)
              (t
               (let* ((sub-val (if field-subs (sublis field-subs raw-val) raw-val))
                      (val (fold-static-flags isa (simp sub-val) static-flags bmap)))
                 (cond
                   ;; Control write (branch)
                   ((or (member place ctrl-places :test #'equal)
                        (and (consp place) (eq (car place) :slot) (eq (liveness-sym (second place)) 'npc)))
                    (multiple-value-bind (c th el) (extract-if-cond val)
                      (declare (ignore th el))
                      (when (and c (expr-contains-flag-p c))
                        (setq consumer-kind :branch cond-expr c))))
                   ;; Memory store
                   ((and (consp raw-place) (eq (car raw-place) :effect))
                    nil)
                   ;; Individual flag write
                   ((and (consp place) (eq (car place) :flag))
                    (let ((atoms (canonicalize-flag-place isa place bmap)))
                      (when (= (length atoms) 1)
                        (push (cons (first atoms) val) flag-writes))))
                   ;; Whole flag register write (DPB chain or logior/ash)
                   ((and (consp place) (eq (car place) :rf) (null (cddr place))
                         (assoc (liveness-sym (second place)) bmap))
                    (let* ((rsym (liveness-sym (second place)))
                           (dpb-vals (dissect-flag-dpb-values isa rsym val bmap))
                           (or-vals (or dpb-vals (dissect-flag-or-expr isa rsym val bmap))))
                      (dolist (fv or-vals)
                        (push fv flag-writes))))
                   ;; Register write
                   (t
                    (let ((atoms (canonicalize-place isa raw-place bmap)))
                      (when (= (length atoms) 1)
                        (push (cons (first atoms) val) reg-writes)
                        (multiple-value-bind (c th el) (extract-if-cond val)
                          (cond
                            ((and c (expr-contains-flag-p c) (eql th 1) (eql el 0))
                             (setq consumer-kind :setcc cond-expr c))
                            ((and c (expr-contains-flag-p c))
                             (setq consumer-kind :cmov cond-expr c
                                   select-true th select-false el)))))))))))))
        (setq flag-writes (nreverse flag-writes)
              reg-writes (nreverse reg-writes))
        ;; Infer operands & width for candidate generation
        (let* ((all-exprs (append (mapcar #'cdr flag-writes) (mapcar #'cdr reg-writes)))
               (op-width (or (loop for e in all-exprs
                                   thereis (cond ((and (consp e) (eq (car e) 'wrap) (integerp (second e))) (second e))
                                                 ((and (consp e) (member (car e) '(carry-out borrow-out add-overflow sub-overflow))
                                                       (integerp (second e)))
                                                  (second e))
                                                 ((and (consp e) (eq (car e) 'bit-at) (integerp (third e)))
                                                  (1+ (third e)))
                                                 (t nil)))
                             gpr-w))
               (rleaves (remove-duplicates (loop for e in all-exprs append (expr-reg-leaves e)) :test #'equal))
               (fleaves (remove-duplicates (loop for e in all-exprs append (expr-field-symbols e fields)) :test #'eq))
               (in-operands (append rleaves fleaves))
               (lhs (first in-operands))
               (rhs (second in-operands))
               (primary-res (and reg-writes (cdr (first reg-writes)))))
          (step-descriptor :op (or op-label (insn-name insn))
                           :isa isa
                           :width op-width
                           :reg-width gpr-w
                           :reads reads
                           :writes writes
                           :clobbers clobbers
                           :flag-writes flag-writes
                           :reg-writes reg-writes
                           :lhs lhs
                           :rhs rhs
                           :result primary-res
                           :operands (mapcar (lambda (x) (cons x x)) in-operands)
                           :fields fields
                           :consumer-kind consumer-kind
                           :cond-expr cond-expr
                           :select-true select-true
                           :select-false select-false)))))

  (defun extract-step-semantics (isa step &key static-flags extra-readers)
    "Normalize one guest block STEP into a uniform semantic plist.
     STEP may be:
       - a plist (:form name [:regs ...] [:same-reg t] [:imm ...] [:op label]), read by *FORM-SEMANTICS*
       - a plist (:op label :reads ... :writes ... :flag-writes ... ...) (abstract / Z80)
       - a symbol naming a DEFINSN instruction in ISA or a form of *FORM-SEMANTICS*
       - an INSN-INFO struct
       - (insn-or-name . assume-alist)"
    (cond
      ((and (consp step) (keywordp (car step)) (getf step :form))
       (or (and *form-semantics* (funcall *form-semantics* step))
           (error "flagfuse: unknown form ~S" (getf step :form))))
      ((and (consp step) (keywordp (car step)))
       ;; Already an explicit descriptor plist: fill sensible defaults
       (let ((w (getf step :writes)))
         (append step
                 (unless (member :clobbers step) (list :clobbers w))
                 (unless (member :reg-width step) (list :reg-width (or (getf step :width) 64)))
                 (unless (member :base-insns step)
                   (list :base-insns (if (or (member (getf step :op-kind) '(:cmp :test :clc :sec))
                                             (eq (getf step :consumer-kind) :branch))
                                         0 1))))))
      ((and (consp step) (not (keywordp (car step))))
       (let* ((head (car step))
              (insn (if (symbolp head) (find-insn isa head) head)))
         (extract-definsn-step-semantics isa insn :assume (cdr step)
                                         :static-flags static-flags
                                         :extra-readers extra-readers)))
      (t
       (let ((insn (and isa (symbolp step) (find-insn isa step))))
         (cond
           (insn
            (extract-definsn-step-semantics isa insn :static-flags static-flags
                                            :extra-readers extra-readers))
           ((and (not (symbolp step)) (typep step 'insn-info))
            (extract-definsn-step-semantics isa step :static-flags static-flags
                                            :extra-readers extra-readers))
           ((and (symbolp step) *form-semantics* (funcall *form-semantics* (list :form step))))
           (t
            (error "flagfuse: cannot resolve step ~S in ISA ~S" step isa)))))))

  (defun extract-block-semantics (isa steps &key (exit-live :all) static-flags extra-readers)
    "Extract semantics for every step in STEPS and attach backward liveness from
     BLOCK-LIVENESS (src/isel/liveness.lisp). Returns (values sem-steps liveness)."
    (let* ((sems (mapcar (lambda (st)
                           (extract-step-semantics isa st
                                                   :static-flags static-flags
                                                   :extra-readers extra-readers))
                         steps))
           (live-steps (mapcar (lambda (s)
                                 (list :op (getf s :op)
                                       :reads (getf s :reads)
                                       :writes (getf s :writes)
                                       :clobbers (getf s :clobbers)))
                               sems))
           (liveness (block-liveness isa live-steps
                                     :exit-live exit-live
                                     :static-flags static-flags
                                     :extra-readers extra-readers)))
      (values sems liveness)))

  ;;; ============================================================================
  ;;; Part 3: Producer-Reader Flag Fusion & Carry-Chain Fusion (SAT-Proved)
  ;;; ============================================================================

  (defun subst-flag-exprs (expr flag-writes)
    "Substitute producer's FLAG-WRITES alist (((:flag R f) . expr) ...) into EXPR,
     matching canonical cross-package flag atoms."
    (cond ((atom expr) expr)
          ((eq (car expr) 'quote) expr)
          ((eq (car expr) :flag)
           (let ((hit (assoc (canon-flag-atom expr) flag-writes :test #'equal)))
             (if hit (cdr hit) expr)))
          (t (cons (car expr) (mapcar (lambda (sub) (subst-flag-exprs sub flag-writes)) (cdr expr))))))

  (defun collect-proof-leaves (expr fields)
    "Collect unique (:reg ...) and field-symbol leaves in EXPR for quick sample filtering."
    (let ((regs (expr-reg-leaves expr))
          (fs (expr-field-symbols expr fields)))
      (append regs fs)))

  (defun quick-sample-vals (w)
    "Small deterministic set of corner values for fast candidate pre-filtering at width W."
    (let* ((mask (1- (ash 1 w)))
           (sign (ash 1 (1- w)))
           (smax (1- sign)))
      (remove-duplicates (list 0 1 2 smax sign (1+ sign) (logand (- mask 1) mask) mask))))

  (defun eval-sample-expr (expr env)
    "Evaluate core expression EXPR with leaf bindings ENV (alist leaf -> int)."
    (labels ((subst-leaves (x)
               (let ((hit (assoc x env :test #'equal)))
                 (cond (hit (cdr hit))
                       ((atom x) x)
                       ((eq (car x) 'quote) x)
                       (t (cons (car x) (mapcar #'subst-leaves (cdr x))))))))
      (let ((form (subst-leaves expr)))
        (eval form))))

  (defun candidate-agrees-samples-p (composed-b2i cand-b2i leaves w)
    "Fast pre-filter on corner samples before invoking SAT PROVE-SAME.
     If evaluation cannot run (e.g. symbolic memory or unsupported leaf), returns T
     so SAT decides authoritatively."
    ;; (a constant's candidates read registers that it does not)
    (setq leaves (union leaves (expr-reg-leaves cand-b2i) :test #'equal))
    (when (> (length leaves) 3) (return-from candidate-agrees-samples-p t))
    (when (or (mentions-p composed-b2i '(mem-read wmem-read smem-read :slot :rf :flag undefined))
              (mentions-p cand-b2i '(mem-read wmem-read smem-read :slot :rf :flag undefined)))
      (return-from candidate-agrees-samples-p t))
    (let ((vals (quick-sample-vals (min w 16))))
      (labels ((check (rem env)
                 (if (null rem)
                     (eql (eval-sample-expr composed-b2i env)
                          (eval-sample-expr cand-b2i env))
                     (every (lambda (v) (check (cdr rem) (cons (cons (car rem) v) env))) vals))))
        (check leaves nil))))

  (defun prove-flag-expr-same (guest-expr fused-expr &key fields (reg-width 64) isa)
    "Prove bit-exact equivalence of GUEST-EXPR and FUSED-EXPR via SAT PROVE-SAME."
    (prove-same guest-expr fused-expr
                :fields fields
                :reg-width reg-width
                :isa isa))

  (defun fuse-flag-predicate (producer consumer &key (verify t))
    "Symbolically compose PRODUCER's flag writes into CONSUMER's predicate condition,
     discover the simplest canonical fused predicate, and SAT-prove equivalence.
     Returns a fused-predicate plist (:kind :pred :composed :canonical :proved :proof)
     or NIL if no fusion applies."
    (let* ((cond-expr (getf consumer :cond-expr))
           (fwrites (getf producer :flag-writes)))
      (when (and cond-expr fwrites)
        (let* ((composed (simp (subst-flag-exprs cond-expr fwrites)))
               (w (or (getf producer :width) 64))
               (reg-w (or (getf producer :reg-width) 64))
               (isa (or (getf producer :isa) (getf consumer :isa)))
               (fields (append (getf producer :fields) (getf consumer :fields)))
               (lhs (getf producer :lhs))
               (rhs (getf producer :rhs))
               (res (getf producer :result))
               (composed-b2i (normalize-bool-expr composed))
               (leaves (collect-proof-leaves composed-b2i fields)))
          ;; Only fuse when every flag read by CONSUMER is supplied by PRODUCER's flag writes!
          ;; (PRODUCER's own result expression may still mention its own carry-in flag, e.g. ADC; JNZ,
          ;;  which PROVE-SAME blasts identically on both sides via *PROVE-ISA*.)
          (when (every (lambda (fa) (assoc fa fwrites :test #'equal)) (expr-flag-atoms cond-expr))
            (dolist (cand (flag-fusion-candidates w lhs rhs res) nil)
              (let* ((ckind (car cand))
                     (cpred (cdr cand))
                     (cand-b2i (normalize-bool-expr cpred)))
                (when (candidate-agrees-samples-p composed-b2i cand-b2i leaves w)
                  (let ((proof (if verify
                                   (prove-flag-expr-same composed-b2i cand-b2i
                                                         :fields fields :reg-width reg-w :isa isa)
                                   '(:proved))))
                    (when (eq (car proof) :proved)
                      (return (list :fusion-kind (ecase (getf consumer :consumer-kind)
                                                   (:branch :fused-branch)
                                                   (:setcc :fused-setcc)
                                                   (:cmov :fused-cmov))
                                    :pred-kind ckind
                                    :width w
                                    :lhs lhs
                                    :rhs rhs
                                    :result res
                                    :composed composed-b2i
                                    :canonical cand-b2i
                                    :pred cpred
                                    :proved (eq (car proof) :proved)
                                    :proof proof))))))))))))

  (defun fuse-carry-chain (producer consumer host &key (verify t))
    "Fuse a carry/borrow producer P (ADD, SUB, CLC, SEC, ADC, SBB, ADDS, SUBS...)
     with a carry-in consumer C (ADC, SBB, SBC, ADCS, SBCS...).
     Selects a constant-carry fold, HOST's derived carry chain (HOST-CARRY-CHAINS), or a
     software carry, and SAT-proves bit-exact equivalence of the host carry lowering against the
     composed guest semantics!"
    (let* ((cflag (getf consumer :carry-flag))
           (cwrite (getf consumer :carry-write))
           (fwrites (getf producer :flag-writes))
           (cprod (and cflag (assoc cflag fwrites :test #'equal))))
      (when (and cprod cwrite)
        (let* ((c-expr (cdr cprod))
               (raw-hi (cdr cwrite))
               (composed-hi (simp (subst-flag-exprs raw-hi (list cprod))))
               (w (or (getf consumer :width) (getf producer :width) 64))
               (reg-w (or (getf consumer :reg-width) (getf producer :reg-width) 64))
               (isa (or (getf consumer :isa) (getf producer :isa)))
               (fields (append (getf producer :fields) (getf consumer :fields)))
               (op-c (getf consumer :op-kind))
               (op-p (getf producer :op-kind))
               (hi-a (getf consumer :lhs))
               (hi-b (getf consumer :rhs))
               (lo-a (getf producer :lhs))
               (lo-b (getf producer :rhs))
               (hw-p (member w (getf host :hw-carry-widths))))
          (cond
            ;; Case 1: Constant carry producer (CLC; ADC -> plain ADD; SEC; SBC -> plain SUB)
            ((integerp c-expr)
             (let* ((simp-expr (cond
                                 ((and (= c-expr 0) (eq op-c :adc) hi-a hi-b)
                                  `(wrap ,w (+ ,hi-a ,hi-b)))
                                 ((and (= c-expr 1) (eq op-c :sbc) (getf consumer :borrow-inverted) hi-a hi-b)
                                  `(wrap ,w (- ,hi-a ,hi-b)))
                                 ((and (= c-expr 0) (eq op-c :sbb) hi-a hi-b)
                                  `(wrap ,w (- ,hi-a ,hi-b)))
                                 (t composed-hi)))
                    (proof (if verify
                               (prove-flag-expr-same composed-hi simp-expr
                                                     :fields fields :reg-width reg-w :isa isa)
                               '(:proved))))
               (when (eq (car proof) :proved)
                 (list :fusion-kind :fused-const-carry
                       :width w
                       :const-carry c-expr
                       :composed composed-hi
                       :canonical simp-expr
                       :host-ops (cdr (host-cover host `(wrap ,w (,(if (member op-c '(:sbc :sbb)) '- '+) (:reg a) (:reg b))) w))
                       :extra-cost 0    ; the constant folds into the consumer's own operation
                       :eliminates-producer t
                       :proved t
                       :proof proof))))
            ;; Case 2: Binary carry/borrow chain (ADD+ADC, SUB+SBB, ADC+ADC, ADDS+ADCS)
            ((and lo-a lo-b hi-a hi-b)
             (let* ((is-sub (or (eq op-c :sbb) (eq op-c :sbc) (eq op-p :sub)))
                    (lo-cin (or (getf producer :carry-flag) 0))
                    ;; the host's carry chain is what HOST-CARRY-CHAINS proved; without one, on a wider
                    ;; host the carry is the sum's bit W, else a comparison
                    (gpr-w (getf host :gpr-width))
                    (host-hi-expr
                      (cond
                        ((and hw-p (not is-sub))
                         `(wrap ,w (+ ,hi-a ,hi-b (carry-out ,w ,lo-a ,lo-b ,lo-cin))))
                        ((and hw-p (eql lo-cin 0))
                         `(wrap ,w (- ,hi-a ,hi-b (borrow-out ,w ,lo-a ,lo-b))))
                        ((and (not is-sub) (< w gpr-w))
                         (if (eql lo-cin 0)
                             `(wrap ,w (+ ,hi-a ,hi-b (ash (+ (wrap ,w ,lo-a) (wrap ,w ,lo-b)) ,(- w))))
                             `(wrap ,w (+ ,hi-a ,hi-b (ash (+ (wrap ,w ,lo-a) (wrap ,w ,lo-b) ,lo-cin) ,(- w))))))
                        ((and (not is-sub) (eql lo-cin 0))
                         `(wrap ,w (+ ,hi-a ,hi-b (b2i (< (wrap ,w (+ ,lo-a ,lo-b)) (wrap ,w ,lo-a))))))
                        ((not is-sub)
                         `(wrap ,w (+ ,hi-a ,hi-b (carry-out ,w ,lo-a ,lo-b ,lo-cin))))
                        ((eql lo-cin 0)
                         `(wrap ,w (- ,hi-a ,hi-b (b2i (< (wrap ,w ,lo-a) (wrap ,w ,lo-b))))))
                        (t
                         `(wrap ,w (- ,hi-a ,hi-b (borrow-out ,w ,lo-a ,lo-b ,lo-cin))))))
                    (chain (and hw-p (find-host-carry-chain (host-carry-chains (getf host :name))
                                                            (if is-sub :sub :add) w nil)))
                    ;; without a chain: the carry in a register, then added: what that costs over the two sums
                    ;; (the sum before its shift in whole registers where the host adds them, the operands being
                    ;; zero-extended; one with no whole-register add, the 6600, in one bit over the operation's)
                    (sw (and (not chain)
                             (flet ((spell (m)
                                      `(wrap ,w (,(if is-sub '- '+) (:reg c) (:reg d)
                                                 ,(cond ((>= w gpr-w)
                                                         (if is-sub
                                                             '(b2i (< (:reg a) (:reg b)))
                                                             `(b2i (< (wrap ,w (+ (:reg a) (:reg b))) (:reg a)))))
                                                        (is-sub `(bit-at (wrap ,m (- (:reg a) (:reg b))) ,(1- m)))
                                                        (t `(ash (wrap ,m (+ (:reg a) (:reg b))) ,(- w))))))))
                               (or (and (< w gpr-w) (host-cover host (spell gpr-w) w t))
                                   (host-cover host (spell (if (< w gpr-w) (1+ w) w)) w)))))
                    (host-ops (if chain (list (getf chain :lo-op) (getf chain :hi-op)) (cdr sw)))
                    (proof (if verify
                               (prove-flag-expr-same composed-hi host-hi-expr
                                                     :fields fields :reg-width reg-w :isa isa)
                               '(:proved))))
                (when (eq (car proof) :proved)
                  (progn
                    (list :fusion-kind (if hw-p :fused-hw-carry-chain :fused-sw-carry-chain)
                          :width w
                          :is-sub is-sub
                          :composed composed-hi
                          :canonical host-hi-expr
                          :host-ops host-ops
                          :derived-chain (and chain host-ops)
                          ;; a chain's halves are the two operations' own; without one, what SW costs over them
                          :extra-cost (if chain 0 (software-carry-extra host sw w))
                          :eliminates-producer nil
                          :proved t
                          :proof proof)))))
            (t nil))))))

  ;;; ============================================================================
  ;;; Part 4: Lazy Flag Representation, Deferred Formulas & SAT Verification
  ;;; ============================================================================

  (defun make-lazy-flag-state (&key mode op-kind width lhs rhs (cin 0) result borrow-inverted)
    "Construct a deferred lazy flag state:
       MODE: :lazy-res (keeps RESULT only; sufficient for ZF/SF/PF/N/Z)
             :lazy-op  (keeps (op-kind, width, lhs, rhs, cin); sufficient for ALL flags)"
    (list :mode mode
          :op-kind op-kind
          :width width
          :lhs lhs
          :rhs rhs
          :cin cin
          :result result
          :borrow-inverted borrow-inverted))

  (defun result-only-flag-p (flag-atom)
    "True when FLAG-ATOM depends solely on the operation result (ZF/Z, SF/N, PF)."
    (member (flag-atom-name flag-atom) '(zf z sf n pf) :test #'core::same-name-p))

  (defun lazy-state-result-expr (state)
    "Compute or return the W-bit result expression of lazy STATE."
    (or (getf state :result)
        (let ((op (getf state :op-kind))
              (w (getf state :width))
              (a (getf state :lhs))
              (b (getf state :rhs))
              (c (or (getf state :cin) 0)))
          (ecase op
            (:add `(wrap ,w (+ ,a ,b)))
            (:adc `(wrap ,w (+ ,a ,b ,c)))
            ((:sub :cmp) `(wrap ,w (- ,a ,b)))
            (:sbb `(wrap ,w (- ,a (+ ,b ,c))))
            (:sbc `(wrap ,w (- ,a ,b (- 1 ,c))))
            ((:and :test) `(wrap ,w (logand ,a ,b)))
            (:or `(wrap ,w (logior ,a ,b)))
            (:xor `(wrap ,w (logxor ,a ,b)))
            (:inc `(wrap ,w (+ ,a 1)))
            (:dec `(wrap ,w (- ,a 1)))
            (:mov-nz `(wrap ,w ,a))))))

  (defun lazy-flag-formula (state query &optional none-ok)
    "Return the bit-exact core-vocabulary expression (0/1 integer) for QUERY
     materialised on demand from lazy flag STATE.
     QUERY may be:
       - individual flag keyword/symbol: :zf/:z, :sf/:n, :cf/:c, :of/:v, :pf, :af
       - a (:flag R f) atom
       - compound relational predicate: :e, :ne, :l, :ge, :le, :g, :b, :ae, :be, :a
     Where STATE's operation has none for QUERY: nil when NONE-OK is true, else an error"
    (let* ((q (if (and (consp query) (eq (car query) :flag))
                  (intern (symbol-name (third query)) :keyword)
                  (intern (symbol-name query) :keyword)))
           (op (getf state :op-kind))
           (w (getf state :width))
           (a (getf state :lhs))
           (b (getf state :rhs))
           (c (or (getf state :cin) 0))
           (inv (getf state :borrow-inverted))
           (res (and (or (getf state :result) (not (member op '(:other :clc :sec))))
                     (lazy-state-result-expr state)))
           (ua (and a `(wrap ,w ,a)))
           (ub (and b `(wrap ,w ,b)))
           (sa (and ua `(sext ,w ,ua)))
           (sb (and ub `(sext ,w ,ub))))
      (flet ((none ()
               (if none-ok
                   (return-from lazy-flag-formula nil)
                   (error "flagfuse: no lazy ~A formula for op ~S" q op))))
        (unless res (none))
        (case q
          ((:zf :z)
           (if (and (member op '(:cmp :sub)) ua ub)
               `(b2i (= ,ua ,ub))
               `(b2i (= (wrap ,w ,res) 0))))
          ((:sf :n)
           `(bit-at (wrap ,w ,res) ,(1- w)))
          (:pf
           `(even-parity 8 (wrap 8 ,res)))
          ((:cf :c)
           (case op
             (:add `(carry-out ,w ,a ,b))
             (:adc `(carry-out ,w ,a ,b ,c))
             ((:sub :cmp)
              (if inv
                  `(b2i (>= ,ua ,ub))
                  `(borrow-out ,w ,a ,b)))
             (:sbb `(borrow-out ,w ,a ,b ,c))
             (:sbc `(- 1 (borrow-out ,w ,a ,b (- 1 ,c))))
             ((:and :or :xor :test) 0)
             (:clc 0)
             (:sec 1)
             (t (none))))
          ((:of :v)
           (case op
             (:add `(add-overflow ,w ,a ,b))
             (:adc `(add-overflow ,w ,a ,b ,c))
             (:inc `(add-overflow ,w ,a 1))
             ((:sub :cmp) `(sub-overflow ,w ,a ,b))
             (:sbb `(sub-overflow ,w ,a ,b ,c))
             (:sbc `(sub-overflow ,w ,a ,b (- 1 ,c)))
             (:dec `(sub-overflow ,w ,a 1))
             ((:and :or :xor :test) 0)
             (t (none))))
          (:af
           (case op
             (:add `(carry-out 4 ,a ,b))
             (:adc `(carry-out 4 ,a ,b ,c))
             (:inc `(carry-out 4 ,a 1))
             ((:sub :cmp) `(borrow-out 4 ,a ,b))
             (:sbb `(borrow-out 4 ,a ,b ,c))
             (:dec `(borrow-out 4 ,a 1))
             ((:and :or :xor :test) 0)    ; undefined on x86: any value does
             (t (none))))
          ;; Compound relational predicates directly from lazy operands (no SF/OF/CF materialisation!)
          (:e  (if (and (member op '(:cmp :sub)) ua ub) `(b2i (= ,ua ,ub)) `(b2i (= (wrap ,w ,res) 0))))
          (:ne (if (and (member op '(:cmp :sub)) ua ub) `(b2i (/= ,ua ,ub)) `(b2i (/= (wrap ,w ,res) 0))))
          (:l  (cond ((and (member op '(:cmp :sub)) sa sb) `(b2i (< ,sa ,sb)))
                     ((member op '(:and :or :xor :test)) `(bit-at (wrap ,w ,res) ,(1- w)))
                     (t `(b2i (/= ,(lazy-flag-formula state :sf) ,(lazy-flag-formula state :of))))))
          (:ge (cond ((and (member op '(:cmp :sub)) sa sb) `(b2i (>= ,sa ,sb)))
                     ((member op '(:and :or :xor :test)) `(logxor 1 (bit-at (wrap ,w ,res) ,(1- w))))
                     (t `(b2i (= ,(lazy-flag-formula state :sf) ,(lazy-flag-formula state :of))))))
          (:le (cond ((and (member op '(:cmp :sub)) sa sb) `(b2i (<= ,sa ,sb)))
                     (t `(b2i (or (= ,(lazy-flag-formula state :zf) 1)
                                  (/= ,(lazy-flag-formula state :sf) ,(lazy-flag-formula state :of)))))))
          (:g  (cond ((and (member op '(:cmp :sub)) sa sb) `(b2i (> ,sa ,sb)))
                     (t `(b2i (and (= ,(lazy-flag-formula state :zf) 0)
                                   (= ,(lazy-flag-formula state :sf) ,(lazy-flag-formula state :of)))))))
          (:b  (cond ((and (member op '(:cmp :sub)) ua ub) `(b2i (< ,ua ,ub)))
                     (t `(b2i (= ,(lazy-flag-formula state :cf) 1)))))
          (:ae (cond ((and (member op '(:cmp :sub)) ua ub) `(b2i (>= ,ua ,ub)))
                     (t `(b2i (= ,(lazy-flag-formula state :cf) 0)))))
          (:be (cond ((and (member op '(:cmp :sub)) ua ub) `(b2i (<= ,ua ,ub)))
                     (t `(b2i (or (= ,(lazy-flag-formula state :cf) 1)
                                  (= ,(lazy-flag-formula state :zf) 1))))))
          (:a  (cond ((and (member op '(:cmp :sub)) ua ub) `(b2i (> ,ua ,ub)))
                     (t `(b2i (and (= ,(lazy-flag-formula state :cf) 0)
                                   (= ,(lazy-flag-formula state :zf) 0))))))
          (t (none))))))

  (defun step-lazy-state (step &optional (mode :lazy-op))
    "Build the lazy flag state descriptor from an extracted guest STEP."
    (let* ((op-kind (getf step :op-kind))
           (w (getf step :width))
           (lhs (getf step :lhs))
           (rhs (getf step :rhs))
           (res (getf step :result))
           (cin (or (getf step :carry-flag) 0)))
      (make-lazy-flag-state
       :mode mode
       :op-kind op-kind
       :width w
       :lhs lhs
       :rhs rhs
       :cin cin
       :result res
       :borrow-inverted (getf step :borrow-inverted))))

  (defun guest-compound-flag-expr (fwrites query)
    "Build the architectural flag-bit boolean expression for compound QUERY from
     FWRITES (((:flag R f) . expr) ...), as defined by x86/6502/A64 condition semantics."
    (flet ((fval (names)
             (let ((hit (find-if (lambda (fw)
                                   (member (flag-atom-name (car fw)) names :test #'core::same-name-p))
                                 fwrites)))
               (and hit (cdr hit)))))
      (let ((zf (fval '(zf z)))
            (sf (fval '(sf n)))
            (cf (fval '(cf c)))
            (of (fval '(of v)))
            (pf (fval '(pf)))
            (af (fval '(af))))
        (case query
          ((:zf :z) zf)
          ((:sf :n) sf)
          ((:cf :c) cf)
          ((:of :v) of)
          (:pf pf)
          (:af af)
          (:e  (and zf `(b2i (= ,zf 1))))
          (:ne (and zf `(b2i (= ,zf 0))))
          (:l  (and sf of `(b2i (/= ,sf ,of))))
          (:ge (and sf of `(b2i (= ,sf ,of))))
          (:le (and zf sf of `(b2i (or (= ,zf 1) (/= ,sf ,of)))))
          (:g  (and zf sf of `(b2i (and (= ,zf 0) (= ,sf ,of)))))
          (:b  (and cf `(b2i (= ,cf 1))))
          (:ae (and cf `(b2i (= ,cf 0))))
          (:be (and cf zf `(b2i (or (= ,cf 1) (= ,zf 1)))))
          (:a  (and cf zf `(b2i (and (= ,cf 0) (= ,zf 0)))))))))

  (defun prove-lazy-flag-formula (step query)
    "SAT-prove that LAZY-FLAG-FORMULA for QUERY matches STEP's exact extracted
     ISA semantics (individual flag write or compound condition over flag writes).
     Returns (values proved-p proof-result lazy-expr guest-expr)."
    (let* ((fwrites (getf step :flag-writes))
           (guest-expr (guest-compound-flag-expr fwrites query))
           (state (step-lazy-state step :lazy-op))
           (lazy-expr (lazy-flag-formula state query)))
      (unless guest-expr
        (return-from prove-lazy-flag-formula (values nil '(:missing-flag) lazy-expr nil)))
      ;; Wrap single-bit flags cleanly in (b2i (= x 1)) if needed so both are 0/1 ints
      (let* ((r (prove-flag-expr-same guest-expr lazy-expr
                                      :fields (getf step :fields)
                                      :reg-width (or (getf step :reg-width) 64)
                                      :isa (getf step :isa))))
        (values (eq (car r) :proved) r lazy-expr guest-expr))))

  (defun verify-lazy-flag-suite (isa step queries &key static-flags)
    "SAT-prove every query in QUERIES for guest instruction STEP of ISA.
     Returns (values proved-count total-count details)."
    (let* ((sem (extract-step-semantics isa step :static-flags static-flags))
           (proved 0) (total 0) (details nil))
      (dolist (q queries (values proved total (nreverse details)))
        (incf total)
        (multiple-value-bind (ok proof lazy-e guest-e)
            (prove-lazy-flag-formula sem q)
          (declare (ignore lazy-e guest-e))
          (when ok (incf proved))
          (push (list :query q :proved ok :proof (car proof)) details)))))

  ;;; ============================================================================
  ;;; Part 5: Def-Use Flag Provenance & Block-Level Cost-Driven Optimiser
  ;;; ============================================================================

  (defun trace-flag-consumers (sem-steps liveness)
    "Trace per-flag def-use chains across a basic block.
     For each producer step index I that writes at least one flag bit, computes:
       :live-flags      flag bits written by I that are live in LIVE-OUT(I)
       :dead-flags      flag bits written by I that are dead in LIVE-OUT(I)
       :consumers       alist ((consumer-idx . (flag-atom ...)) ...) of downstream
                        instructions reading I's live flags before overwrite
       :escapes         list of I's flag bits live at block exit without overwrite
       :clobbered-ops   true if any intervening instruction before the last consumer
                        modifies one of I's input operands
     Handles partial flag updates (e.g. INC preserving CF from an earlier ADD)!"
    (let* ((n (length sem-steps))
           (vec-sem (coerce sem-steps 'vector))
           (vec-live (coerce liveness 'vector))
           (last-live-out (if (> n 0) (getf (aref vec-live (1- n)) :live-flags-out) nil))
           (info (make-array n :initial-element nil)))
      (dotimes (i n info)
        (let* ((st (aref vec-sem i))
               (lv (aref vec-live i))
               (f-written (remove-if-not #'flag-atom-p (getf st :writes)))
               (f-live (remove-if-not (lambda (f) (member f (getf lv :live-flags-out) :test #'equal))
                                      f-written))
               (f-dead (getf lv :dead-flag-writes))
               (active (copy-list f-live))
               (consumers nil)
               (in-regs (remove-if-not (lambda (a) (and (consp a) (eq (car a) :reg)))
                                       (getf st :reads)))
               (op-clobbered nil))
          (when f-written
            ;; Walk forward from i+1..n-1 tracking surviving bits of producer i
            (loop for j from (1+ i) below n
                  while active
                  do (let* ((sj (aref vec-sem j))
                            (rj (getf sj :reads))
                            (cj (getf sj :clobbers))
                            (wj (getf sj :writes))
                            (used (remove-if-not (lambda (f) (member f rj :test #'equal)) active)))
                       (when used
                         (push (cons j used) consumers))
                       ;; Check if producer's input regs were overwritten BEFORE a later consumer
                       (when (and (not used)
                                  (some (lambda (r) (member r wj :test #'equal)) in-regs))
                         (setq op-clobbered t))
                       ;; Kill any flags overwritten unconditionally by j
                       (setq active (set-diff-eq active cj))))
            ;; Surviving active flags that are in block exit live-out escape the block
            (let ((escapes (remove-if-not (lambda (f) (member f last-live-out :test #'equal)) active)))
              (setf (aref info i)
                    (list :index i
                          :op (getf st :op)
                          :written-flags f-written
                          :live-flags f-live
                          :dead-flags f-dead
                          :consumers (nreverse consumers)
                          :escapes escapes
                          :in-place-clobber (some (lambda (r) (member r (getf st :writes) :test #'equal))
                                                  in-regs)
                          :intervening-clobber op-clobbered))))))))

  (defun host-cc-reuse (host pred-kind modes)
    "-> (values mode held): MODE is what a compare leaves in HOST's condition codes for a branch on PRED-KIND: the
     operands' :SIGNED or :UNSIGNED order, :ANY of the two for their equality, the :RESULT against zero, or a compare
     of its own. HELD, do the codes that a compare for each of MODES left answer it, so that the branch is all?"
    (let ((mode (case pred-kind
                  ((:slt :sge :sle :sgt) :signed)
                  ((:ult :uge :ule :ugt :borrow1 :borrow0) :unsigned)
                  ((:res-eq0 :res-ne0 :res-lt0 :res-ge0) :result)
                  ((:sum-lt :sum-ge :carry1 :carry0) :carry)
                  ((:add-ov1 :add-ov0 :sub-ov1 :sub-ov0) :overflow)
                  (t :any))))
      (values mode
              (and (getf host :has-flags-p) modes
                   (or (getf host :unified-cc-p)
                       (member mode modes)
                       (and (eq mode :any) (intersection '(:signed :unsigned) modes))
                       (and (member mode '(:signed :unsigned)) (equal modes '(:any))))
                   t))))

  (defun select-fused-host-ops (host fusion)
    "-> (values count instructions) of a verified FUSION on HOST, or nil where the host has no cover of it."
    (let* ((fkind (getf fusion :fusion-kind))
           (pkind (getf fusion :pred-kind))
           (w (getf fusion :width))
           (pred (and pkind (not (member pkind '(:const-true :const-false)))
                      (cdr (or (assoc pkind (flag-fusion-candidates
                                             w '(:reg a) (if (member pkind '(:self-eq0 :self-ne0 :self-lt0 :self-ge0))
                                                             '(:reg a) '(:reg b))
                                             '(:reg r)))
                               (error "flagfuse: no predicate ~S" pkind))))))
      (when (and pkind (null pred) (not (eq fkind :fused-branch)))
        ;; a truth known here: the constant, or the operand it selects, in the destination
        (return-from select-fused-host-ops (values 1 (list (if (eq fkind :fused-setcc) :constant :move)))))
      (ecase fkind
        (:fused-branch
         (cond
           ((eq pkind :const-true) (values 1 '(:branch)))
           ((eq pkind :const-false) (values 0 nil))
           ;; the ALU's own flags, or a branch that compares its result
           ((and (member pkind '(:res-eq0 :res-ne0 :res-lt0 :res-ge0)) (getf host :flag-alu-p))
            (let ((br (find :flags (getf host :branches) :key #'second)))
              (values 1 (list (if br (first br) :branch)))))
           ((member pkind '(:and-eq0 :and-ne0 :and-lt0 :and-ge0))
            (let ((c (host-cover host '(logand (:reg a) (:reg b)) w))
                  (br (find :flags (getf host :branches) :key #'second)))
              (values (1+ (host-count host (car c)))
                      (append (cdr c) (if br
                                  (list (first br))
                                  (multiple-value-bind (n names) (host-branch host '(= (:reg a) 0) w)
                                    (declare (ignore n))
                                    names))))))
           (t (host-branch host (subst '(:reg a) '(:reg r) pred :test #'equal) w))))
        (:fused-setcc
         (let ((c (host-spellings host (predicate-spellings pred w (getf host :gpr-width)) w t)))
           (and c (values (host-count host (car c)) (cdr c)))))
        (:fused-cmov
         ;; a select, or on a host with none the flag's mask (branchsel.lisp)
         (let* ((choice `(if ,pred (:reg c) (:reg d)))
                (mask (let ((*uwidth-leaf* (lambda (x) (and (consp x) (eq (car x) :reg) w))))
                        (select-as-mask choice :i64)))
                (c (host-spellings host (cons choice mask) w t)))
           (and c (values (host-count host (car c)) (cdr c)))))
        ((:fused-hw-carry-chain :fused-sw-carry-chain :fused-const-carry)
         (values (getf fusion :extra-cost)
                 (getf fusion :host-ops))))))

  (defun producer-has-alu-result-p (step)
    "True when STEP computes a non-flag GPR result (e.g. ADD/SUB/AND/LDA), false for pure CMP/TEST/CLC."
    (not (null (getf step :reg-writes))))

  (defun step-baseline-flag-cost (host step guest-isa)
    "Cost (in host instructions) of eagerly materialising ALL flags written by STEP on HOST."
    (let ((fw (remove-if-not #'flag-atom-p (getf step :writes))))
      (loop for f in fw sum (host-eager-flag-cost host f guest-isa (getf step :width)))))

  (defun step-live-flag-cost (host live-flags guest-isa width)
    "Cost (in host instructions) of eagerly materialising LIVE-FLAGS on HOST."
    (loop for f in live-flags sum (host-eager-flag-cost host f guest-isa width)))

  (defun step-consumer-baseline-cost (host step)
    "Baseline instruction cost of a flag consumer STEP when flags were already
     materialised eagerly into architectural flag slots."
    (case (getf step :consumer-kind)
      (:branch
       ;; Read 1 or 2 flag bits (e.g. SF ^ OF for JL, or ZF | (SF ^ OF) for JLE) + branch
       (let ((nf (length (remove-if-not #'flag-atom-p (getf step :reads)))))
         (+ (max 1 nf) (if (getf host :has-cmp-branch-p) 1 2))))
      (:setcc
       (max 1 (length (remove-if-not #'flag-atom-p (getf step :reads)))))
      (:cmov
       (+ (max 1 (length (remove-if-not #'flag-atom-p (getf step :reads)))) 2))
      (:carry-op 2) ; read carry bit + add carry
      (t 0)))

  (defun optimize-block-flags (guest-isa steps host &key (exit-live :all) static-flags
                                         extra-readers (verify t) (lazy-exit-p t))
    "Universal block-level Gap 3 flag optimiser (Lazy Flags + Producer-Reader Fusion).
     Integrates:
       1. Semantic extraction from DEFINSN / DEFX86 / descriptors (EXTRACT-BLOCK-SEMANTICS);
       2. Backward per-flag-bit liveness (BLOCK-LIVENESS, src/isel/liveness.lisp);
       3. Single-consumer producer-reader fusion (FUSE-FLAG-PREDICATE, FUSE-CARRY-CHAIN)
          with mandatory SAT verification (PROVE-SAME);
       4. Cost-driven lazy flag deferral (:lazy-res vs :lazy-op vs :eager) for multi-consumer
          and escaping flags, with SAT verification of every deferred materialisation!
     Returns a complete result plist with exact before/after instruction counts,
     flag-materialisation counts, fused pairs, lazy states, lowered host ops, and SAT counts."
    (multiple-value-bind (sems liveness)
        (extract-block-semantics guest-isa steps
                                 :exit-live exit-live
                                 :static-flags static-flags
                                 :extra-readers extra-readers)
      (let* ((n (length sems))
             (vec-sem (coerce sems 'vector))
             (du (trace-flag-consumers sems liveness))
             (consumed-by-fusion (make-array n :initial-element nil))
             (carry-consumed-in (make-array n :initial-element nil))
             (decisions nil)
             (fused-pairs nil)
             (lazy-states nil)
             (lowered-ops nil)
             (baseline-insns 0)
             (liveness-only-insns 0)
             (optimized-insns 0)
             (baseline-flag-mats 0)
             (eliminated-flag-mats 0)
             (sat-proofs 0)
             (sat-proved 0))
        ;; Step 1: Compute baseline (no liveness, no fusion, eager all flags) and
        ;; liveness-only (Gap 11 dead-flag elimination only, still eager for live flags)
        (dotimes (i n)
          (let* ((st (aref vec-sem i))
                 (di (aref du i))
                 (base-alu (getf st :base-insns))
                 (eager-all (step-baseline-flag-cost host st guest-isa))
                 (eager-live (if di (step-live-flag-cost host (getf di :live-flags) guest-isa (getf st :width)) 0))
                 (cons-base (step-consumer-baseline-cost host st))
                 (n-fw (if di (length (getf di :written-flags)) 0)))
            (incf baseline-flag-mats n-fw)
            (incf baseline-insns (+ base-alu eager-all cons-base))
            (incf liveness-only-insns (+ base-alu eager-live cons-base))))

        ;; Step 2: Decide strategy for every instruction in program order
        (dotimes (i n)
          (let* ((st (aref vec-sem i))
                 (di (aref du i))
                 ;; If this step's ALU op was already emitted as the consumer half of a carry chain,
                 ;; its base-alu cost is 0 here, while its OWN outgoing flags still optimise normally!
                 (base-alu (if (aref carry-consumed-in i) 0 (getf st :base-insns))))
            (cond
              ;; Already absorbed as the consumer half of an earlier fused pair
              ((aref consumed-by-fusion i)
               (push (list :index i :op (getf st :op) :strategy :fused-consumer) decisions))

              ;; Non-flag-producing instruction (e.g. STA, MOV, standalone consumer)
              ((null di)
               (let ((c-cost (if (aref carry-consumed-in i) 0 (step-consumer-baseline-cost host st))))
                 (incf optimized-insns (+ base-alu c-cost))
                 (when (> (+ base-alu c-cost) 0)
                   (push (list :index i :op (getf st :op) :host-ops (list (getf st :op))) lowered-ops))
                 (push (list :index i :op (getf st :op) :strategy :passthrough
                             :cost (+ base-alu c-cost))
                       decisions)))

              ;; Producer whose flags are 100% dead (Gap 11 elision)
              ((null (getf di :live-flags))
               (incf eliminated-flag-mats (length (getf di :written-flags)))
               (incf optimized-insns base-alu)
               (when (> base-alu 0)
                 (push (list :index i :op (getf st :op) :host-ops (list (getf st :op))) lowered-ops))
               (push (list :index i :op (getf st :op) :strategy :elide
                           :dead-flags (getf di :dead-flags)
                           :cost base-alu)
                     decisions))

              ;; Producer with live flags: try single-consumer fusion first, else lazy vs eager!
              (t
               (let* ((live-flags (getf di :live-flags))
                      (dead-flags (getf di :dead-flags))
                      (consumers (getf di :consumers))
                      (escapes (getf di :escapes))
                      (single-consumer-p (and (= (length consumers) 1) (null escapes)))
                      (eager-cost (+ base-alu
                                     (step-live-flag-cost host live-flags guest-isa (getf st :width))
                                     (loop for (ci . nil) in consumers
                                           sum (step-consumer-baseline-cost host (aref vec-sem ci)))))
                      (fused nil))
                 ;; Attempt Producer-Reader Fusion when single exclusive consumer exists
                 (when single-consumer-p
                   (let* ((ci (car (first consumers)))
                          (cst (aref vec-sem ci))
                          (ckind (getf cst :consumer-kind)))
                     (cond
                       ((member ckind '(:branch :setcc :cmov))
                        (let ((fp (fuse-flag-predicate st cst :verify verify)))
                          (when fp
                            (when verify
                              (incf sat-proofs)
                              (when (getf fp :proved) (incf sat-proved)))
                            (multiple-value-bind (fcost hops) (select-fused-host-ops host fp)
                              (let* ((is-alu-res (and (producer-has-alu-result-p st)
                                                      (member (getf fp :pred-kind)
                                                              '(:res-eq0 :res-ne0 :res-lt0 :res-ge0 :sum-lt :sum-ge))))
                                     (needs-save (and (producer-has-alu-result-p st)
                                                      (not is-alu-res)
                                                      (getf di :in-place-clobber)
                                                      (not (getf host :has-flags-p))
                                                      (not (getf host :has-cmp-branch-p))))
                                     ;; Where the ALU sets condition codes, it is the compare of a fusion that
                                     ;; counts one; otherwise emit ALU + fused compare/branch
                                     (alu-extra (cond ((not (producer-has-alu-result-p st)) 0)
                                                      ((and (getf host :unified-cc-p)
                                                            (eq (getf fp :fusion-kind) :fused-branch)
                                                            (eql fcost 2))
                                                       0)
                                                      (t base-alu)))
                                     (save-cost (if needs-save 1 0)) ; a register move
                                     (total-fused (and fcost (+ alu-extra fcost save-cost))))
                                (when (and fcost (<= total-fused eager-cost))
                                  (setq fused t)
                                  (setf (aref consumed-by-fusion ci) t)
                                  (incf optimized-insns total-fused)
                                  (incf eliminated-flag-mats (length (getf di :written-flags)))
                                  (push (list :producer i :consumer ci
                                              :producer-op (getf st :op)
                                              :consumer-op (getf cst :op)
                                              :fusion-kind (getf fp :fusion-kind)
                                              :pred-kind (getf fp :pred-kind)
                                              :canonical (getf fp :canonical)
                                              :host-ops hops
                                              :cost total-fused
                                              :proved (getf fp :proved))
                                        fused-pairs)
                                  (push (list :index i :fused-with ci :op (getf st :op)
                                              :host-ops hops)
                                        lowered-ops)
                                  (push (list :index i :op (getf st :op)
                                              :strategy :fuse
                                              :consumer ci
                                              :pred-kind (getf fp :pred-kind)
                                              :host-ops hops
                                              :cost total-fused)
                                        decisions)))))))
                       ((eq ckind :carry-op)
                        (let ((fc (fuse-carry-chain st cst host :verify verify)))
                          (when fc
                            (when verify
                              (incf sat-proofs)
                              (when (getf fc :proved) (incf sat-proved)))
                            (let* ((extra (getf fc :extra-cost))
                                   (elim-p (getf fc :eliminates-producer))
                                   (p-base (if elim-p 0 base-alu))
                                   (c-base (getf cst :base-insns))
                                   (total-fused (+ p-base c-base extra))
                                   (pair-eager (+ eager-cost c-base)))
                              (when (<= total-fused pair-eager)
                                (setq fused t)
                                ;; Mark consumer's carry-in + ALU as emitted, while letting its OWN
                                ;; outgoing flag writes still optimise when the loop reaches ci!
                                (setf (aref carry-consumed-in ci) t)
                                (incf optimized-insns total-fused)
                                (incf eliminated-flag-mats (length (getf di :written-flags)))
                                (push (list :producer i :consumer ci
                                            :producer-op (getf st :op)
                                            :consumer-op (getf cst :op)
                                            :fusion-kind (getf fc :fusion-kind)
                                            :canonical (getf fc :canonical)
                                            :host-ops (getf fc :host-ops)
                                            :derived-chain (getf fc :derived-chain)
                                            :cost total-fused
                                            :proved (getf fc :proved))
                                      fused-pairs)
                                (push (list :index i :fused-with ci :op (getf st :op)
                                            :host-ops (getf fc :host-ops))
                                      lowered-ops)
                                (push (list :index i :op (getf st :op)
                                            :strategy :fuse
                                            :consumer ci
                                            :fusion-kind (getf fc :fusion-kind)
                                            :host-ops (getf fc :host-ops)
                                            :derived-chain (getf fc :derived-chain)
                                            :cost total-fused)
                                      decisions)))))))))

                 ;; If not fused into a single consumer: compare Lazy Flags vs Eager Flags!
                 (unless fused
                   (let* ((res-only-p (and (every #'result-only-flag-p live-flags)
                                           (producer-has-alu-result-p st)))
                          (lazy-mode (if res-only-p :lazy-res :lazy-op))
                          ;; Save cost: 0 for CMP/TEST or :lazy-res; a move where the operand is overwritten
                          (save-cost (if (and (not res-only-p) (getf di :in-place-clobber)) 1 0))
                          ;; On-demand materialisation cost for each consumer reading this producer's flags
                          (cons-lazy-info nil)
                          (cons-lazy-cost 0)
                          (made nil)    ; the flags a consumer without a fusion had computed
                          (hw-cc-modes nil))
                     (dolist (c-entry consumers)
                       (let* ((ci (car c-entry))
                              (cst (aref vec-sem ci))
                              (ckind (getf cst :consumer-kind))
                              (fp (and (member ckind '(:branch :setcc :cmov))
                                       (fuse-flag-predicate st cst :verify verify)))
                              (ops (and fp (multiple-value-list (select-fused-host-ops host fp)))))
                         (cond
                           ((first ops)
                            (when verify
                              (incf sat-proofs)
                              (when (getf fp :proved) (incf sat-proved)))
                            (destructuring-bind (fcost hops) ops
                              ;; On hosts with a hardware CC register, a subsequent branch reuses the CC
                              ;; if the host uses one unified compare OR the comparison signedness matches!
                              (multiple-value-bind (cmp-mode held) (host-cc-reuse host (getf fp :pred-kind) hw-cc-modes)
                                (let ((this-cost
                                        (if (and held (eq ckind :branch))
                                            1 ; the branch alone
                                            (progn
                                              (pushnew cmp-mode hw-cc-modes)
                                              fcost))))
                                 (incf cons-lazy-cost this-cost)
                                 (push (list :consumer ci :op (getf cst :op)
                                             :pred-kind (getf fp :pred-kind)
                                             :host-ops hops :cost this-cost
                                             :proved (getf fp :proved))
                                       cons-lazy-info)))))
                           ;; no fusion, or none this host has: the flags it reads are computed for it, once, and read
                           (t
                            (let* ((need (set-diff-eq (cdr c-entry) made))
                                   (cc (+ (step-live-flag-cost host need guest-isa (getf st :width))
                                          (step-consumer-baseline-cost host cst))))
                              (setq made (append need made))
                              (incf cons-lazy-cost cc)
                              (push (list :consumer ci :op (getf cst :op) :cost cc) cons-lazy-info))))))
                     ;; Exit cost if flags escape the block: the stored result, or the operation and its operands,
                     ;; where every one of them has a formula that is proved; else they are computed there
                     (let* ((exit-eager-cost (if escapes (step-live-flag-cost host escapes guest-isa (getf st :width)) 0))
                            (exit-lazy-cost (min exit-eager-cost (if res-only-p 1 3)))
                            (own-cost (+ base-alu save-cost cons-lazy-cost))
                            (defer (and lazy-exit-p escapes
                                        (< (+ own-cost exit-lazy-cost) eager-cost)
                                        (every (lambda (f) (lazy-flag-formula (step-lazy-state st) f t)) escapes)))
                            (eager-only-self (+ base-alu (step-live-flag-cost host live-flags guest-isa (getf st :width)))))
                       (when (and verify defer)
                         (dolist (ef escapes)
                           (incf sat-proofs)
                           (if (prove-lazy-flag-formula st (intern (symbol-name (flag-atom-name ef)) :keyword))
                               (incf sat-proved)
                               (setq defer nil))))
                       (unless defer (setq exit-lazy-cost exit-eager-cost))
                       (let ((lazy-total (+ own-cost exit-lazy-cost)))
                         (if (< lazy-total eager-cost)
                             ;; Choose Lazy Flag deferral!
                             (progn
                               (incf optimized-insns lazy-total)
                               (dolist (c-entry consumers)
                                 (let ((cst (aref vec-sem (car c-entry))))
                                   (if (member (getf cst :consumer-kind) '(:branch :setcc :cmov))
                                       (setf (aref consumed-by-fusion (car c-entry)) t)
                                       ;; an ADC: its sum is counted here, its own flags at its turn
                                       (progn (setf (aref carry-consumed-in (car c-entry)) t)
                                              (incf optimized-insns (getf cst :base-insns))))))
                               ;; Count flag materialisations avoided: dead flags + deferred/fused bits
                               (let ((saved-bits (+ (length dead-flags)
                                                    (if (and escapes (not defer))
                                                        (- (length live-flags) (length escapes))
                                                        (length live-flags)))))
                                 (incf eliminated-flag-mats saved-bits))
                               (push (list :producer i :op (getf st :op)
                                           :mode lazy-mode
                                           :live-flags live-flags
                                           :escapes escapes
                                           :queries (nreverse cons-lazy-info)
                                           :save-cost save-cost
                                           :exit-cost exit-lazy-cost
                                           :cost lazy-total
                                           :eager-cost eager-cost)
                                     lazy-states)
                               (push (list :index i :op (getf st :op)
                                           :strategy lazy-mode
                                           :cost lazy-total)
                                     lowered-ops)
                               (push (list :index i :op (getf st :op)
                                           :strategy lazy-mode
                                           :live-flags live-flags
                                           :escapes escapes
                                           :cost lazy-total
                                           :eager-cost eager-cost)
                                     decisions))
                             ;; Choose Eager (cheaper on this host, e.g. x86-64 -> x86-64!)
                             (progn
                               (incf optimized-insns eager-only-self)
                               (incf eliminated-flag-mats (length dead-flags))
                               (push (list :index i :op (getf st :op)
                                           :host-ops (list (getf st :op)))
                                     lowered-ops)
                               (push (list :index i :op (getf st :op)
                                           :strategy :eager
                                           :live-flags live-flags
                                           :cost eager-only-self)
                                     decisions))))))))))))

        (list :guest-isa guest-isa
              :host (getf host :name)
              :steps n
              :liveness liveness
              :decisions (nreverse decisions)
              :fused-pairs (nreverse fused-pairs)
              :lazy-states (nreverse lazy-states)
              :lowered-ops (nreverse lowered-ops)
              :baseline-insns baseline-insns
              :liveness-only-insns liveness-only-insns
              :optimized-insns optimized-insns
              :baseline-flag-mats baseline-flag-mats
              :eliminated-flag-mats eliminated-flag-mats
              :sat-proofs sat-proofs
              :sat-proved sat-proved
              :undecided (loop for st in sems when (getf st :undecided)
                               collect (cons (getf st :op) (getf st :undecided)))))))

  (defun flagfuse-report (title res)
    "Format a deterministic summary of OPTIMIZE-BLOCK-FLAGS result RES."
    (let* ((base (getf res :baseline-insns))
           (live (getf res :liveness-only-insns))
           (opt (getf res :optimized-insns))
           (pct (if (> base 0) (floor (* 100 (- base opt)) base) 0))
           (fm-base (getf res :baseline-flag-mats))
           (fm-elim (getf res :eliminated-flag-mats))
           (fm-pct (if (> fm-base 0) (floor (* 100 fm-elim) fm-base) 0)))
      (format t "~A [~(~A~)]: insns ~D -> ~D (live-only ~D, -~D%) | flag-mats ~D -> ~D (-~D%) | fused=~D lazy=~D | SAT ~D/~D~@[ | undecided kinds ~(~S~)~]~%"
              title (getf res :host)
              base opt live pct
              fm-base (- fm-base fm-elim) fm-pct
              (length (getf res :fused-pairs))
              (length (getf res :lazy-states))
              (getf res :sat-proved) (getf res :sat-proofs) (getf res :undecided)))))
