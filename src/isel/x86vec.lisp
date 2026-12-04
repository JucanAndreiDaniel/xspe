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
    ;; a byte spec of closed constants ((byte 8 (* 8 15))) as its numbers
    (when (and (consp x) (eq (car x) 'ldb) (consp (second x)) (eq (car (second x)) 'byte)
               (not (free-symbols-p (second x)))
               (not (and (integerp (second (second x))) (integerp (third (second x))))))
      (setq x (list 'ldb (list 'byte (eval (second (second x))) (eval (third (second x)))) (third x))))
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
              ;; a byte spec whose size or position is a closed constant ((* 8 0))
              (when (and (consp bs) (eq (car bs) 'byte) (not (free-symbols-p bs))
                         (not (and (integerp (second bs)) (integerp (third bs)))))
                (setq bs (list 'byte (eval (second bs)) (eval (third bs)))))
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
              ;; a position known once the operands are put in (a constant control)
              (when (and (not (integerp q)) (consp q) (not (free-symbols-p q)))
                (setq q (eval q)))
              (unless (integerp r) (throw 'not-lanes nil))
              (unless (integerp q)
                ;; a byte read at a position the operands give (PSHUFB's)
                (if (and (= p 0) (= s r) (member y vecs))
                    (return-from x86-lane-field-1 `(bit-field ,y ,(x86-lane-scalar q vecs imms) ,r))
                    (throw 'not-lanes nil)))
              (cond ((<= (+ p s) r) (fld y (+ q p) s))
                    ((>= p r) 0)
                    (t (throw 'not-lanes nil)))))
           (ash
            (let ((k (if (and (consp (third x)) (not (free-symbols-p (third x)))) (eval (third x)) (third x))))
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
           ;; a rotate by a known count: the bits come from (p - n) mod w
           (rotl
            (destructuring-bind (w y n) (cdr x)
              (when (and (consp n) (not (free-symbols-p n))) (setq n (eval n)))
              (unless (and (integerp w) (integerp n) (<= (+ p s) w)) (throw 'not-lanes nil))
              (let ((q (mod (- p n) w)))
                (if (<= (+ q s) w) (fld y q s) (throw 'not-lanes nil)))))
           ;; a byte swap: byte k of n bits is byte n/8 - 1 - k
           (bswap
            (let ((n (second x)))
              (unless (and (integerp n) (= (mod p 8) 0) (= s 8) (< p n)) (throw 'not-lanes nil))
              (fld (third x) (- n 8 p) 8)))
           (if (let ((c (x86-lane-scalar (second x) vecs imms)))
                 ;; a test the operands decide (a constant control's bit)
                 (if (or (member c '(t nil)) (and (consp c) (not (free-symbols-p c))))
                     (fld (if (eval c) (third x) (fourth x)) p s)
                     (let ((a (fld (third x) p s)) (b (fld (fourth x) p s)))
                       (if (equal a b) a (list 'if c a b))))))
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
          ;; a whole lane of V at a position the operands give ((* w idx)):
          ;; PSHUFB's data operand, read whole by every lane
          ((and (eq (car e) 'bit-field) (member (second e) vecs) (not (integerp (third e)))
                (eql (fourth e) w) (consp (third e)) (eq (car (third e)) '*) (= (length (third e)) 3)
                (eql (second (third e)) w))
           `(lane-le ,w ,(second e) ,(x86-lane-rename (third (third e)) vecs k w)))
          ((and (eq (car e) 'bit-field) (member (second e) vecs))
           (unless (integerp (third e)) (throw 'not-lanes nil))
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

  (defun x86-lane-body (f w &optional (forms (isa.x86:x86f-body f)))
    "-> the lane parameters (its xmm operands it reads, then its immediates)
     and the lane body of form F (its semantics FORMS) at lane width W, when
     every W-bit lane of its result is that body of the operands' same lane;
     nil otherwise"
    (let* ((ops (isa.x86:x86f-operands f))
           (dest (find-if (lambda (o) (member (fifth o) '(:w :rw))) ops))
           (vecs (mapcar #'first (remove-if-not #'x86-vec-operand-p ops)))
           (imms (loop for o in ops when (x86-imm-operand-p o) collect (cons (first o) (fourth o)))))
      (catch 'not-lanes
        (let* ((*x86-lane-memo* (make-hash-table :test 'eq))
               (start (mapcar (lambda (o) (cons (first o) (first o))) ops))
               (env (x86-dag-run forms start)))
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

  (defun x86-whole-only-p (p body)
    "is P in BODY only the register of (lane-le w P idx) forms?"
    (labels ((walk (x)
               (cond ((eq x p) nil)
                     ((atom x) t)
                     ((and (eq (car x) 'lane-le) (eq (third x) p)) (walk (fourth x)))
                     (t (every #'walk (cdr x))))))
      (and (mentions-p body (list p)) (walk body))))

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
                                    (cond ((x86-imm-operand-p o) (list :imm (fourth o) :zext))
                                          ;; read only as a whole register, by lane index
                                          ((x86-whole-only-p p body) :v128)
                                          (t (x86-lane-kind w)))))
                                params))
                  out))))))

  ;; ---- float lane tiles: the float forms under MXCSR's reset value ------------------
  ;; A float form's semantics read MXCSR (rounding, DAZ, FTZ) and set its
  ;; flags. The kit never changes MXCSR (docs/float.md: no global float
  ;; state), so a recompiled float form runs under its reset value: round to
  ;; nearest even, no DAZ or FTZ, every exception masked, the flags no value
  ;; depends on. Under it, for finite operands, a sum, difference, product,
  ;; fused multiply-add, quotient or square root form is the IEEE primitive
  ;; in :rne (an infinity or a NaN may give another NaN: x86's NaN rule, its
  ;; indefinite NaN; so do 0/0 and the root of a negative, which the prover
  ;; leaves free too). Such a
  ;; tile is :finite: the lane cover binds it only to binary64 operands
  ;; DOUBLE-FACTS shows finite, and the prover leaves its result free for
  ;; operands that are not (prove.lisp's floats).

  (defun x86-reset-mxcsr-form (x)
    "X, a float form's semantics, with each x86-fp and x86-fp-fma (fp.lisp)
     as its IEEE primitive in round to nearest even"
    (cond ((or (atom x) (eq (car x) 'quote)) x)
          ((and (symbolp (car x)) (string= (symbol-name (car x)) "X86-FP"))
           (destructuring-bind (op fmt args) (cdr x)
             `(,op ,fmt :rne ,@(mapcar #'x86-reset-mxcsr-form args))))
          ((and (symbolp (car x)) (string= (symbol-name (car x)) "X86-FP-FMA"))
           (destructuring-bind (fmt (a b c) &rest opts) (cdr x)
             (let ((a (x86-reset-mxcsr-form a)) (b (x86-reset-mxcsr-form b)) (c (x86-reset-mxcsr-form c)))
               `(ffma ,fmt :rne ,(if (member :negate-product opts) `(fneg ,fmt ,a) a) ,b
                      ,(if (member :negate-addend opts) `(fneg ,fmt ,c) c)))))
          ((symbolp (car x)) (cons (car x) (mapcar #'x86-reset-mxcsr-form (cdr x))))
          (t (mapcar #'x86-reset-mxcsr-form x))))

  (defvar *x86-float-tiles* nil)

  (defun x86-float-tiles ()
    "the :v128 tiles of the float forms of xmm operands under MXCSR's reset
     value (above), with their lane bodies, each :finite"
    (or *x86-float-tiles*
        (setq *x86-float-tiles*
              (let ((out nil))
                (dolist (f (isa.x86:x86-form-list) (nreverse out))
                  (let ((ops (isa.x86:x86f-operands f)))
                    (when (and (isa.x86:x86f-float f) (null (isa.x86:x86f-unread f)) (isa.x86:x86f-body f)
                               (eql (isa.x86:x86f-vlen f) 128)
                               (every (lambda (o) (or (x86-vec-operand-p o) (x86-imm-operand-p o))) ops)
                               (isa.x86:x86-form-host-p f)
                               (isa.x86::x86-form-cost-units (isa.x86:x86f-name f)))
                      (let* ((forms (x86-reset-mxcsr-form (isa.x86:x86f-body f)))
                             (lanes (loop for w in '(32 64)
                                          for (params body) = (multiple-value-list (x86-lane-body f w forms))
                                          when (and params (mentions-p body '(fadd fsub fmul ffma fdiv fsqrt)))
                                            collect (list w params body
                                                          (mapcar (lambda (p) (if (x86-imm-operand-p (find p ops :key #'first))
                                                                                  (list :imm 8 :zext) (x86-lane-kind w)))
                                                                  params)))))
                        (when lanes
                          (let* ((dest (find-if (lambda (o) (member (fifth o) '(:w :rw))) ops))
                                 (env (catch 'not-lanes (x86-dag-run forms (mapcar (lambda (o) (cons (first o) (first o))) ops))))
                                 (params (remove-if-not (lambda (o) (and (x86-vec-operand-p o) (mentions-p (cdr (assoc (first dest) env)) (list (first o))))) ops)))
                            (when env
                              (push (list :op (isa.x86:x86f-name f) :rkind :v128
                                          :params (mapcar #'first params) :okinds (mapcar (constantly :v128) params)
                                          :body (cdr (assoc (first dest) env)) :lanes lanes :finite t)
                                    out))))))))))))

  (defun x86-finite-p (x)
    "is X, a binary64 lane, known finite (DOUBLE-FACTS: its exponent never 2047)?"
    (multiple-value-bind (z lo hi) (double-facts x)
      (declare (ignore lo))
      (and z (or (null hi) (< hi 2047)))))

  (defvar *x86-vec-tiles* nil "(x86 tiles . their lane tiles)")

  (defun x86-vec-tiles ()
    "the lane views of the :v128 tiles (X86-TILES): one tile per lane body,
     the same form, its result and operands lanes of that width"
    (let ((tiles (x86-tiles)))
      (unless (eq (car *x86-vec-tiles*) tiles)
        (setq *x86-vec-tiles*
              (cons tiles
                    (append
                     (loop for tl in tiles
                           append (loop for (w params body okinds) in (getf tl :lanes)
                                        collect (list :op (getf tl :op) :rkind (x86-lane-kind w)
                                                      :params params :okinds okinds :body body
                                                      :finite (getf tl :finite))))))))
      (cdr *x86-vec-tiles*)))

  (defun x86-vec-width-tiles (w)
    "the lane tiles of width W"
    (remove-if-not (lambda (tl) (eq (getf tl :rkind) (x86-lane-kind w))) (x86-vec-tiles)))

  ;; ---- the cover's hooks --------------------------------------------------------------

  (defvar *x86-constant-lanes* nil
    "((param . constant vector) ...): the lane variables of the map being
     covered whose operand is a constant (an index vector)")

  (defun x86-constant-lane-p (expr)
    "is EXPR, a lane's value, a function of constant lanes and values known at
     translation only (so a constant vector, X86-LANE-CONSTANT)?"
    (and *x86-constant-lanes* (mentions-p expr (mapcar #'car *x86-constant-lanes*))
         (static-p (sublis (mapcar (lambda (c) (cons (car c) 0)) *x86-constant-lanes*) expr))))

  (defun x86-lane-constant (expr w)
    "the 128-bit vector whose every w-bit lane is EXPR of the constant lanes'
     lanes (a value known at translation as an expression of the fields)"
    (let* ((cs *x86-constant-lanes*)
           (lanes (loop for k below (floor 128 w)
                        collect (sublis (mapcar (lambda (c) (cons (car c) (ldb (byte w (* w k)) (cdr c)))) cs) expr))))
      (if (every (lambda (l) (not (free-symbols-p l))) lanes)
          (let ((v 0))
            (loop for l in lanes for k from 0 do (setq v (logior v (ash (ldb (byte w 0) (eval l)) (* w k)))))
            v)
          (cons 'logior (loop for l in lanes for k from 0 collect `(ash (wrap ,w ,l) ,(* w k)))))))

  (defun x86-vec-leaf-p (expr kind leaves)
    "a free operand of KIND: a lane variable or a value known at
     translation for a lane, a known value that fits for an immediate"
    (cond ((x86-lane-kind-width kind)
           (or (and (member expr leaves) t) (static-p expr) (x86-constant-lane-p expr)))
          ;; a whole register a lane reads by index (X86-LANE-REGISTERS)
          ((eq kind :v128) (and (member expr *x86-whole-leaves*) t))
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

  (defun x86-finite-bind (outer)
    "a bind target that refuses a float tile's (:finite) operand of 64 bits
     not known finite (X86-FINITE-P), and one of 32 (no facts of a single
     yet); OUTER otherwise"
    (lambda (tile var kind sub)
      (cond ((and (getf tile :finite) (eq kind :lane64) (not (x86-finite-p sub))) :reject)
            ((and (getf tile :finite) (eq kind :lane32)) :reject)
            (outer (funcall outer tile var kind sub))
            (t sub))))

  (defun x86-lane-uwidth (x)
    "UWIDTH of a lane value, a choice the wider of its outcomes (simp moves a
     narrowing into the branches of a choice)"
    (if (and (consp x) (eq (car x) 'if) (= (length x) 4))
        (let ((a (x86-lane-uwidth (third x))) (b (x86-lane-uwidth (fourth x)))) (and a b (max a b)))
        (uwidth x)))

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
      (let* ((w (x86-lane-kind-width kind)) (top (ash 1 (1- w)))
             ;; the float exact cases (fexact.lisp)
             (out (and (= w 64) (reverse (fexact-alternatives expr)))))
        ;; a reader of single precision off the quotient to nearest even
        ;; (fexact.lisp): its value is no binary64, so a lane of any width,
        ;; and in a choice's test as well
        (let ((read (fexact-single-read expr)))
          (when read (push read out)))
        (when (and (eq (car expr) 'if) (= (length expr) 4))
          (let ((test (fexact-single-read-test (second expr))))
            (when test (push `(if ,test ,(third expr) ,(fourth expr)) out))))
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
          ;; arithmetic right shift of a lane: the count clamped to w, once (a
          ;; count already clamped is not again: an if of known values is
          ;; itself known, and the clamp of a clamp would nest without end)
          (when (and (eq (car expr) 'wrap) (eql (second expr) w) (consp (third expr))
                     (eq (car (third expr)) 'ash) (neg-count (third (third expr)))
                     (consp (second (third expr))) (eq (car (second (third expr))) 'sext)
                     (eql (second (second (third expr))) w))
            (let ((x (second (third expr))) (n (neg-count (third (third expr)))))
              (unless (and (consp n) (eq (car n) 'if) (= (length n) 4) (equal (second n) `(> ,(fourth n) ,(1- w)))
                           (eql (third n) w))
                (push `(wrap ,w (ash ,x (- (if (> ,n ,(1- w)) ,w ,n)))) out))))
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
          ;; a negation: a difference from 0
          (when (and (eq (car expr) '-) (= (length expr) 2))
            (push `(- 0 ,(second expr)) out))
          ;; an associative operation of more than two operands: nested pairs
          (when (and (member (car expr) '(logand logior logxor + *)) (> (length expr) 3))
            (push (reduce (lambda (a b) (list (car expr) a b)) (cdr expr)) out))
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
          ;; a lane of a whole register at an index below the lane count: the
          ;; index with its top bit clear, a gather's spelling (PSHUFB's lane)
          (when (and (eq (car expr) 'lane-le) (eql (second expr) w) (= w 8)
                     (not (and (consp (fourth expr)) (eq (car (fourth expr)) 'logand) (eql (third (fourth expr)) 15))))
            (multiple-value-bind (lo hi) (const-range (fourth expr))
              (when (and lo (>= lo 0) (<= hi 15))
                (push `(if (= (logand ,(fourth expr) 128) 128) 0 (lane-le 8 ,(third expr) (logand ,(fourth expr) 15))) out))))
          ;; a bit field compared with a constant: the masked lane compared
          (when (and (eq (car expr) 'if) (= (length expr) 4) (consp (second expr))
                     (eq (car (second expr)) '=) (consp (second (second expr)))
                     (eq (car (second (second expr))) 'bit-field) (integerp (third (second expr)))
                     (integerp (third (second (second expr)))) (integerp (fourth (second (second expr)))))
            (destructuring-bind (x k m) (cdr (second (second expr)))
              (push `(if (= (logand ,x ,(ash (1- (ash 1 m)) k)) ,(ash (third (second expr)) k)) ,(third expr) ,(fourth expr)) out)))
          ;; a bit tested: the masked lane against 0
          (when (and (eq (car expr) 'if) (= (length expr) 4) (consp (second expr))
                     (eq (car (second expr)) 'logbitp) (integerp (second (second expr))))
            (push `(if (= (logand ,(third (second expr)) ,(ash 1 (second (second expr)))) 0) ,(fourth expr) ,(third expr)) out))
          ;; a bit of a lane: shifted down and masked
          (when (and (eq (car expr) 'bit-at) (integerp (third expr)) (< (third expr) w))
            (push `(logand (wrap ,w (ash ,(second expr) (- ,(third expr)))) 1) out))
          ;; a choice on a negation or an inequality: the outcomes swapped
          (when (and (eq (car expr) 'if) (= (length expr) 4) (consp (second expr)))
            (cond ((and (eq (car (second expr)) 'not) (= (length (second expr)) 2))
                   (push `(if ,(second (second expr)) ,(fourth expr) ,(third expr)) out))
                  ((and (eq (car (second expr)) '/=) (= (length (second expr)) 3))
                   (push `(if (= ,@(cdr (second expr))) ,(fourth expr) ,(third expr)) out))))
          ;; a choice on a float zero test or comparison: on its bits (fexact.lisp)
          (when (and (eq (car expr) 'if) (= (length expr) 4))
            (let ((spelled (fexact-spell-test (second expr))))
              (when spelled (push `(if ,spelled ,(third expr) ,(fourth expr)) out))))
          ;; a choice on a disjunction or a conjunction: two choices
          (when (and (eq (car expr) 'if) (= (length expr) 4) (consp (second expr))
                     (member (car (second expr)) '(or and)) (>= (length (second expr)) 3))
            ;; the first operand, then the rest as one (of two, itself)
            (destructuring-bind (op p &rest qs) (second expr)
              (let ((q (if (cdr qs) (cons op qs) (car qs))))
                (push (if (eq op 'or)
                          `(if ,p ,(third expr) (if ,q ,(third expr) ,(fourth expr)))
                          `(if ,p (if ,q ,(third expr) ,(fourth expr)) ,(fourth expr)))
                      out))))
          ;; an unsigned comparison of values below 2^(w-1): the signed one
          (when (and (eq (car expr) 'if) (= (length expr) 4) (consp (second expr))
                     (member (car (second expr)) '(< >)) (= (length (second expr)) 3))
            (destructuring-bind (op a b) (second expr)
              (flet ((small (v) (let ((u (x86-lane-uwidth v))) (and u (< u w)))))
                (when (and (small a) (small b) (not (and (consp a) (eq (car a) 'sext))))
                  (push `(if (,op (sext ,w ,a) (sext ,w ,b)) ,(third expr) ,(fourth expr)) out)))))
          ;; a choice between two lanes: each masked by the test's all-ones lane
          (when (and (eq (car expr) 'if) (= (length expr) 4)
                     (not (and (member (third expr) (list 0 (1- (ash 1 w))))
                               (member (fourth expr) (list 0 (1- (ash 1 w)))))))
            (let ((m `(if ,(second expr) ,(1- (ash 1 w)) 0)))
              (push `(logior (logand ,m ,(third expr)) (logand (wrap ,w (lognot ,m)) ,(fourth expr))) out)))
          ;; a rotate
          (when (and (eq (car expr) 'rotl) (eql (second expr) w))
            (let ((x (third expr)) (n (fourth expr)))
              (push `(logior (wrap ,w (ash ,x ,n)) (ash ,x (- (- ,w ,n)))) out))))
        (nreverse out))))

  ;; ---- a lane map covered lane by lane (the :x86 table's :lane-cover) ------------------

  (defvar *x86-v128-memo* nil
    "an EQ table: a lane plan node -> its :v128 plan, so a subplan the lane
     plan repeats is one list in the :v128 plan too (the tree, as equal as
     before, is built and compared in time of its distinct nodes)")

  (defun x86-lane-plan-v128 (plan kind w args)
    "a lane PLAN of width W as the :v128 plan doing it on whole registers:
     each form the same, a lane variable the plan of its operand (ARGS,
     alist), a lane known at translation its value splatted, an immediate
     itself"
    (if (and *x86-v128-memo* (consp plan) (eq (car plan) :op))
        (or (gethash plan *x86-v128-memo*)
            (setf (gethash plan *x86-v128-memo*) (x86-lane-plan-v128-1 plan kind w args)))
        (x86-lane-plan-v128-1 plan kind w args)))

  (defun x86-lane-plan-v128-1 (plan kind w args)
    (cond ((null plan) nil)
          ((eq (car plan) :leaf)
           (let ((x (second plan)))
             (cond ((and (eq kind :v128) (assoc x args)) (cdr (assoc x args)))
                   ((not (x86-lane-kind-width kind)) plan)
                   ((assoc x args) (cdr (assoc x args)))
                   ((x86-constant-lane-p x) (list :leaf (x86-lane-constant x w)))
                   (t (list :leaf `(vsplat ,w ,x))))))
          ((eq (car plan) :static)
           (list :static (second plan) (x86-lane-plan-v128 (third plan) kind w args)
                 (x86-lane-plan-v128 (fourth plan) kind w args)))
          (t (list* :op (second plan) :v128
                    (mapcar (lambda (k) (if (x86-lane-kind-width k) :v128 k)) (fourth plan))
                    (loop for c in (cddddr plan) for k in (fourth plan)
                          collect (x86-lane-plan-v128 c k w args))))))

  ;; ---- a byte gather by a constant control (the :lane-cover too) ----------------------
  ;; A 128-bit value each of whose bytes is a byte of one other value or 0, by
  ;; a map known when the guest instruction is translated (a byte swap, a
  ;; rotate or shift by whole bytes of a known count), is that value through a
  ;; tile that gathers bytes by a constant control: a :v128 tile each of whose
  ;; result bytes reads the same byte of its control operand and any byte of
  ;; its data operand (PSHUFB, as its SDM body says); the control is found byte
  ;; by byte by running the tile's body on candidate bytes, not written.

  (defvar *x86-opaque* nil "((subexpression . symbol) ...): the operands X86-GATHER-MAP read as opaque")

  (defun x86-opaque-operands (x)
    "X with every subexpression that is not a byte-level form (a register, a
     load ...) as a symbol of *X86-OPAQUE*"
    (cond ((integerp x) x)
          ((and (consp x) (member (car x) '(dpb bit-field wrap ldb logand logior logxor lognot if bswap byte))
                (not (eq (car x) 'quote)))
           (cons (car x) (mapcar #'x86-opaque-operands (cdr x))))
          ((and (consp x) (eq (car x) 'ash) (not (free-symbols-p (third x))))
           (list 'ash (x86-opaque-operands (second x)) (third x)))
          ((and (consp x) (eq (car x) 'rotl) (not (free-symbols-p (fourth x))))
           (list 'rotl (second x) (x86-opaque-operands (third x)) (fourth x)))
          (t (or (cdr (assoc x *x86-opaque* :test #'equal))
                 (let ((v (intern (format nil "OPQ~D" (length *x86-opaque*)) :isel)))
                   (push (cons x v) *x86-opaque*)
                   v)))))

  (defun x86-gather-map (expr)
    "-> the 16 source bytes of EXPR (byte k from byte j of the one operand: j,
     or nil for a byte 0) and that operand, when EXPR is such a byte gather"
    (let* ((*x86-opaque* nil)
           (e (x86-opaque-operands expr))
           (ops (mapcar #'cdr *x86-opaque*)))
      (when (= (length ops) 1)
        (catch 'not-lanes
          (let ((*x86-lane-memo* (make-hash-table :test 'eq)) (map nil)
                ;; the operand's bits from its width up are 0 (a quadword shifted right)
                (u (uwidth (car (first *x86-opaque*)))))
            (dotimes (k 16)
              (let ((b (simp (x86-lane-field e (* 8 k) 8 ops nil))))
                (cond ((eql b 0) (push nil map))
                      ((and (consp b) (eq (car b) 'bit-field) (eq (second b) (car ops))
                            (integerp (third b)) (eql (fourth b) 8) (= (mod (third b) 8) 0))
                       (cond ((and u (>= (third b) u)) (push nil map))
                             ((< (third b) 128) (push (floor (third b) 8) map))
                             (t (throw 'not-lanes nil))))
                      (t (throw 'not-lanes nil)))))
            (values (nreverse map) (car (first *x86-opaque*))))))))

  (defvar *x86-gather-tiles* nil "(tiles . ((tile data control) ...))")

  (defun x86-gather-tiles ()
    "((tile data-param control-param) ...): the :v128 tiles of two :v128
     operands each of whose result bytes k reads byte k of the control and
     bytes of the data only"
    (let ((tiles (x86-tiles)))
      (unless (eq (car *x86-gather-tiles*) tiles)
        (setq *x86-gather-tiles*
              (cons tiles
                    (loop for tl in tiles
                          for f = (and (symbolp (getf tl :op)) (eq (getf tl :rkind) :v128)
                                       (equal (getf tl :okinds) '(:v128 :v128))
                                       (not (getf tl :finite)) (isa.x86:find-x86-form (getf tl :op)))
                          for g = (and f (loop for (d c) in (list (getf tl :params) (reverse (getf tl :params)))
                                               when (x86-gather-tile-p f d c) return (list tl d c)))
                          when g collect g))))
      (cdr *x86-gather-tiles*)))

  (defun x86-form-bytes (f binds &optional only)
    "the 16 result bytes of form F with the operands of BINDS ((name . value) ...)
     put in, each read by X86-LANE-FIELD (with ONLY, that byte alone, the
     others nil); nil when they cannot be read"
    (let* ((ops (isa.x86:x86f-operands f))
           (dest (find-if (lambda (o) (member (fifth o) '(:w :rw))) ops))
           (vecs (remove-if (lambda (v) (assoc v binds)) (mapcar #'first (remove-if-not #'x86-vec-operand-p ops)))))
      (catch 'not-lanes
        (let* ((*x86-lane-memo* (make-hash-table :test 'eq))
               (start (mapcar (lambda (o) (cons (first o) (or (cdr (assoc (first o) binds)) (first o)))) ops))
               (env (x86-dag-run (isa.x86:x86f-body f) start))
               (e (cdr (assoc (first dest) env))))
          (loop for k below 16 collect (and (or (null only) (= k only)) (simp (x86-lane-field e (* 8 k) 8 vecs nil))))))))

  (defun x86-gather-tile-p (f data control)
    "does form F's result byte k read byte k of CONTROL and bytes of DATA only,
     a DATA byte at a position the control gives (a gather, not a lane-wise form)?"
    (let ((bytes (x86-form-bytes f nil)))
      (and bytes
           (some (lambda (b) (labels ((var (x) (cond ((atom x) nil)
                                                       ((and (eq (car x) 'bit-field) (eq (second x) data)
                                                             (not (integerp (third x))))
                                                        t)
                                                       (t (some #'var (cdr x))))))
                               (var b)))
                 bytes)
           (loop for k below 16 for b in bytes
                 always (labels ((ok (x)
                                   (cond ((atom x) t)
                                         ((and (eq (car x) 'bit-field) (eq (second x) control))
                                          (and (integerp (third x)) (<= (* 8 k) (third x)) (< (third x) (* 8 (1+ k)))))
                                         ((and (eq (car x) 'bit-field) (member (second x) (list data))) t)
                                         ((member x (list data control)) nil)
                                         (t (every #'ok (cdr x))))))
                          (ok b))))))

  (defvar *x86-gather-controls* nil "(((tile-op k source) . control byte) ...) found")

  (defun x86-gather-control (gt map)
    "the 128-bit control making gather tile GT, (tile data control), give
     MAP (X86-GATHER-MAP), found byte by byte among the byte values; nil
     when a byte has none"
    (let ((f (isa.x86:find-x86-form (getf (first gt) :op))) (c 0))
      (loop for k below 16 for want in map
            do (let* ((key (list (getf (first gt) :op) k want))
                      (hit (let ((known (assoc key *x86-gather-controls* :test #'equal)))
                             (if known
                                 (cdr known)
                                 (let ((v (loop for v below 256
                                                when (let ((b (nth k (x86-form-bytes f (list (cons (third gt) (ash v (* 8 k)))) k))))
                                                       (if want
                                                           (and (consp b) (eq (car b) 'bit-field) (eq (second b) (second gt))
                                                                (eql (third b) (* 8 want)) (eql (fourth b) 8))
                                                           (eql b 0)))
                                                  return v)))
                                   (push (cons key v) *x86-gather-controls*)
                                   v)))))
                 (unless hit (return-from x86-gather-control nil))
                 (setq c (logior c (ash hit (* 8 k))))))
      c))

  (defun x86-gather-count (expr)
    "the one subexpression of EXPR known at translation, not a constant, of at
     most 32 values (a rotate's or shift's count read off a field), or nil"
    (let ((found nil))
      (labels ((walk (x)
                 (cond ((or (atom x) (eq (car x) 'quote)) nil)
                       ((and (static-p x) (free-symbols-p x)
                             (multiple-value-bind (lo hi) (const-range x) (and lo (<= (- hi lo) 31))))
                        (pushnew x found :test #'equal))
                       (t (mapc #'walk (cdr x))))))
        (walk expr))
      (and (= (length found) 1) (first found))))

  (defun x86-vec-gather-plan (maps n operand leaves memo)
    "-> cost and plan of OPERAND through the cheapest gather tile whose
     controls give each map of MAPS ((value . map) ...), the control the
     choice on N among them ((if (= n v) c ...))"
    (multiple-value-bind (oc oplan) (cover operand :v128 leaves memo)
      (when oc
        (let ((best nil) (best-plan nil))
          (dolist (gt (x86-gather-tiles) (values best best-plan))
            (let ((ctls (mapcar (lambda (vm) (x86-gather-control gt (cdr vm))) maps)))
              (when (every #'identity ctls)
                (let* ((tl (first gt))
                       (ctl (reduce (lambda (vc rest) `(if (= ,n ,(car vc)) ,(cdr vc) ,rest))
                                    (butlast (mapcar #'cons (mapcar #'car maps) ctls))
                                    :from-end t :initial-value (car (last ctls))))
                       (c (+ oc (funcall *tile-cost* (getf tl :op) :v128) (x86-leaf-cost 0 :v128))))
                  (when (or (null best) (< c best))
                    (setq best c
                          best-plan (list* :op (getf tl :op) :v128 '(:v128 :v128)
                                           (mapcar (lambda (p) (if (eq p (second gt)) oplan (list :leaf ctl)))
                                                   (getf tl :params)))))))))))))

  (defun x86-vec-gather-cover (expr kind leaves memo)
    "-> cost and plan of EXPR, a byte gather of one value by a known map, as
     a gather tile on that value with a constant control; nil otherwise"
    (when (and (eq kind :v128) (consp expr) (member (car expr) '(bswap dpb logior ash ldb bit-field rotl wrap)))
      (multiple-value-bind (map operand) (x86-gather-map expr)
        ;; a map that depends on a count known at translation: one per value
        ;; (the whole expression reads as one opaque operand otherwise)
        (when (x86-gather-count expr)
          (setq map nil operand nil)
          (let ((n (x86-gather-count expr)))
            (when n
              (multiple-value-bind (lo hi) (const-range n)
                (let ((maps (loop for v from lo to hi
                                  collect (multiple-value-bind (m o) (x86-gather-map (simp (subst v n expr :test #'equal)))
                                            (and m (or (null operand) (equal o operand)) (setq operand o) (cons v m))))))
                  (when (every #'identity maps)
                    (return-from x86-vec-gather-cover
                      (x86-vec-gather-plan maps n operand leaves memo))))))))
        (when (and map (not (equal map '(0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15))))
          (multiple-value-bind (oc oplan) (cover operand :v128 leaves memo)
            (when oc
              (let ((best nil) (best-plan nil))
                (dolist (gt (x86-gather-tiles))
                  (let ((ctl (x86-gather-control gt map)))
                    (when ctl
                      (let* ((tl (first gt))
                             (c (+ oc (funcall *tile-cost* (getf tl :op) :v128) (x86-leaf-cost ctl :v128))))
                        (when (or (null best) (< c best))
                          (setq best c
                                best-plan (list* :op (getf tl :op) :v128 '(:v128 :v128)
                                                 (mapcar (lambda (p) (if (eq p (second gt)) oplan (list :leaf ctl)))
                                                         (getf tl :params)))))))))
                (values best best-plan))))))))

  (defun x86-lane-normal (x)
    "a lane body with its LETs put in and its CONDs as IFs"
    (cond ((or (atom x) (eq (car x) 'quote)) x)
          ((and (member (car x) '(let let*)) (every #'consp (second x)))
           (let ((body (car (last x))))
             (dolist (b (reverse (second x))) (setq body (subst (second b) (first b) body)))
             (x86-lane-normal body)))
          ((eq (car x) 'cond)
           (x86-lane-normal (reduce (lambda (clause rest) (if (eq (car clause) t) (second clause)
                                                               `(if ,(car clause) ,(second clause) ,rest)))
                                    (cdr x) :from-end t :initial-value 0)))
          (t (cons (car x) (mapcar #'x86-lane-normal (cdr x))))))

  (defun x86-iota-p (a w)
    "-> :be or :le when A is the vector of lane indices of width W in that numbering"
    (let ((n (floor 128 w)) (be 0) (le 0))
      (dotimes (k n) (setq be (logior be (ash k (* w (- n 1 k)))) le (logior le (ash k (* w k)))))
      (cond ((eql a be) :be) ((eql a le) :le) (t nil))))

  (defvar *x86-whole-leaves* nil "the symbols standing for whole registers in a lane cover")

  (defun x86-lane-registers (parts)
    "PARTS, (w params body args), with each lane read (lane-le w V idx) at the
     lane's own index (a parameter over the index vector) as a lane of V, a
     parameter of its own; and each other V so read a symbol, -> the parts
     and ((symbol . V) ...) for the whole registers"
    (destructuring-bind (w params body args) parts
      (let* ((n (floor 128 w)) (body (x86-lane-normal body))
             (iotas (loop for p in params for a in args when (x86-iota-p a w) collect (cons p (x86-iota-p a w))))
             (own nil) (whole nil))
        (labels ((own-index-p (idx)
                   (some (lambda (io) (if (eq (cdr io) :le) (eq idx (car io))
                                          (equal idx `(- ,(1- n) ,(car io)))))
                         iotas))
                 (walk (x)
                   (cond ((or (atom x) (eq (car x) 'quote)) x)
                         ((and (eq (car x) 'lane-le) (eql (second x) w) (not (member (third x) params)))
                          (if (own-index-p (fourth x))
                              (or (cdr (assoc (third x) own :test #'equal))
                                  (let ((v (intern (format nil "OWN~D" (length own)) :isel)))
                                    (push (cons (third x) v) own) v))
                              (list 'lane-le w
                                    (or (cdr (assoc (third x) whole :test #'equal))
                                        (let ((v (intern (format nil "WHOLE~D" (length whole)) :isel)))
                                          (push (cons (third x) v) whole) v))
                                    (walk (fourth x)))))
                         (t (cons (car x) (mapcar #'walk (cdr x)))))))
          (let ((b (walk body)))
            (setq own (reverse own) whole (reverse whole))
            (values (list w (append params (mapcar #'cdr own)) b (append args (mapcar #'car own)))
                    (mapcar (lambda (c) (cons (cdr c) (car c))) whole)))))))

  (defun x86-lift-scalars (parts)
    "PARTS, (w params body args), with each value of the body that reads no
     lane and is not known at translation (a scalar of the registers, at
     most w bits) a lane variable of its own, its operand that value
     splatted: what every lane reads alike"
    (destructuring-bind (w params body args) parts
      (let ((lifted nil))
        (labels ((walk (x)
                   (cond ((or (atom x) (eq (car x) 'quote)) x)
                         ((and (not (mentions-p x params)) (not (static-p x))
                               (not (mentions-p x *x86-whole-leaves*))
                               (let ((u (uwidth x))) (and u (<= u w))))
                          (or (cdr (assoc x lifted :test #'equal))
                              (let ((v (intern (format nil "S~D" (length lifted)) :isel)))
                                (push (cons x v) lifted)
                                v)))
                         (t (cons (car x) (mapcar #'walk (cdr x)))))))
          (let ((b (walk body)))
            (setq lifted (reverse lifted))
            (list w (append params (mapcar #'cdr lifted)) b
                  (append args (mapcar (lambda (l) `(vsplat ,w ,(car l))) lifted))))))))

  ;; ---- a splat of a value the registers give (the :lane-cover too) ------------------
  ;; (vsplat w X), X not known at translation, is X in a register's low lane
  ;; through a tile that copies its operand's lane 0 into every lane of width
  ;; w (VPBROADCASTB ..., as their SDM bodies say)

  (defvar *x86-splat-tiles* nil "(tiles . ((tile width) ...))")

  (defun x86-splat-tiles ()
    "((tile w) ...): the :v128 tiles of one :v128 operand each of whose
     w-bit lanes is that operand's lane 0"
    (let ((tiles (x86-tiles)))
      (unless (eq (car *x86-splat-tiles*) tiles)
        (setq *x86-splat-tiles*
              (cons tiles
                    (loop for tl in tiles
                          for f = (and (symbolp (getf tl :op)) (eq (getf tl :rkind) :v128)
                                       (equal (getf tl :okinds) '(:v128)) (null (getf tl :lanes))
                                       (isa.x86:find-x86-form (getf tl :op)))
                          for bytes = (and f (x86-form-bytes f nil))
                          for src = (first (getf tl :params))
                          for w = (and bytes
                                       (loop for w in *x86-lane-widths*
                                             when (loop for k below 16 for b in bytes
                                                        always (equal b `(bit-field ,src ,(* 8 (mod k (floor w 8))) 8)))
                                               return w))
                          when w collect (list tl w)))))
      (cdr *x86-splat-tiles*)))

  (defun x86-vec-splat-cover (expr kind leaves memo)
    "-> cost and plan of EXPR, (vsplat w X) with X not known at translation,
     as a splat tile of width w on X held in a register's low lane"
    (when (and (eq kind :v128) (consp expr) (eq (car expr) 'vsplat) (integerp (second expr))
               (not (static-p (third expr))))
      (let ((w (second expr)) (best nil) (best-plan nil))
        (multiple-value-bind (xc xplan) (cover (simp `(wrap ,w ,(third expr))) :v128 leaves memo)
          (when xc
            (dolist (st (x86-splat-tiles) (values best best-plan))
              (when (= (second st) w)
                (let ((c (+ xc (funcall *tile-cost* (getf (first st) :op) :v128))))
                  (when (or (null best) (< c best))
                    (setq best c best-plan (list :op (getf (first st) :op) :v128 '(:v128) xplan)))))))))))

  (defun x86-binary64-p (x)
    "does X compute a binary64 operation (fadd fsub fmul fdiv ffma fsqrt of :f64)?"
    (and (consp x) (not (eq (car x) 'quote))
         (or (and (member (car x) '(fadd fsub fmul fdiv ffma fsqrt)) (eq (second x) :f64))
             (some #'x86-binary64-p (cdr x)))))

  (defun x86-gather-plan (plan map)
    "PLAN's value through the cheapest gather tile whose control gives MAP; nil when none"
    (let ((best nil) (best-plan nil))
      (dolist (gt (x86-gather-tiles) best-plan)
        (let ((ctl (x86-gather-control gt map)))
          (when ctl
            (let ((c (funcall *tile-cost* (getf (first gt) :op) :v128)))
              (when (or (null best) (< c best))
                (setq best c best-plan
                      (list* :op (getf (first gt) :op) :v128 '(:v128 :v128)
                             (mapcar (lambda (p) (if (eq p (second gt)) plan (list :leaf ctl)))
                                     (getf (first gt) :params)))))))))))

  (defun x86-vec-widened-cover (params body arg-plans)
    "-> cost and plan of BODY, a 32-bit lane over PARAMS (their operands'
     plans ARG-PLANS), computed in 64-bit lanes: each half of the operands'
     lanes zero-extended (a gather), the body covered at 64 bits on each, the
     low words of both packed (two gathers and an or); the cost counts a
     repeated subplan once (WRITES-SHARED-COST)"
    (let* ((tiles (x86-vec-width-tiles 64))
           (outer-uwidth *uwidth-leaf*)
           (lane (let ((*tile-source* (lambda () tiles))
                       (*leaf-p* #'x86-vec-leaf-p) (*leaf-cost* #'x86-vec-leaf-cost)
                       (*alternatives* #'x86-lane-alternatives) (*lane-cover* nil) (*static-p* nil)
                       (*x86-lane-leaves* params) (*x86-constant-lanes* nil)
                       (*bind-target* (x86-finite-bind *bind-target*))
                       (*uwidth-leaf* (lambda (x) (if (member x params) 32 (and outer-uwidth (funcall outer-uwidth x))))))
                   (multiple-value-list (cover body :lane64 params (make-hash-table :test 'equal)))))
           (por (find-if (lambda (tl) (equal (getf tl :body) (list 'logior (first (getf tl :params)) (second (getf tl :params)))))
                         (x86-vec-width-tiles 64))))
      (when (and (first lane) por)
        (flet ((half (k) (let ((m (make-list 16)))
                           (dotimes (j 4) (setf (nth j m) (+ (* 8 k) j) (nth (+ 8 j) m) (+ (* 8 k) 4 j)))
                           m)))
          (let* ((halves (loop for k below 2
                               collect (let ((args (mapcar (lambda (ap) (cons (car ap) (x86-gather-plan (cdr ap) (half k))))
                                                           arg-plans))
                                             (*x86-v128-memo* (make-hash-table :test 'eq)))
                                         (and (every #'cdr args)
                                              (x86-lane-plan-v128 (second lane) :lane64 64 args)))))
                 (lo-map (append '(0 1 2 3 8 9 10 11) (make-list 8)))
                 (hi-map (append (make-list 8) '(0 1 2 3 8 9 10 11)))
                 (lo (and (first halves) (x86-gather-plan (first halves) lo-map)))
                 (hi (and (second halves) (x86-gather-plan (second halves) hi-map))))
            (when (and lo hi)
              (let ((plan (list :op (getf por :op) :v128 '(:v128 :v128) lo hi)))
                ;; its subplans priced once each, as a variant's are (tile.lisp's WALK-SHARED)
                (values (writes-shared-cost (list (cons '(:v128) plan)) (lambda (target) (declare (ignore target)) :v128))
                        plan))))))))

  (defun x86-vec-lane-cover (expr kind leaves memo)
    "-> cost and plan of EXPR, (vmap w (lambda params body) args...) or a
     whole-register logic form over registers and 32-bit splats (read as a
     32-bit vmap, BITWISE-AS-LANES), as a :v128 value: BODY covered as a lane of width w with the :v128 tiles'
     lane bodies (X86-VEC-TILES) and X86-LANE-ALTERNATIVES, each operand
     covered whole; nil when one of them has no cover"
    (multiple-value-bind (sc splan) (x86-vec-splat-cover expr kind leaves memo)
      (when sc (return-from x86-vec-lane-cover (values sc splan))))
    (multiple-value-bind (gc gplan) (x86-vec-gather-cover expr kind leaves memo)
      (when gc (return-from x86-vec-lane-cover (values gc gplan))))
    (let ((parts (and (eq kind :v128)
                      (vmap-parts (if (eq (car expr) 'vmap) expr (bitwise-as-lanes expr))))))
      (when (and parts (member (first parts) *x86-lane-widths*))
        (multiple-value-bind (parts whole) (x86-lane-registers parts)
        (let ((*x86-whole-leaves* (mapcar #'car whole)) (whole-plans nil))
        ;; the whole registers, covered as such
        (dolist (wv whole)
          (multiple-value-bind (c plan) (cover (cdr wv) :v128 leaves memo)
            (unless c (return-from x86-vec-lane-cover (values nil nil)))
            (push (list (car wv) c plan) whole-plans)))
        (destructuring-bind (w params body args) (x86-lift-scalars parts)
          (let ((total (reduce #'+ (mapcar #'second whole-plans)))
                (arg-plans (mapcar (lambda (wp) (cons (first wp) (third wp))) whole-plans)))
            (loop for p in params for a in args
                  do (multiple-value-bind (c plan) (cover a :v128 leaves memo)
                       (unless c (return-from x86-vec-lane-cover (values nil nil)))
                       (incf total c)
                       (push (cons p plan) arg-plans)))
            (let* ((tiles (x86-vec-width-tiles w))
                   (outer-uwidth *uwidth-leaf*)
                   (lane-cost
                     ;; a binary64 operation needs 64-bit lanes: no narrower try
                     (if (and (< w 64) (x86-binary64-p body))
                         (list nil nil)
                     (let ((*tile-source* (lambda () tiles))
                           (*leaf-p* #'x86-vec-leaf-p)
                           (*leaf-cost* #'x86-vec-leaf-cost)
                           (*alternatives* #'x86-lane-alternatives)
                           (*lane-cover* nil)
                           ;; a choice inside a lane is a tile's (PSLLD's count past the lane)
                           (*static-p* nil)
                           (*x86-lane-leaves* params)
                           (*x86-constant-lanes* (loop for p in params for a in args
                                                       when (integerp a) collect (cons p a)))
                           (*bind-target* (x86-finite-bind *bind-target*))
                           (*uwidth-leaf* (lambda (x) (cond ((member x params) w)
                                                            ((member x *x86-whole-leaves*) 128)
                                                            (t (and outer-uwidth (funcall outer-uwidth x)))))))
                       ;; a memo of its own: the lane variables are leaves here only
                       (multiple-value-list (cover body (x86-lane-kind w) params (make-hash-table :test 'equal)))))))
              (cond ((first lane-cost)
                     (values (+ total (first lane-cost))
                             (let ((*x86-constant-lanes* (loop for p in params for a in args
                                                               when (integerp a) collect (cons p a))))
                               (x86-lane-plan-v128 (second lane-cost) (x86-lane-kind w) w arg-plans))))
                    ;; 32-bit lanes computed through 64-bit values (a single through binary64)
                    ((and (= w 32) (notany #'integerp args) (null whole-plans))
                     (multiple-value-bind (c plan) (x86-vec-widened-cover params body arg-plans)
                       (if c (values (+ total c) plan) (values nil nil))))
                    (t (values nil nil))))))))))))
