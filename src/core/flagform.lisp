;;;; flagform.lisp - a flag and a predicate of two operands, each said as expressions of the core vocabulary.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The formulas of a status flag, the predicates that a reader of flags can ask of an operation's operands and
;;;; result, and the equal spellings of one predicate. Each is true on any guest and host: a selection proves a
;;;; candidate and prices a spelling (isel's flag fusion).

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defun flag-formulas (flag w)
    "spellings of FLAG of W-bit (:reg r), the sum of (:reg a) and (:reg b): what materialising it costs a host"
    (let* ((r '(:reg r)) (a '(:reg a)) (b '(:reg b))
           (m (1- (ash 1 w)))
           (n (symbol-name flag)))
      (flet ((is (&rest names) (member n names :test #'string=)))
        (cond ((is "ZF" "Z") (list `(b2i (= ,r 0))))
              ((is "SF" "N") (list `(bit-at ,r ,(1- w))))
              ((is "CF" "C") (list `(b2i (< ,r ,a))
                                   `(bit-at (logior (logand ,a ,b) (logand (logior ,a ,b) (logxor ,r ,m))) ,(1- w))))
              ((is "OF" "V") (list `(bit-at (logand (logxor ,a ,r) (logxor ,b ,r)) ,(1- w))))
              ((is "AF") (list `(bit-at (logxor ,a ,b ,r) 4)))
              ((is "PF") (let* ((q `(logxor (wrap 8 ,r) (ash (wrap 8 ,r) -4)))
                                (p `(logxor ,q (ash ,q -2)))
                                (bit `(logand (logxor ,p (ash ,p -1)) 1)))
                           (list `(logxor ,bit 1) `(b2i (= ,bit 0))
                                 ;; the parity of a nibble, a bit of #x9669 for an even one
                                 `(logand (ash #x9669 (- (logand ,q 15))) 1))))
              (t (error "flagfuse: no formula for flag ~A" flag))))))

  (defun predicate-spellings (pred w gpr)
    "(b2i PRED) of W-bit operands, and, where registers of GPR bits are wider, an unsigned order as the borrow of
     their difference and a signed one as the order of the operands shifted to the register's top"
    (let ((b `(b2i ,pred)))
      (cond ((or (>= w gpr) (not (member (car pred) '(< >= <= >)))) (list b))
            ((some (lambda (x) (and (consp x) (eq (car x) 'sext))) (cdr pred))
             (list b `(b2i (,(car pred)
                            ,@(mapcar (lambda (x)
                                        (if (and (consp x) (eq (car x) 'sext))
                                            `(sext ,gpr (wrap ,gpr (ash ,(third x) ,(- gpr w))))
                                            x))
                                      (cdr pred))))))
            ((member (car pred) '(< >=))
             (let ((bit `(bit-at (wrap ,(1+ w) (- ,(second pred) ,(third pred))) ,w)))
               (list b (if (eq (car pred) '<) bit `(logxor 1 ,bit)))))
            (t (list b)))))

  (defun normalize-bool-expr (expr)
    "Normalize a boolean predicate expression into (b2i pred) for SAT equivalence."
    (cond ((and (consp expr) (eq (car expr) 'b2i)) expr)
          ((and (consp expr) (eq (car expr) 'if) (= (length expr) 4)
                (eql (third expr) 1) (eql (fourth expr) 0))
           `(b2i ,(second expr)))
          (t `(b2i ,expr))))

  (defun flag-fusion-candidates (w lhs rhs &optional res)
    "Universal ordered list of (kind . canonical-predicate-expr) candidates at width W
     over producer operands LHS, RHS and optional result RES. Ordered simplest-first
     so the SAT-verified matcher always selects the cleanest canonical form."
    (let* ((ua (and lhs `(wrap ,w ,lhs)))
           (ub (and rhs `(wrap ,w ,rhs)))
           (sa (and ua `(sext ,w ,ua)))
           (sb (and ub `(sext ,w ,ub)))
           (ur (and res `(wrap ,w ,res)))
           (sr (and ur `(sext ,w ,ur)))
           (same-op (and lhs rhs (equal lhs rhs)))
           (out nil))
      (flet ((add (kind pred) (push (cons kind pred) out)))
        ;; 1. Simplest zero/sign tests on result or self-operand (e.g. TEST a,a; JZ -> (= a 0))
        (when ur
          (add :res-eq0 `(= ,ur 0))
          (add :res-ne0 `(/= ,ur 0))
          (add :res-lt0 `(< ,sr 0))
          (add :res-ge0 `(>= ,sr 0)))
        (when (and ua (or same-op (null ub)))
          (add :self-eq0 `(= ,ua 0))
          (add :self-ne0 `(/= ,ua 0))
          (add :self-lt0 `(< ,sa 0))
          (add :self-ge0 `(>= ,sa 0)))
        ;; 2. Direct binary equality and signed/unsigned comparisons
        (when (and ua ub (not same-op))
          (add :eq `(= ,ua ,ub))
          (add :ne `(/= ,ua ,ub))
          (add :slt `(< ,sa ,sb))
          (add :sge `(>= ,sa ,sb))
          (add :sle `(<= ,sa ,sb))
          (add :sgt `(> ,sa ,sb))
          (add :ult `(< ,ua ,ub))
          (add :uge `(>= ,ua ,ub))
          (add :ule `(<= ,ua ,ub))
          (add :ugt `(> ,ua ,ub))
          ;; 3. Bitwise AND test predicates (TEST a, b; JZ/JNZ/JS/JNS)
          (let ((ab `(logand ,ua ,ub)))
            (add :and-eq0 `(= ,ab 0))
            (add :and-ne0 `(/= ,ab 0))
            (add :and-lt0 `(< (sext ,w ,ab) 0))
            (add :and-ge0 `(>= (sext ,w ,ab) 0)))
          ;; 4. A sum's carry: the result is below an operand (RHS: the result overwrites LHS where they share one)
          (when ur
            (add :sum-lt `(< ,ur ,ub))
            (add :sum-ge `(>= ,ur ,ub)))
          ;; 5. Direct carry / borrow / overflow predicates
          (add :carry1 `(= (carry-out ,w ,ua ,ub) 1))
          (add :carry0 `(= (carry-out ,w ,ua ,ub) 0))
          (add :borrow1 `(= (borrow-out ,w ,ua ,ub) 1))
          (add :borrow0 `(= (borrow-out ,w ,ua ,ub) 0))
          (add :add-ov1 `(= (add-overflow ,w ,ua ,ub) 1))
          (add :add-ov0 `(= (add-overflow ,w ,ua ,ub) 0))
          (add :sub-ov1 `(= (sub-overflow ,w ,ua ,ub) 1))
          (add :sub-ov0 `(= (sub-overflow ,w ,ua ,ub) 0)))
        ;; 6. Constant predicates (e.g. TEST; JC -> false, CLC; BCC -> true)
        (add :const-true '(= 0 0))
        (add :const-false '(= 0 1)))
      (nreverse out))))
