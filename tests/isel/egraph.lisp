;; The e-graph (src/isel/egraph.lisp, ppcx86e.lisp): every axiom proved by
;; SAT, saturation joining the spellings the axioms connect, and PPU plans
;; tiled over e-graph classes against the tree cover's, each new or cheaper
;; one proved against the PPU semantics.
(in-package :isel)

;; 1. Every axiom (DEFAXIOM, and the DEFREWRITEs of tile.lisp, which the
;;    saturation applies as axioms) is proved for every value of its
;;    operands: each operand any 72-bit signed integer, wider than every width
;;    an instance names; its width parameters (the first operand of wrap,
;;    sext, carry-out, borrow-out, rotl, rotr, bswap, the size of a bit field) at 8, 16,
;;    32 and 64, its places and rotate counts (the place of a bit field, the
;;    count of rotl and rotr) at 0, 1, 7 and 63, its shift counts (the second
;;    of ash) at those and at -1, -7, -15, -31 and -63 (a right shift by 1 and
;;    by one less than each width), where its condition allows them. A
;;    variable that is a parameter in two places (a width that is also a shift
;;    count, (ash 1 w)) takes the kind of its first. An axiom that
;;    holds only for operands of its own width (unsigned, as a rewrite of
;;    carry-out reads them) is proved there, says so, and counts as not
;;    proved: the cover and the saturation apply it to wider operands too
;;    (x86's AF, (carry-out 4 dest src) of 64 bits). A DEFREWRITE that says
;;    so (:widths) is proved for operands of those widths, which the cover
;;    and the saturation check before they apply it. An operand that
;;    the axiom uses as a test (b2i's, not's) is a test of a 72-bit operand.
(defparameter *axiom-widths* '(8 16 32 64))
(defparameter *axiom-shifts* '(0 1 7 63))
(defparameter *axiom-counts* '(0 1 7 63 -1 -7 -15 -31 -63))

(defun axiom-params (vars forms)
  "((var . :width), (var . :shift) or (var . :count) ...): the VARS that FORMS use as a width, a
   place or rotate count, or a shift count, each var once (the kind of its first use)"
  (let ((out nil))
    (labels ((param (v kind)
               (when (and (member v vars) (not (assoc v out)))
                 (push (cons v kind) out)))
             (walk (y)
               (when (and (consp y) (not (eq (car y) 'quote)))
                 (let ((n (and (symbolp (car y)) (symbol-name (car y)))))
                   (cond ((member n '("WRAP" "SEXT" "CARRY-OUT" "BORROW-OUT" "ADD-OVERFLOW" "SUB-OVERFLOW" "BSWAP")
                                  :test #'equal)
                          (param (second y) :width))
                         ;; a rotate's width, and its count, taken modulo the width
                         ((member n '("ROTL" "ROTR") :test #'equal)
                          (param (second y) :width)
                          (param (fourth y) :shift))
                         ((eq (car y) 'ash) (param (third y) :count))
                         ;; a bit field's place is a count, its size a width
                         ((equal n "BIT-FIELD")
                          (param (third y) :shift)
                          (param (fourth y) :width))))
                 (mapc #'walk (cdr y)))))
      (mapc #'walk forms))
    (nreverse out)))

(defun axiom-instances (vars params when)
  "every assignment (an alist) of PARAMS from their sets that WHEN allows"
  (let ((out (list nil)))
    (dolist (p params)
      (setq out (loop for a in out
                      nconc (loop for v in (ecase (cdr p) (:width *axiom-widths*) (:shift *axiom-shifts*) (:count *axiom-counts*))
                                  collect (append a (list (cons (car p) v)))))))
    (remove-if-not (lambda (a) (or (null when) (apply when (mapcar (lambda (v) (cdr (assoc v a))) vars))))
                   out)))

(defun axiom-tests (vars forms)
  "the VARS that FORMS use as a test (the operand of b2i or not), not a value"
  (let ((out nil))
    (labels ((walk (y)
               (when (and (consp y) (not (eq (car y) 'quote)))
                 (when (and (member (car y) '(b2i not)) (member (second y) vars))
                   (pushnew (second y) out))
                 (mapc #'walk (cdr y)))))
      (mapc #'walk forms))
    out))

(defun prove-axiom-instance (vars lhs rhs inst own &optional widths)
  "the status of LHS = RHS under INST, every other var an operand: a 72-bit
   signed integer, or (OWN) an unsigned value of the instance's first width,
   or (WIDTHS, a DEFREWRITE's :widths ((var w) ...)) an unsigned value of its
   w bits; a var used as a test, a test of such an operand (that it is not 0)"
  (let* ((ops (remove-if (lambda (v) (assoc v inst)) vars))
         (tests (axiom-tests vars (list lhs rhs)))
         (w (cdr (first inst)))
         (alist (append inst (mapcar (lambda (v)
                                       (let* ((g (assoc v widths))
                                              (gw (and g (if (integerp (second g)) (second g) (cdr (assoc (second g) inst)))))
                                              (x (cond (own `(wrap ,w ,v)) (gw `(wrap ,gw ,v)) (t `(sext 72 ,v)))))
                                         (cons v (if (member v tests) `(/= ,x 0) x))))
                                     ops))))
    (prove-same (sublis alist lhs) (sublis alist rhs) :fields (mapcar (lambda (v) (cons v 72)) ops))))

(defun prove-axiom (ax)
  "-> (:proved n), (:proved-widths n status) (a DEFREWRITE with :widths, proved
   for operands of them; STATUS: what wider operands gave), (:proved-own n
   status) (STATUS: what the wide operands gave), or (status instance) for
   axiom AX, (name vars lhs rhs when)"
  (destructuring-bind (name vars lhs rhs when) ax
    (declare (ignore name))
    (let ((insts (axiom-instances vars (axiom-params vars (list lhs rhs)) when))
          (widths (rewrite-axiom-widths ax)))
      (flet ((all (own &optional widths)
               (dolist (i insts nil)
                 (let ((r (prove-axiom-instance vars lhs rhs i own widths)))
                   (unless (eq (car r) :proved) (return (list (car r) i)))))))
        (let ((bad (all nil widths)))
          (cond ((null insts) (list :no-instance nil))
                ((and widths (null bad))
                 (let ((wide (all nil))) (if wide (list :proved-widths (length insts) (car wide)) (list :proved (length insts)))))
                (widths bad)
                ((null bad) (list :proved (length insts)))
                ((and (axiom-params vars (list lhs rhs)) (null (all t))) (list :proved-own (length insts) (car bad)))
                (t bad)))))))

;; under the prover's own budget (*PROVE-BUDGET*), as the plans are proved: a - b - c = a - (b + c) is two chains of
;; adders over 72 bits, and stays unknown with 20,000 conflicts
(let ((*print-pretty* nil) (n 0) (bad 0))
  (dolist (ax (append *axioms* (rewrite-axioms)))
    (let ((r (prove-axiom ax)))
      (incf n)
      (case (car r)
        (:proved (format t "~(~A~): proved, ~D instances~%" (first ax) (second r)))
        ;; a rewrite that says the widths its identity needs: the cover and the saturation apply it
        ;; only where the operands' widths prove them
        (:proved-widths (format t "~(~A~): proved for operands of its :widths ~(~S~), ~D instances (wider operands: ~(~A~))~%"
                                (first ax) (rewrite-axiom-widths ax) (second r) (third r)))
        ;; the cover and the saturation apply an axiom to operands of any width: one that holds only
        ;; for operands of its width makes wrong plans (tile.lisp's carry-out-compare did, x86's AF)
        (:proved-own (incf bad)
                     (format t "~(~A~): proved for operands of its width only, ~D instances (wider operands: ~(~A~))~%"
                             (first ax) (second r) (third r)))
        (t (incf bad) (format t "~(~A~): ~(~A~) at ~S~%" (first ax) (first r) (second r))))))
  (format t "axioms: ~D, ~D not proved~%" n bad)
  ;; the check refutes a false one
  (format t "a false axiom, (a | b) & m = a | (b & m): ~(~A~)~%"
          (car (prove-axiom '(wrong (a b m) (logand (logior a b) m) (logior a (logand b m)) nil))))
  ;; and one whose operand is a test
  (format t "a false axiom on a test, b2i (b2i t = 1) = b2i (not t): ~(~A~)~%"
          (car (prove-axiom '(wrong (tt) (b2i (= (b2i tt) 1)) (b2i (not tt)) nil))))
  ;; and one off by a bit at its right shifts (the counts below 0)
  (format t "a false axiom, sext n (x >> k) = sext (n + k - 1) x >> k: ~(~A~)~%"
          (car (prove-axiom (list 'wrong '(n x k) '(sext n (ash x k)) '(ash (sext (- n k 1) x) k)
                                  (lambda (n x k) (declare (ignore x)) (and n k (< k 0))))))))

;; Check the low product against the independent restoring remainder for
;; every signed five-bit pair, including zero divisors and the minimum / -1.
(unless (eq :unsat
            (with-prover ('((a . 5) (b . 5)) 64 nil *prove-isa*)
              (let* ((expr '(rem (sext 5 a) (sext 5 b)))
                     (full (blast expr nil nil)) (low (blast expr nil 4)))
                (aig-sat (logxor 1 (bv-eq (bv-low full 4) (bv-low low 4))) 20000))))
  (error "REM: low product differs from restoring division"))

;; 2. Saturation joins what the axioms connect: subf's ~a + b + 1 and b - a
;;    end in one class. rlwinm's write, which did not saturate in minutes
;;    before the op index and the deferred rebuild, saturates within the PPU
;;    search's limits (*PPU-EG-ROUNDS*, *PPU-EG-LIMIT*); its time is printed
;;    with ctil's --set prove-times=1.
(let* ((g (eg-new)) (x (eg-add g '(wrap 64 (+ (lognot (:reg a)) (:reg b) 1)))) (y (eg-add g '(wrap 64 (- (:reg b) (:reg a))))))
  (format t "~~a + b + 1 and b - a: ~:[apart~;one class~] before saturation, " (= (eg-find g x) (eg-find g y)))
  (let ((rounds (eg-saturate g)))
    (format t "~:[apart~;one class~] after ~D rounds~%" (= (eg-find g x) (eg-find g y)) rounds)))

;; 3. A rewrite's :widths in the saturation: carry-out-compare joins (carry-out 4 a b) with the compare
;;    against a where a is known to fit 4 bits, and not where a is a 64-bit register of unknown value
(flet ((joined (a)
         (let* ((g (eg-new)) (x (eg-add g `(carry-out 4 ,a (:reg b))))
                (y (eg-add g `(b2i (< (wrap 4 (+ ,a (:reg b))) ,a)))))
           (eg-saturate g :rounds 2)
           (= (eg-find g x) (eg-find g y)))))
  (format t "carry-out-compare in the e-graph: a register ~:[apart~;joined~], a 4-bit value ~:[apart~;joined~]~%"
          (joined '(:reg a)) (joined '(wrap 4 (:reg a)))))

;; 3b. The macro rewrites join a form written as several operations with its other
;;     spelling: each pair in one class after saturation, and a near miss (a rotate's
;;     shifts that do not add up to its width, the select of the other operand) apart
(dolist (pair '(((bswap 16 (:reg a)) (ash (bswap 64 (:reg a)) -48))
                ((logior (ash (wrap 8 (:reg a)) 8) (wrap 8 (ash (:reg a) -8))) (ash (bswap 32 (:reg a)) -16))
                ((sext 16 (bswap 16 (:reg a))) (ash (sext 64 (bswap 64 (:reg a))) -48))
                ((wrap 32 (logior (ash (:reg a) 8) (ash (wrap 32 (:reg a)) -24))) (rotl 32 (:reg a) 8))
                ((wrap 32 (logior (ash (:reg a) 8) (ash (wrap 32 (:reg a)) -23))) (rotl 32 (:reg a) 8))
                ((max (:reg a) (:reg b)) (if (> (:reg a) (:reg b)) (:reg a) (:reg b)))
                ((if (< (:reg a) (:reg b)) (:reg a) (:reg b)) (min (:reg a) (:reg b)))
                ((if (< (:reg a) (:reg b)) (:reg b) (:reg a)) (min (:reg a) (:reg b)))
                ((abs (:reg a)) (if (< (:reg a) 0) (- (:reg a)) (:reg a)))
                ((logior (ash (b2i (< (:reg a) (:reg b))) 3) (ash (b2i (> (:reg a) (:reg b))) 2)
                         (ash (b2i (not (if (< (:reg a) (:reg b)) (< (:reg a) (:reg b)) (> (:reg a) (:reg b))))) 1)
                         (:reg so))
                 (logior (+ 2 (* 2 (b2i (> (:reg a) (:reg b)))) (* 6 (b2i (< (:reg a) (:reg b))))) (:reg so)))))
  (let* ((g (eg-new)) (x (eg-add g (first pair))) (y (eg-add g (second pair))) (*print-pretty* nil))
    (eg-saturate g)
    (format t "~(~S~) and ~(~S~): ~:[apart~;one class~]~%" (first pair) (second pair) (= (eg-find g x) (eg-find g y)))))

(x86-tiles)
(let* ((insn (find-insn 'isa.ppc::ppu 'isa.ppc::rlwinm)) (*field-widths* (ppu-field-widths insn)))
  (with-isel-host ((isel-host :x86))
    (let* ((*static-p* #'static-p)
           (*uwidth-leaf* (guest-uwidth-leaf-for 'isa.ppc::ppu))
           (*pure-fns* (guest-readers 'isa.ppc::ppu))
           (*prove-isa* 'isa.ppc::ppu)
           (e (cdr (first (guest-effects 'isa.ppc::ppu insn (guest-assumptions insn) :host (isel-host :x86)))))
           (g (eg-new :fields *field-widths*))
           (root (eg-add g (static-split (simp `(wrap 64 ,e))))))
      (multiple-value-bind (rounds us) (timed (eg-saturate g :rounds *eg-rounds* :limit *eg-limit*))
        (format t "rlwinm's write: ~D rounds, ~D classes, ~D nodes~@[, ~D ms~]~%"
                rounds (first (eg-stats g)) (second (eg-stats g)) (and (%setting-safe "prove-times") (round us 1000))))
      (eg-seed g :i64)
      (multiple-value-bind (cost plan) (eg-cover g root :i64 (make-hash-table :test 'equal))
        (let ((*print-pretty* nil))
          (format t "rlwinm tiled over its classes: cost ~D, forms~{ ~(~A~)~}~%"
                  cost (remove-duplicates (plan-ops plan) :test #'equal)))))))

;; 4. The PPU search with every write tiled over its e-graph, against the
;;    tree cover's plans: the same plans at equal cost, the
;;    cheaper ones (each proved against the PPU semantics), the dearer and
;;    the lost (what the axioms and the seeding do not reach yet). lha's sign-extended,
;;    byte-swapped halfword is the 64-bit swap shifted down arithmetically (the macro
;;    rewrites BSWAP-AS-64 and SEXT-OF-SHIFT-DOWN), one operation fewer than the tree
;;    cover's; cmp's CR field and a record form's (rlwinm.) are a sum of two flags
;;    (THREE-WAY-COMPARE-FIELD)
(let* ((names '(isa.ppc::subf isa.ppc::andc isa.ppc::addic isa.ppc::rlwinm isa.ppc::rldicl isa.ppc::extsb
                isa.ppc::lha isa.ppc::cmp))
       (tree (auto-pair-search 'isa.ppc::ppu :x86 :names names :strategy :cover))
       (same 0) (better nil) (worse nil) (new nil) (lost nil) (*print-pretty* nil))
  (x86-tiles)
  (multiple-value-bind (eg us) (timed (auto-pair-search 'isa.ppc::ppu :x86 :names names :strategy :egraph))
    (dolist (x eg)
      (let ((old (cdr (assoc (car x) tree))))
        (dolist (v (cdr x))
          (let ((o (find (fourth v) old :key #'fourth :test #'equal)))
            (cond ((null o) (push (list (car x) v) new))
                  ((= (first v) (first o)) (incf same))
                  ((< (first v) (first o)) (push (list (car x) v (first o)) better))
                  (t (push (list (car x) v (first o)) worse)))))
        (dolist (o old)
          (unless (find (fourth o) (cdr x) :key #'fourth :test #'equal)
            (push (list (car x) o) lost)))))
    (flet ((proof (name v)
             (let ((*trap-guests* (adjoin 'isa.ppc::ppu *trap-guests*)))
               (car (prove-guest-variant 'isa.ppc::ppu (isel-host :x86) name v)))))
      (dolist (b (reverse better))
        (format t "cheaper: ~(~A~) ~D < ~D, ~(~A~)~%" (first b) (first (second b)) (third b) (proof (first b) (second b))))
      (dolist (b (reverse new))
        (format t "new: ~(~A~) [~D] ~(~A~)~%" (first b) (first (second b)) (proof (first b) (second b)))
        (dolist (w (third (second b)))
          (format t "  ~S:~{ ~S~}~%" (car w) (or (plan-ssa (cdr w)) (list (cdr w))))))
      (dolist (b (reverse worse))
        (format t "dearer: ~(~A~) ~D > ~D~%" (first b) (first (second b)) (third b)))
      (dolist (b (reverse lost))
        (format t "lost: ~(~A~) [~D]~%" (first b) (first (second b)))))
    (format t "ppu e-graph tiling: ~D variants as cheap as the tree cover's, ~D cheaper, ~D new, ~D dearer, ~D lost~@[, ~D ms~]~%"
            same (length better) (length new) (length worse) (length lost)
            (and (%setting-safe "prove-times") (round us 1000)))))

;; The pinned vector WRAP group exceeded both pattern arrays as separate
;; trees. Exercise it even when the scalar comparisons above do not need it.
(with-isel-host ((isel-host :x86))
  (let ((*static-p* #'static-p)
        (*uwidth-leaf* (guest-uwidth-leaf-for 'isa.ppc::ppu))
        (*pure-fns* (guest-readers 'isa.ppc::ppu))
        (*prove-isa* 'isa.ppc::ppu)
        (g (eg-new)))
    (eg-tile-hits g (eg-add g '(wrap 128 (:reg a))) 'wrap :v128)))
