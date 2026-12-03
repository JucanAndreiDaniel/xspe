;; The e-graph (src/isel/egraph.lisp, ppcx86e.lisp): every axiom proved by
;; SAT, saturation joining the spellings the axioms connect, and PPU plans
;; tiled over e-graph classes against the tree cover's, each new or cheaper
;; one proved against the PPU semantics.
(in-package :isel)

;; 1. Every axiom (DEFAXIOM, and the DEFREWRITEs of tile.lisp, which the
;;    saturation applies as axioms) is proved for every value of its
;;    operands: each operand any 72-bit signed integer, wider than every width
;;    an instance names; its width parameters (the first operand of wrap,
;;    sext, carry-out) at 8, 16, 32 and 64, its shift counts (the second of
;;    ash) at 0, 1, 7 and 63, where its condition allows them. An axiom that
;;    holds only for operands of its own width (unsigned, as a rewrite of
;;    carry-out reads them) is proved there, and says so. An operand that
;;    the axiom uses as a test (b2i's, not's) is a test of a 72-bit operand.
(defparameter *axiom-widths* '(8 16 32 64))
(defparameter *axiom-shifts* '(0 1 7 63))

(defun axiom-params (vars forms)
  "((var . :width) or (var . :shift) ...): the VARS that FORMS use as a width or a shift count"
  (let ((out nil))
    (labels ((walk (y)
               (when (and (consp y) (not (eq (car y) 'quote)))
                 (let ((n (and (symbolp (car y)) (symbol-name (car y)))))
                   (cond ((and (member n '("WRAP" "SEXT" "CARRY-OUT" "ADD-OVERFLOW" "SUB-OVERFLOW") :test #'equal) (member (second y) vars))
                          (pushnew (cons (second y) :width) out :test #'equal))
                         ((and (eq (car y) 'ash) (member (third y) vars))
                          (pushnew (cons (third y) :shift) out :test #'equal))))
                 (mapc #'walk (cdr y)))))
      (mapc #'walk forms))
    (nreverse out)))

(defun axiom-instances (vars params when)
  "every assignment (an alist) of PARAMS from their sets that WHEN allows"
  (let ((out (list nil)))
    (dolist (p params)
      (setq out (loop for a in out
                      nconc (loop for v in (if (eq (cdr p) :width) *axiom-widths* *axiom-shifts*)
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

(defun prove-axiom-instance (vars lhs rhs inst own)
  "the status of LHS = RHS under INST, every other var an operand: a 72-bit
   signed integer, or (OWN) an unsigned value of the instance's first width;
   a var used as a test, a test of such an operand (that it is not 0)"
  (let* ((ops (remove-if (lambda (v) (assoc v inst)) vars))
         (tests (axiom-tests vars (list lhs rhs)))
         (w (cdr (first inst)))
         (alist (append inst (mapcar (lambda (v)
                                       (let ((x (if own `(wrap ,w ,v) `(sext 72 ,v))))
                                         (cons v (if (member v tests) `(/= ,x 0) x))))
                                     ops))))
    (prove-same (sublis alist lhs) (sublis alist rhs) :fields (mapcar (lambda (v) (cons v 72)) ops))))

(defun prove-axiom (ax)
  "-> (:proved n), (:proved-own n status) (STATUS: what the wide operands
   gave), or (status instance) for axiom AX, (name vars lhs rhs when)"
  (destructuring-bind (name vars lhs rhs when) ax
    (declare (ignore name))
    (let ((insts (axiom-instances vars (axiom-params vars (list lhs rhs)) when)))
      (flet ((all (own)
               (dolist (i insts nil)
                 (let ((r (prove-axiom-instance vars lhs rhs i own)))
                   (unless (eq (car r) :proved) (return (list (car r) i)))))))
        (let ((bad (all nil)))
          (cond ((null insts) (list :no-instance nil))
                ((null bad) (list :proved (length insts)))
                ((and (axiom-params vars (list lhs rhs)) (null (all t))) (list :proved-own (length insts) (car bad)))
                (t bad)))))))

;; a product of wide operands the solver cannot settle soon stays unknown:
;; the budget only bounds how long that takes
(let ((*print-pretty* nil) (n 0) (bad 0) (*prove-budget* 20000))
  (dolist (ax (append *axioms* (rewrite-axioms)))
    (let ((r (prove-axiom ax)))
      (incf n)
      (case (car r)
        (:proved (format t "~(~A~): proved, ~D instances~%" (first ax) (second r)))
        (:proved-own (format t "~(~A~): proved for operands of its width, ~D instances (wider operands: ~(~A~))~%"
                             (first ax) (second r) (third r)))
        (t (incf bad) (format t "~(~A~): ~(~A~) at ~S~%" (first ax) (first r) (second r))))))
  (format t "axioms: ~D, ~D not proved~%" n bad)
  ;; the check refutes a false one
  (format t "a false axiom, (a | b) & m = a | (b & m): ~(~A~)~%"
          (car (prove-axiom '(wrong (a b m) (logand (logior a b) m) (logior a (logand b m)) nil))))
  ;; and one whose operand is a test
  (format t "a false axiom on a test, b2i (b2i t = 1) = b2i (not t): ~(~A~)~%"
          (car (prove-axiom '(wrong (tt) (b2i (= (b2i tt) 1)) (b2i (not tt)) nil)))))

;; 2. Saturation joins what the axioms connect: subf's ~a + b + 1 and b - a
;;    end in one class. rlwinm's write, which did not saturate in minutes
;;    before the op index and the deferred rebuild, saturates within the PPU
;;    search's limits (*PPU-EG-ROUNDS*, *PPU-EG-LIMIT*); its time is printed
;;    with KIT_PROVE_TIMES set.
(let* ((g (eg-new)) (x (eg-add g '(wrap 64 (+ (lognot (:reg a)) (:reg b) 1)))) (y (eg-add g '(wrap 64 (- (:reg b) (:reg a))))))
  (format t "~~a + b + 1 and b - a: ~:[apart~;one class~] before saturation, " (= (eg-find g x) (eg-find g y)))
  (let ((rounds (eg-saturate g)))
    (format t "~:[apart~;one class~] after ~D rounds~%" (= (eg-find g x) (eg-find g y)) rounds)))

(x86-tiles)
(let* ((insn (find-insn 'isa.ppc::ppu 'isa.ppc::rlwinm)) (*field-widths* (ppu-field-widths insn)))
  (with-ppu-x86
    (let* ((e (cdr (first (ppu-effects insn (guest-assumptions insn)))))
           (g (eg-new :fields *field-widths*))
           (root (eg-add g (static-split (simp `(wrap 64 ,e))))))
      (multiple-value-bind (rounds us) (timed (eg-saturate g :rounds *eg-rounds* :limit *eg-limit*))
        (format t "rlwinm's write: ~D rounds, ~D classes, ~D nodes~@[, ~D ms~]~%"
                rounds (first (eg-stats g)) (second (eg-stats g)) (and (%getenv-safe "KIT_PROVE_TIMES") (round us 1000))))
      (eg-seed g :i64)
      (multiple-value-bind (cost plan) (eg-cover g root :i64 (make-hash-table :test 'equal))
        (let ((*print-pretty* nil))
          (format t "rlwinm tiled over its classes: cost ~D, forms~{ ~(~A~)~}~%"
                  cost (remove-duplicates (plan-ops plan) :test #'equal)))))))

;; 3. The PPU search with every write tiled over its e-graph, against the
;;    tree cover's plans (ppcx86e.lisp): the same plans at equal cost, the
;;    cheaper ones (each proved against the PPU semantics), the dearer and
;;    the lost (what the axioms and the seeding do not reach yet)
(print-ppu-eg-compare '(isa.ppc::subf isa.ppc::andc isa.ppc::addic isa.ppc::rlwinm isa.ppc::rldicl isa.ppc::extsb))
