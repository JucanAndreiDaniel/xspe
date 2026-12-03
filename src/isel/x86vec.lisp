;;;; x86vec.lisp - the x86-64 host layer's vector lanes: xmm forms as lane tiles, for every guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A guest whose vector instructions are lane maps (LANE-MAP, guest.lisp:
;;;; the SPU, VMX, the VUs) is covered on x86-64 lane by lane, as spv.lisp
;;;; covers it on SPIR-V: a tile is one xmm form, its body the lane body its
;;;; SDM semantics gives at a lane width W, its operands lanes of W bits or
;;;; an immediate. The lane body is not written by hand: X86-LANE-BODY reads
;;;; the bits of lane k of the form's result off its symbolic execution
;;;; (dpb chains, vmaps, the logic operations, choices, arithmetic on the
;;;; low bits) for every k, and the form is a lane map at W when every lane
;;;; is the same function of the operands' lane k. A form the SDM writes per
;;;; lane (PCMPGTD, PMULLD, PMADDWD) and one it writes as a VMAP (PADDD)
;;;; are found the same way; a form whose lane k reads another lane
;;;; (PSHUFD, PSRLDQ, PMOVSXWD) is no lane map.
;;;;
;;;; The kinds: :lane8, :lane16, :lane32, :lane64 a lane of an xmm register
;;;; (X86-LANE-KIND; a keyword, as the cover reads a list kind as an
;;;; immediate's), (:imm n :zext) an immediate of N bits. A lane operand may be a value known when the guest
;;;; instruction is translated (STATIC-P): a constant vector, loaded from
;;;; memory (priced as MOVDQA xmm, m128). Only forms the build CPU runs and
;;;; the cost model prices are tiles, as in x86.lisp.
;;;;
;;;; X86-LANE-ALTERNATIVES are the other spellings of a lane body the cover
;;;; tries, identities of the core vocabulary true on any host and proved in
;;;; tests/isel/spux86.lisp: a shift count past the lane is the clamped
;;;; count, an unsigned comparison is the signed one of the operands with
;;;; their sign bits flipped, a narrow sign extension is a left shift and an
;;;; arithmetic right shift, a rotate is two shifts.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(x86-lane-body x86-vec-tiles x86-vec-host x86-lane-alternatives x86-vec-leaf-cost))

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

  (defun x86-vec-form-p (f)
    "can form F make lane tiles: read, integer, every operand an xmm
     register or an immediate of at most 8 bits, one xmm result, run by the
     build CPU, priced by the model?"
    (let* ((ops (isa.x86:x86f-operands f))
           (outs (remove-if-not (lambda (o) (member (fifth o) '(:w :rw))) ops)))
      (and (null (isa.x86:x86f-unread f)) (not (isa.x86:x86f-float f)) (isa.x86:x86f-body f)
           (= (length outs) 1) (x86-vec-operand-p (first outs))
           (every (lambda (o) (or (x86-vec-operand-p o) (x86-imm-operand-p o))) ops)
           (not (x86-weakly-ordered-p f))
           (isa.x86:x86-form-host-p f)
           (isa.x86::x86-form-cost-units (isa.x86:x86f-name f)))))

  (defvar *x86-vec-tiles* nil)

  (defun x86-vec-tiles ()
    "the lane tiles: each xmm form at each lane width where it is a lane map"
    (or *x86-vec-tiles*
        (setq *x86-vec-tiles*
              (let ((out nil))
                (dolist (f (isa.x86:x86-form-list) (nreverse out))
                  (when (x86-vec-form-p f)
                    (dolist (w *x86-lane-widths*)
                      (multiple-value-bind (params body) (x86-lane-body f w)
                        (when params
                          (let ((ops (isa.x86:x86f-operands f)))
                            (push (list :op (isa.x86:x86f-name f) :rkind (x86-lane-kind w)
                                        :params params
                                        :okinds (mapcar (lambda (p)
                                                          (let ((o (find p ops :key #'first)))
                                                            (if (x86-imm-operand-p o)
                                                                (list :imm (fourth o) :zext)
                                                                (x86-lane-kind w))))
                                                        params)
                                        :body body)
                                  out)))))))))))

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

  (defun x86-vec-cost (op kind)
    (declare (ignore kind))
    (or (isa.x86::x86-form-cost-units op) 1000000))

  (defun x86-vec-operand-value (kind x)
    "operand X as a tile sees it: a lane its W bits, an immediate its N bits"
    (cond ((x86-lane-kind-width kind) `(wrap ,(x86-lane-kind-width kind) ,x))
          ((and (consp kind) (eq (car kind) :imm)) `(wrap ,(second kind) ,x))
          (t x)))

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

  ;; the host table of the lanes (tile.lisp): a pair onto x86-64 covers a
  ;; guest's lane body with it, one lane width at a time
  (define-isel-host :x86-vec
    :tiles x86-vec-tiles :leaf-p x86-vec-leaf-p :cost x86-vec-cost :leaf-cost x86-vec-leaf-cost
    :unify-hook x86-unify-hook
    :operand x86-vec-operand-value :emitter (:rec "GEN-EMITTER")))
