;;;; x86vec.lisp - the x86-64 host layer's lanes: the lane bodies of the :v128 tiles, a lane map covered through them.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A guest register held whole in an xmm register makes a guest lane map
;;;; (a VMAP: the SPU, VMX, the VUs) the same map of the xmm register's
;;;; lanes. The :v128 tiles (x86.lisp) carry their lane bodies (:lanes,
;;;; X86-FORM-LANES), and the cover takes a VMAP through them (the :x86
;;;; table's :lane-cover, X86-VEC-LANE-COVER): one table for whole registers
;;;; and lanes.
;;;;
;;;; A lane body is not written by hand: X86-LANE-BODY runs a form's SDM body
;;;; on symbols as a shared DAG (X86-DAG-RUN) and reads the bits of each lane
;;;; of its result off it (X86-LANE-FIELD: dpb chains, vmaps, the logic
;;;; operations, choices, the low bits of arithmetic); the form is a lane map
;;;; at width W when every lane is the same function of the operands' same
;;;; lane. A form the SDM writes per lane (PCMPGTD, PMULLD, PMADDWD) and one it
;;;; writes as a VMAP (PADDD) are found the same way; a form whose lane k reads
;;;; another lane (PSHUFD, PSRLDQ, PMOVSXWD) is no lane map.
;;;;
;;;; In a lane cover the kinds are :lane8 ... :lane64 (X86-LANE-KIND; keywords,
;;;; as the cover reads a list kind as an immediate's) and (:imm n :zext); a
;;;; lane known at translation (STATIC-P) is a constant vector loaded from
;;;; memory (priced as MOVDQA xmm, m128).
;;;;
;;;; X86-LANE-ALTERNATIVES are the other spellings of a lane body the cover
;;;; tries, identities of the core vocabulary true on any host, proved in
;;;; tests/isel/spux86l.lisp and checked with ucas over their domains.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(x86-lane-body x86-form-lanes x86-vec-tiles x86-vec-width-tiles x86-vec-lane-cover
            x86-lane-alternatives x86-vec-leaf-cost))

  ;; ---- the lane body of an xmm form ----------------------------------------------

  (defun x86-vec-operand-p (o)
    "is operand O, (name role class width access . options), an xmm register (or its m128)"
    (and (eq (third o) 'isa.x86::vec) (eql (fourth o) 128) (member (second o) '(:reg :rm :vvvv :is4))))

  (defun x86-imm-operand-p (o)
    (and (eq (third o) 'isa.x86::imm) (<= (fourth o) 8)))

  (defvar *x86-lane-memo* nil
    "an EQ table: a subexpression of the form's body -> ((p . s) . its bits) known;
     a body's subexpressions are shared, and reading them again for every
     choice that holds them is exponential")

  (defun x86-lane-scalar (x vecs imms)
    "X, a value of a form's body that is not a vector, with every bit range
     of a vector operand in it read by X86-LANE-FIELD"
    (cond ((member x vecs) (throw 'not-lanes nil))
          ((atom x) x)
          ((eq (car x) 'quote) x)
          ((and (eq (car x) 'bit-field) (integerp (third x)) (integerp (fourth x)))
           (x86-lane-field (second x) (third x) (fourth x) vecs imms))
          ((and (eq (car x) 'wrap) (integerp (second x)))
           (x86-lane-field (third x) 0 (second x) vecs imms))
          ((and (eq (car x) 'bit-at) (integerp (third x)))
           (x86-lane-field (second x) (third x) 1 vecs imms))
          ((and (eq (car x) 'ldb) (consp (second x)) (eq (car (second x)) 'byte)
                (integerp (second (second x))) (integerp (third (second x))))
           (x86-lane-field (third x) (third (second x)) (second (second x)) vecs imms))
          (t (cons (car x) (mapcar (lambda (y) (x86-lane-scalar y vecs imms)) (cdr x))))))

  (defun x86-lane-field (x p s vecs imms)
    "the bits [P, P+S) of X, a value of a form's body over its xmm operands
     VECS and immediates IMMS ((name . width) ...), as an S-bit expression in
     which a vector operand appears only as (bit-field v q r); throws
     NOT-LANES when the bits are no function of operand bit ranges it can
     read"
    (let ((memo (and (consp x) *x86-lane-memo* (assoc (cons p s) (gethash x *x86-lane-memo*) :test #'equal))))
      (if memo
          (cdr memo)
          (let ((v (x86-lane-field-1 x p s vecs imms)))
            (when (and (consp x) *x86-lane-memo*)
              (push (cons (cons p s) v) (gethash x *x86-lane-memo*)))
            v))))

  (defun x86-lane-field-1 (x p s vecs imms)
    (flet ((fld (y q r) (x86-lane-field y q r vecs imms))
           (within (q r k) (and (>= q 0) (<= (+ q r) k))))
      (cond
        ((integerp x) (ldb (byte s p) x))
        ((member x vecs) `(bit-field ,x ,p ,s))
        ((assoc x imms)
         (let ((w (cdr (assoc x imms))))
           (cond ((>= p w) 0)
                 ((and (= p 0) (>= s w)) x)
                 (t `(bit-field ,x ,p ,s)))))
        ((atom x) (throw 'not-lanes nil))
        (t
         (case (car x)
           (dpb
            (destructuring-bind (v bs y) (cdr x)
              (unless (and (consp bs) (eq (car bs) 'byte) (integerp (second bs)) (integerp (third bs)))
                (throw 'not-lanes nil))
              (let ((size (second bs)) (pos (third bs)))
                (cond ((within (- p pos) s size) (fld v (- p pos) s))
                      ((or (<= (+ p s) pos) (>= p (+ pos size))) (fld y p s))
                      (t (throw 'not-lanes nil))))))
           ((bit-field wrap ldb)
            (multiple-value-bind (y q r)
                (case (car x)
                  (bit-field (values (second x) (third x) (fourth x)))
                  (wrap (values (third x) 0 (second x)))
                  (t (values (third x) (third (second x)) (second (second x)))))
              (unless (and (integerp q) (integerp r)) (throw 'not-lanes nil))
              (cond ((<= (+ p s) r) (fld y (+ q p) s))
                    ((>= p r) 0)
                    (t (throw 'not-lanes nil)))))
           (ash
            (let ((k (third x)))
              (cond ((not (integerp k))
                     (if (= p 0)
                         `(wrap ,s ,(x86-lane-scalar x vecs imms))
                         `(bit-field ,(x86-lane-scalar x vecs imms) ,p ,s)))
                    ((<= k 0) (fld (second x) (- p k) s))
                    ((>= p k) (fld (second x) (- p k) s))
                    ((<= (+ p s) k) 0)
                    (t (throw 'not-lanes nil)))))
           ((logand logior logxor)
            (cons (car x) (mapcar (lambda (y) (fld y p s)) (cdr x))))
           (lognot `(wrap ,s (lognot ,(fld (second x) p s))))
           (if (let ((a (fld (third x) p s)) (b (fld (fourth x) p s)))
                 (if (equal a b) a (list 'if (x86-lane-scalar (second x) vecs imms) a b))))
           (vmap
            (let ((parts (vmap-parts x)))
              (unless parts (throw 'not-lanes nil))
              (destructuring-bind (w params body args) parts
                (unless (and (= s w) (= (mod p w) 0)) (throw 'not-lanes nil))
                `(wrap ,w ,(sublis (mapcar (lambda (pa a) (cons pa (fld a p w))) params args)
                                   (x86-lane-scalar body nil imms))))))
           ;; arithmetic: its low bits are a function of its operands' values
           (t (let ((y (x86-lane-scalar x vecs imms)))
                (if (= p 0) `(wrap ,s ,y) `(bit-field ,y ,p ,s)))))))))

  (defun x86-lane-rename (e vecs k w)
    "E (a lane's bits) with each bit range of a vector operand inside lane K
     of width W as that range of the lane variable named after the operand;
     throws NOT-LANES for a range outside lane K"
    (cond ((atom e) e)
          ((eq (car e) 'quote) e)
          ((and (eq (car e) 'bit-field) (member (second e) vecs))
           (let ((q (- (third e) (* k w))) (r (fourth e)))
             (unless (and (>= q 0) (<= (+ q r) w)) (throw 'not-lanes nil))
             (if (and (= q 0) (= r w)) (second e) `(bit-field ,(second e) ,q ,r))))
          (t (cons (car e) (mapcar (lambda (y) (x86-lane-rename y vecs k w)) (cdr e))))))

  ;; A form's body is run on symbols by X86-DAG-RUN rather than SYMEXEC: a
  ;; form the SDM writes byte by byte (PCMPEQB, PBLENDVB) tests each byte of
  ;; the result so far, and a value that holds the previous one three times
  ;; over is a tree of 3^16 nodes for SYMEXEC's walks. Here each statement
  ;; only builds the value from the shared values before it (a DAG), and
  ;; X86-LANE-FIELD reads it once per node and bit range.

  (defun x86-dag-expr (e env)
    "expression E with each variable bound in ENV as its value (shared, not copied)"
    (cond ((symbolp e) (let ((b (assoc e env))) (if b (cdr b) e)))
          ((atom e) e)
          ((eq (car e) 'quote) e)
          ((eq (car e) 'lambda)
           (list* 'lambda (second e)
                  (mapcar (lambda (y) (x86-dag-expr y (remove-if (lambda (b) (member (car b) (second e))) env)))
                          (cddr e))))
          (t (cons (car e) (mapcar (lambda (y) (x86-dag-expr y env)) (cdr e))))))

  (defun x86-dag-set (env v value)
    "ENV with the innermost binding of V now VALUE"
    (let ((done nil))
      (unless (assoc v env) (throw 'not-lanes nil))
      (mapcar (lambda (b) (if (and (not done) (eq (car b) v)) (progn (setq done t) (cons v value)) b)) env)))

  (defun x86-dag-run (forms env)
    "ENV after the statements FORMS of a form's body (setq, let, if, when,
     unless, cond, progn); throws NOT-LANES on any other"
    (dolist (f forms env)
      (unless (consp f) (throw 'not-lanes nil))
      (case (car f)
        (setq (loop for (v e) on (cdr f) by #'cddr
                    do (setq env (x86-dag-set env v (x86-dag-expr e env)))))
        (progn (setq env (x86-dag-run (cdr f) env)))
        ((let let*)
         (let ((inner env))
           (dolist (b (second f))
             (let ((v (if (consp b) (first b) b)) (e (if (consp b) (second b) nil)))
               (setq inner (acons v (x86-dag-expr e (if (eq (car f) 'let*) inner env)) inner))))
           (setq inner (x86-dag-run (cddr f) inner))
           ;; the let's own bindings go; what it set outside stays
           (dolist (b (second f))
             (let ((v (if (consp b) (first b) b)))
               (setq inner (remove (assoc v inner) inner :count 1))))
           (setq env inner)))
        ((if when unless)
         (let* ((c (x86-dag-expr (second f) env))
                (a (x86-dag-run (if (eq (car f) 'if) (list (third f)) (if (eq (car f) 'when) (cddr f) nil)) env))
                (b (x86-dag-run (if (eq (car f) 'if) (cdddr f) (if (eq (car f) 'unless) (cddr f) nil)) env)))
           (setq env (mapcar (lambda (x y) (if (eq (cdr x) (cdr y)) x (cons (car x) (list 'if c (cdr x) (cdr y)))))
                             a b))))
        (cond
          (setq env (x86-dag-run (list (reduce (lambda (clause rest) `(if ,(car clause) (progn ,@(cdr clause)) ,rest))
                                               (cdr f) :from-end t :initial-value nil))
                                 env)))
        (t (throw 'not-lanes nil)))))

  (defun x86-lane-body (f w)
    "-> the lane parameters (its xmm operands it reads, then its immediates)
     and the lane body of form F at lane width W, when every W-bit lane of
     its result is that body of the operands' same lane; nil otherwise"
    (let* ((ops (isa.x86:x86f-operands f))
           (dest (find-if (lambda (o) (member (fifth o) '(:w :rw))) ops))
           (vecs (mapcar #'first (remove-if-not #'x86-vec-operand-p ops)))
           (imms (loop for o in ops when (x86-imm-operand-p o) collect (cons (first o) (fourth o)))))
      (catch 'not-lanes
        (let* ((*x86-lane-memo* (make-hash-table :test 'eq))
               (start (mapcar (lambda (o) (cons (first o) (first o))) ops))
               (env (x86-dag-run (isa.x86:x86f-body f) start)))
          ;; the destination is the one operand it writes
          (dolist (o ops)
            (unless (or (eq o dest) (eq (cdr (assoc (first o) env)) (first o))) (throw 'not-lanes nil)))
          (let ((e (cdr (assoc (first dest) env))) (body nil))
            (dotimes (k (floor 128 w))
              (let ((l (simp (search-shape (simp (x86-lane-rename (x86-lane-field e (* k w) w vecs imms) vecs k w))))))
                (if (= k 0) (setq body l) (unless (equal l body) (throw 'not-lanes nil)))))
            (when (or (free-flags-p body) (mentions-name-p body "UNDEFINED")) (throw 'not-lanes nil))
            (let ((lanes (remove-if-not (lambda (v) (mentions-p body (list v))) vecs)))
              (values (append lanes (remove-if-not (lambda (i) (mentions-p body (list i))) (mapcar #'car imms)))
                      body)))))))

  ;; ---- the tiles ---------------------------------------------------------------------

  (defparameter *x86-lane-widths* '(8 16 32 64))

  (defun x86-lane-kind (w)
    "the kind of a W-bit lane"
    (ecase w (8 :lane8) (16 :lane16) (32 :lane32) (64 :lane64)))

  (defun x86-lane-kind-width (kind)
    "the width of lane KIND, or nil when KIND is no lane's"
    (case kind (:lane8 8) (:lane16 16) (:lane32 32) (:lane64 64) (t nil)))

  (defun x86-form-lanes (f)
    "-> ((w params body okinds) ...): the lane bodies of xmm form F, one per
     lane width at which its result is a lane map; X86-TILE-VARIANT puts
     them on F's :v128 tile (its :lanes)"
    (let ((ops (isa.x86:x86f-operands f)) (out nil))
      (dolist (w *x86-lane-widths* (nreverse out))
        (multiple-value-bind (params body) (x86-lane-body f w)
          (when params
            (push (list w params body
                        (mapcar (lambda (p)
                                  (let ((o (find p ops :key #'first)))
                                    (if (x86-imm-operand-p o) (list :imm (fourth o) :zext) (x86-lane-kind w))))
                                params))
                  out))))))

  (defvar *x86-vec-tiles* nil "(x86 tiles . their lane tiles)")

  (defun x86-vec-tiles ()
    "the lane views of the :v128 tiles (X86-TILES): one tile per lane body,
     the same form, its result and operands lanes of that width"
    (let ((tiles (x86-tiles)))
      (unless (eq (car *x86-vec-tiles*) tiles)
        (setq *x86-vec-tiles*
              (cons tiles
                    (loop for tl in tiles
                          append (loop for (w params body okinds) in (getf tl :lanes)
                                       collect (list :op (getf tl :op) :rkind (x86-lane-kind w)
                                                     :params params :okinds okinds :body body))))))
      (cdr *x86-vec-tiles*)))

  (defun x86-vec-width-tiles (w)
    "the lane tiles of width W"
    (remove-if-not (lambda (tl) (eq (getf tl :rkind) (x86-lane-kind w))) (x86-vec-tiles)))

  ;; ---- the cover's hooks --------------------------------------------------------------

  (defun x86-vec-leaf-p (expr kind leaves)
    "a free operand of KIND: a lane variable or a value known at
     translation for a lane, a known value that fits for an immediate"
    (cond ((x86-lane-kind-width kind)
           (or (and (member expr leaves) t) (static-p expr)))
          ((and (consp kind) (eq (car kind) :imm))
           (and (static-p expr)
                (multiple-value-bind (lo hi) (const-range expr)
                  (and lo (>= lo 0) (< hi (ash 1 (second kind)))))))
          (t nil)))

  (defun x86-vec-leaf-cost (expr kind)
    "a lane known at translation is a constant vector loaded from memory
     (MOVDQA xmm, m128); a lane variable and an immediate are free"
    (if (and (x86-lane-kind-width kind) (static-p expr))
        (or (isa.x86::x86-form-cost-units 'isa.x86::movdqa.xmm.xmm/m128) 1)
        0))

  ;; ---- other spellings of a lane body ----------------------------------------------------

  (defvar *x86-lane-leaves* nil "the lane variables of the body being covered (each a w-bit value)")

  (defun x86-lane-alternatives (expr kind)
    "other spellings of EXPR as a lane of KIND (of width w): identities of the
     core vocabulary, true on any host, over w-bit lane values (proved in
     tests/isel/spux86.lisp):
       a count n >= 0 known at translation: (wrap w (ash x n)) is 0 past
       the lane, (ash x (- n)) of a w-bit x too, and (ash (sext w x) (- n))
       is the sign past it;
       (> x y) of w-bit x, y is the signed comparison of x and y with their
       sign bits flipped, (< x y) likewise;
       (sext k x) of a lane is x shifted left by w - k, then arithmetically
       right by as much;
       (rotl w x n) is (logior (ash x n) (ash x (- n w))) cut to the lane"
    (when (and (x86-lane-kind-width kind) (consp expr))
      (let* ((w (x86-lane-kind-width kind)) (top (ash 1 (1- w))) (out nil))
        (labels ((fits (x)
                   ;; a value of at most w bits
                   (cond ((member x *x86-lane-leaves*) t)
                         ((integerp x) (<= 0 x (1- (ash 1 w))))
                         ((and (consp x) (eq (car x) 'if) (= (length x) 4)) (and (fits (third x)) (fits (fourth x))))
                         (t (let ((u (uwidth x))) (and u (<= u w))))))
                 (count-p (n) (and (static-p n) (multiple-value-bind (lo) (const-range n) (and lo (>= lo 0)))))
                 (neg-count (y) (cond ((and (integerp y) (< y 0)) (- y))
                                      ((and (consp y) (eq (car y) '-) (= (length y) 2) (count-p (second y)))
                                       (second y)))))
          ;; left shift
          (when (and (eq (car expr) 'wrap) (eql (second expr) w) (consp (third expr))
                     (eq (car (third expr)) 'ash) (count-p (third (third expr))))
            (let ((x (second (third expr))) (n (third (third expr))))
              (push `(if (> ,n ,(1- w)) 0 (wrap ,w (ash ,x ,n))) out)))
          ;; logical right shift of a lane
          (when (and (eq (car expr) 'ash) (neg-count (third expr)) (fits (second expr)))
            (let ((n (neg-count (third expr))))
              (push `(if (> ,n ,(1- w)) 0 (wrap ,w (ash ,(second expr) (- ,n)))) out)
              (push `(wrap ,w (ash ,(second expr) (- ,n))) out)))
          ;; arithmetic right shift of a lane: the count clamped to w
          (when (and (eq (car expr) 'wrap) (eql (second expr) w) (consp (third expr))
                     (eq (car (third expr)) 'ash) (neg-count (third (third expr)))
                     (consp (second (third expr))) (eq (car (second (third expr))) 'sext)
                     (eql (second (second (third expr))) w))
            (let ((x (second (third expr))) (n (neg-count (third (third expr)))))
              (push `(wrap ,w (ash ,x (- (if (> ,n ,(1- w)) ,w ,n)))) out)))
          ;; unsigned comparisons of w-bit values as signed ones of the
          ;; values with their sign bits flipped
          (when (and (eq (car expr) 'if) (= (length expr) 4) (consp (second expr))
                     (member (car (second expr)) '(> <)) (= (length (second expr)) 3))
            (destructuring-bind (op a b) (second expr)
              (flet ((lane-p (v) (or (member v *x86-lane-leaves*)
                                     (and (consp v) (eq (car v) 'wrap) (integerp (second v)) (<= (second v) w))))
                     (flip (v) `(sext ,w (logxor ,v ,top))))
                (when (and (lane-p a) (lane-p b))
                  (push `(if (,op ,(flip a) ,(flip b)) ,(third expr) ,(fourth expr)) out)))))
          ;; a commutative operation's two operands the other way round
          (when (and (member (car expr) '(logand logior logxor + *)) (= (length expr) 3))
            (push (list (car expr) (third expr) (second expr)) out))
          (when (and (eq (car expr) 'wrap) (eql (second expr) w) (consp (third expr))
                     (member (car (third expr)) '(+ *)) (= (length (third expr)) 3))
            (push `(wrap ,w (,(car (third expr)) ,(third (third expr)) ,(second (third expr)))) out))
          (when (and (eq (car expr) 'if) (= (length expr) 4) (consp (second expr))
                     (eq (car (second expr)) '=) (= (length (second expr)) 3))
            (push `(if (= ,(third (second expr)) ,(second (second expr))) ,(third expr) ,(fourth expr)) out))
          ;; a complement is an exclusive or with all ones
          (when (and (eq (car expr) 'wrap) (eql (second expr) w) (consp (third expr))
                     (eq (car (third expr)) 'lognot))
            (push `(logxor ,(second (third expr)) ,(1- (ash 1 w))) out))
          ;; a bit field of a lane: a right shift, then a mask
          (when (and (eq (car expr) 'bit-field) (integerp (third expr)) (integerp (fourth expr))
                     (<= (+ (third expr) (fourth expr)) w))
            (let ((x (second expr)) (k (third expr)) (m (fourth expr)))
              (cond ((= (+ k m) w) (push `(wrap ,w (ash ,x (- ,k))) out))
                    ((= k 0) (push `(logand ,x ,(1- (ash 1 m))) out))
                    (t (push `(logand (wrap ,w (ash ,x (- ,k))) ,(1- (ash 1 m))) out)))))
          (when (and (eq (car expr) 'wrap) (integerp (second expr)) (< (second expr) w))
            (push `(logand ,(third expr) ,(1- (ash 1 (second expr)))) out))
          ;; a signed comparison read the other way round
          (when (and (eq (car expr) 'if) (= (length expr) 4) (consp (second expr))
                     (eq (car (second expr)) '<) (= (length (second expr)) 3))
            (push `(if (> ,(third (second expr)) ,(second (second expr))) ,(third expr) ,(fourth expr)) out))
          ;; the sign extension of a lane's top k bits: an arithmetic right shift
          (let ((se (if (and (eq (car expr) 'wrap) (eql (second expr) w)) (third expr) expr)))
            (when (and (consp se) (eq (car se) 'sext) (integerp (second se)) (< (second se) w)
                       (consp (third se)) (eq (car (third se)) 'bit-field)
                       (eql (third (third se)) (- w (second se))) (eql (fourth (third se)) (second se)))
              (push `(wrap ,w (ash (sext ,w ,(second (third se))) (- ,(- w (second se))))) out)))
          ;; a narrow sign extension
          (let ((se (if (and (eq (car expr) 'wrap) (eql (second expr) w)) (third expr) expr)))
            (when (and (consp se) (eq (car se) 'sext) (integerp (second se)) (< (second se) w))
              (let ((k (second se)) (x (third se)))
                (push `(wrap ,w (ash (sext ,w (wrap ,w (ash ,x ,(- w k)))) (- ,(- w k)))) out))))
          ;; a lane holds its value modulo 2^w, as every lane operand is read
          (cond ((and (eq (car expr) 'wrap) (eql (second expr) w)) (push (third expr) out))
                ((not (member (car expr) '(if bit-field))) (push `(wrap ,w ,expr) out)))
          ;; a 0/1 lane: the all-ones lane of the test shifted down
          (when (eq (car expr) 'b2i)
            (push `(wrap ,w (ash (if ,(second expr) ,(1- (ash 1 w)) 0) (- ,(1- w)))) out))
          ;; >= and <= are the other comparison with the outcomes swapped,
          ;; and a choice of 0 or all ones the other way round an exclusive or
          (when (and (eq (car expr) 'if) (= (length expr) 4) (consp (second expr))
                     (member (car (second expr)) '(>= <=)) (= (length (second expr)) 3))
            (destructuring-bind (op a b) (second expr)
              (push `(if (,(if (eq op '>=) '< '>) ,a ,b) ,(fourth expr) ,(third expr)) out)))
          (when (and (eq (car expr) 'if) (= (length expr) 4) (eql (third expr) 0) (eql (fourth expr) (1- (ash 1 w))))
            (push `(logxor (if ,(second expr) ,(1- (ash 1 w)) 0) ,(1- (ash 1 w))) out))
          ;; a rotate
          (when (and (eq (car expr) 'rotl) (eql (second expr) w))
            (let ((x (third expr)) (n (fourth expr)))
              (push `(logior (wrap ,w (ash ,x ,n)) (ash ,x (- (- ,w ,n)))) out))))
        (nreverse out))))

  ;; ---- a lane map covered lane by lane (the :x86 table's :lane-cover) ------------------

  (defun x86-lane-plan-v128 (plan kind w args)
    "a lane PLAN of width W as the :v128 plan doing it on whole registers:
     each form the same, a lane variable the plan of its operand (ARGS,
     alist), a lane known at translation its value splatted, an immediate
     itself"
    (cond ((null plan) nil)
          ((eq (car plan) :leaf)
           (let ((x (second plan)))
             (cond ((not (x86-lane-kind-width kind)) plan)
                   ((assoc x args) (cdr (assoc x args)))
                   (t (list :leaf `(vsplat ,w ,x))))))
          ((eq (car plan) :static)
           (list :static (second plan) (x86-lane-plan-v128 (third plan) kind w args)
                 (x86-lane-plan-v128 (fourth plan) kind w args)))
          (t (list* :op (second plan) :v128
                    (mapcar (lambda (k) (if (x86-lane-kind-width k) :v128 k)) (fourth plan))
                    (loop for c in (cddddr plan) for k in (fourth plan)
                          collect (x86-lane-plan-v128 c k w args))))))

  (defun x86-vec-lane-cover (expr kind leaves memo)
    "-> cost and plan of EXPR, (vmap w (lambda params body) args...) or a
     whole-register logic form over registers and 32-bit splats (read as a
     32-bit vmap, BITWISE-AS-LANES), as a :v128 value: BODY covered as a lane of width w with the :v128 tiles'
     lane bodies (X86-VEC-TILES) and X86-LANE-ALTERNATIVES, each operand
     covered whole; nil when one of them has no cover"
    (let ((parts (and (eq kind :v128)
                      (vmap-parts (if (eq (car expr) 'vmap) expr (bitwise-as-lanes expr))))))
      (when (and parts (member (first parts) *x86-lane-widths*))
        (destructuring-bind (w params body args) parts
          (let ((total 0) (arg-plans nil))
            (loop for p in params for a in args
                  do (multiple-value-bind (c plan) (cover a :v128 leaves memo)
                       (unless c (return-from x86-vec-lane-cover (values nil nil)))
                       (incf total c)
                       (push (cons p plan) arg-plans)))
            (let* ((tiles (x86-vec-width-tiles w))
                   (outer-uwidth *uwidth-leaf*)
                   (lane-cost
                     (let ((*tile-source* (lambda () tiles))
                           (*leaf-p* #'x86-vec-leaf-p)
                           (*leaf-cost* #'x86-vec-leaf-cost)
                           (*alternatives* #'x86-lane-alternatives)
                           (*lane-cover* nil)
                           ;; a choice inside a lane is a tile's (PSLLD's count past the lane)
                           (*static-p* nil)
                           (*x86-lane-leaves* params)
                           (*uwidth-leaf* (lambda (x) (if (member x params) w (and outer-uwidth (funcall outer-uwidth x))))))
                       ;; a memo of its own: the lane variables are leaves here only
                       (multiple-value-list (cover body (x86-lane-kind w) params (make-hash-table :test 'equal))))))
              (if (first lane-cost)
                  (values (+ total (first lane-cost))
                          (x86-lane-plan-v128 (second lane-cost) (x86-lane-kind w) w arg-plans))
                  (values nil nil)))))))))
