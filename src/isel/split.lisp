;;;; split.lisp - host-neutral split of wide guest values into host-width limbs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A guest whose register width exceeds the host's (e.g. a 64-bit guest such
;;;; as PowerPC or VR4300 on 32-bit IA-32 or the 60-bit CDC 6600, or a 128-bit
;;;; guest on a 32-bit or 64-bit host) holds each wide value as N host-width
;;;; limbs (limb 0 the least significant, limb N-1 the most significant), each
;;;; of width L = LIMB-WIDTH bits (total guest width W = N * L):
;;;;
;;;;   - WIDE-LIMB-SPEC derives (L, N) directly from the guest and host GPR
;;;;     widths (e.g. 64 on 32 -> 2x32, 64 on 60 -> 2x32, 128 on 32 -> 4x32);
;;;;   - WIDE-SPLIT decomposes a W-bit core-vocabulary expression into a list of
;;;;     N limb expressions using exact two's-complement identities [HD13]:
;;;;     ripple-carry addition (2-16) and ripple-borrow subtraction across all N
;;;;     limbs, bitwise operations, sign/zero extensions, narrow products,
;;;;     static and bounded-dynamic shifts across limb boundaries, carry-out and
;;;;     add-overflow, N-limb equality and lexicographic signed/unsigned
;;;;     comparisons, bit-fields/DPB within any limb, rotates, byte swaps, and
;;;;     little-endian multi-limb memory reads;
;;;;   - WIDE-BITS / WIDE-WRAPS / WIDE-NORMAL put limb expressions into the
;;;;     normal form of an L-bit host;
;;;;   - WIDE-SEXT-P proves by SAT whether limbs 1 .. N-1 equal the sign
;;;;     extension of limb 0 (allowing a pair to emit a (:gpr-then ...) sign
;;;;     fill from the committed low limb instead of recomputing upper limbs);
;;;;   - WIDE-REASSEMBLE and WIDE-REG-VIEW reconstruct the full W-bit value from
;;;;     its N limbs for SAT equivalence proofs (WIDE-PROVE-SPLIT);
;;;;   - WIDE-GPR-WRITES turns a guest register write into N host-width writes;
;;;;   - WIDE-PAIR-TILINGS and PROVE-WIDE-PAIR cover and SAT-prove any wide
;;;;     DEFINSN guest on any DEFINSN host table with no pair file.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(wide-limb-spec wide-reg-limb wide-split-none-p wide-split
            wide-uwidth wide-bits wide-wraps wide-normal
            wide-sext-p wide-reassemble wide-reg-view wide-hi-name
            wide-sequential-guards wide-gpr-writes
            wide-prove-split wide-pair-tilings prove-wide-pair)))

(eval-when (:compile-toplevel :load-toplevel :execute)

  ;; ---- limb geometry and place naming ----------------------------------------------

  (defun wide-limb-spec (guest-width host-width)
    "-> (values limb-width limbs) for representing a GUEST-WIDTH-bit value on a
     HOST-WIDTH-bit host register. When GUEST-WIDTH <= HOST-WIDTH no split is
     needed (limbs = 1). Otherwise picks the largest power-of-two limb width
     L <= HOST-WIDTH (at least 8) dividing GUEST-WIDTH, falling back to
     HOST-WIDTH with ceiling(GUEST-WIDTH / HOST-WIDTH) limbs."
    (if (<= guest-width host-width)
        (values guest-width 1)
        (let ((best nil))
          (loop for l = 8 then (* l 2)
                while (<= l host-width)
                when (= (mod guest-width l) 0) do (setq best l))
          (if best
              (values best (/ guest-width best))
              (values host-width (ceiling guest-width host-width))))))

  (defun wide-reg-limb (f k &optional (stride 32))
    "limb K (0 = LSB) of guest register field F as a host-width register leaf:
     (:reg f) for K = 0, (:reg (+ (* K STRIDE) f)) for K > 0."
    (if (= k 0)
        (list :reg f)
        (list :reg (list '+ (* k stride) f))))

  (defun wide-hi-name (s &optional (k 1))
    "synthetic proof slot name for upper limb K of slot S: S-HI for K = 1,
     S-L<k> for K > 1."
    (intern (if (= k 1)
                (format nil "~A-HI" (symbol-name s))
                (format nil "~A-L~D" (symbol-name s) k))
            :isel))

  (defun wide-split-none-p (x)
    "does X contain an unsplit placeholder (:none, :slot-hi, or :slot-limb)?"
    (cond ((atom x) nil)
          ((eq (car x) 'quote) nil)
          ((member (car x) '(:none :slot-hi :slot-limb)) t)
          (t (some #'wide-split-none-p x))))

  (defun wide-uwidth (insn &optional (limb-width 32))
    "default *UWIDTH-LEAF* for a split pair: register halves and state slots
     are LIMB-WIDTH bits wide, instruction fields keep their declared width."
    (lambda (x)
      (cond ((and (consp x) (member (car x) '(:reg :slot))) limb-width)
            ((symbolp x) (third (find x (insn-fields insn) :key #'first)))
            (t nil))))

  ;; ---- limb-width normalisation ----------------------------------------------------

  (defun wide-bits (x &optional (limb-width 32))
    "X with core bit forms (BIT-AT, BIT-FIELD, LDB, DPB of static bounds)
     rewritten to shifts and masks of LIMB-WIDTH bits, and n-ary + / - folded
     to binary operations."
    (let ((mask (1- (ash 1 limb-width))))
      (labels ((walk (e)
                 (cond ((atom e) e)
                       ((eq (car e) 'quote) e)
                       ((keywordp (car e)) e)
                       (t (let ((e (cons (car e) (mapcar #'walk (cdr e)))))
                            (cond
                              ((and (eq (car e) 'bit-at) (static-p (third e)))
                               `(logand (ash ,(second e) (- ,(third e))) 1))
                              ((and (eq (car e) 'bit-field) (static-p (third e)) (static-p (fourth e)))
                               `(logand (ash ,(second e) (- ,(third e))) (- (ash 1 ,(fourth e)) 1)))
                              ((and (eq (car e) 'ldb) (consp (second e)) (eq (car (second e)) 'byte)
                                    (static-p (second e)))
                               `(logand (ash ,(third e) (- ,(third (second e))))
                                        (- (ash 1 ,(second (second e))) 1)))
                              ((and (eq (car e) 'dpb) (consp (third e)) (eq (car (third e)) 'byte)
                                    (static-p (third e)))
                               (let ((n (second (third e))) (p (third (third e))))
                                 `(logior (logand ,(fourth e) (- ,mask (ash (- (ash 1 ,n) 1) ,p)))
                                          (ash (logand ,(second e) (- (ash 1 ,n) 1)) ,p))))
                              ((and (eq (car e) '+) (> (length e) 3))
                               (walk `(+ (+ ,(second e) ,(third e)) ,@(cdddr e))))
                              ((and (eq (car e) '-) (> (length e) 3))
                               (walk `(- (- ,(second e) ,(third e)) ,@(cdddr e))))
                              ((and (>= limb-width 32) (eq (car e) 'bswap) (eql (second e) 16)
                                    (not (let ((w (uwidth (third e)))) (and w (<= w 16)))))
                               `(ash (bswap 32 (wrap 32 ,(third e))) -16))
                              (t e)))))))
        (walk x))))

  (defun wide-wraps (x &optional outer (limb-width 32))
    "X with the low LIMB-WIDTH bits kept by a logical operation (OUTER, an
     explicit (wrap LIMB-WIDTH ...), or a mask below 2^LIMB-WIDTH) pushed into
     operands wider than LIMB-WIDTH bits, and arithmetic/left shifts that stay
     within LIMB-WIDTH bits explicitly wrapped."
    (let ((lim (ash 1 limb-width)))
      (labels ((narrow-mask-p (a)
                 (and (static-p a)
                      (multiple-value-bind (lo hi) (const-range a)
                        (and lo hi (<= 0 lo) (< hi lim)))))
               (walk (e out &optional wrapped)
                 (cond ((atom e) e)
                       ((eq (car e) 'quote) e)
                       ((keywordp (car e)) e)
                       ((and (eq (car e) 'wrap) (eql (second e) limb-width))
                        (if (and (consp (third e)) (member (car (third e)) '(logand logior logxor lognot)))
                            `(wrap ,limb-width ,(walk (third e) t t))
                            `(wrap ,limb-width ,(walk (third e) nil t))))
                       ((or (and out (member (car e) '(logand logior logxor lognot)))
                            (and (eq (car e) 'logand) (some #'narrow-mask-p (cdr e))))
                        (cons (car e)
                              (mapcar (lambda (a)
                                        (let ((y (walk a t nil)))
                                          (if (or (static-p y) (let ((w (uwidth y))) (and w (<= w limb-width))))
                                              y
                                              `(wrap ,limb-width ,y))))
                                      (cdr e))))
                       ((and (not wrapped) (not (static-p e)) (member (car e) '(+ -))
                             (let ((w (uwidth e))) (and w (<= w limb-width))))
                        `(wrap ,limb-width ,(cons (car e) (mapcar (lambda (a) (walk a nil nil)) (cdr e)))))
                       ((and (not wrapped) (eq (car e) 'ash) (static-p (third e)) (not (static-p (second e)))
                             (multiple-value-bind (lo) (const-range (third e)) (and lo (>= lo 0)))
                             (let ((w (uwidth e))) (and w (<= w limb-width))))
                        `(wrap ,limb-width (ash ,(walk (second e) nil nil) ,(third e))))
                       (t (cons (car e) (mapcar (lambda (a) (walk a nil nil)) (cdr e)))))))
        (walk x outer nil))))

  (defun wide-normal (x insn &key (limb-width 32) uwidth)
    "put limb expression X into LIMB-WIDTH normal form: expand bit forms,
     simplify and drop redundant wraps/sexts to a fixed point, then push
     logical wraps."
    (let ((*uwidth-leaf* (or uwidth (wide-uwidth insn limb-width))))
      (let ((y (simp (width-tidy (simp (wide-bits x limb-width))))))
        (loop for z = (simp (width-tidy y)) until (equal z y) do (setq y z))
        (wide-wraps (wide-bits y limb-width) nil limb-width))))

  ;; ---- N-limb expression splitter --------------------------------------------------

  (defun wide-split (x &key (limb-width 32) (limbs 2) (reg-stride 32)
                         reg-limb slot-limbs rf-limbs slots addr-slots
                         space-read (drop-add-zero t) env)
    "-> list of LIMBS expressions (LSB-0, each representing a LIMB-WIDTH-bit
     value) for the (* LIMBS LIMB-WIDTH)-bit expression X, or nil when X
     contains a form this splitter does not decompose. An unrepresented upper
     limb is marked (:none) (or (:slot-hi s) / (:slot-limb s k) for wide
     slots). RF-LIMBS, when given, splits a register of a file, (:rf F n),
     as (funcall RF-LIMBS x limb-width limbs); without it such a leaf does
     not split. SPACE-READ, when given, splits secondary-space reads alongside
     SMEM-READ like LE-MEM."
    (let* ((l limb-width) (n limbs) (w-total (* n l)) (tried nil)
           (mask (1- (ash 1 l)))
           (sign-shift (- (1- l)))
           (pow2-l (= (logand l (1- l)) 0))
           (reg-fn (or reg-limb (lambda (f k) (wide-reg-limb f k reg-stride))))
           (zero-ops (if drop-add-zero '(logior logxor +) '(logior logxor))))
      (labels
          ((zeros (k) (make-list k :initial-element 0))
           (ones (k) (make-list k :initial-element mask))
           (zero (e)
             (cond ((atom e) e)
                   ((eq (car e) 'quote) e)
                   ((keywordp (car e)) e)
                   (t (let ((e (cons (car e) (mapcar #'zero (cdr e)))))
                        (cond ((and (member (car e) zero-ops) (member 0 (cdr e)))
                               (let ((rest (remove 0 (cdr e))))
                                 (cond ((null rest) 0) ((null (cdr rest)) (car rest)) (t (cons (car e) rest)))))
                              ((and (eq (car e) 'logand) (member 0 (cdr e))) 0)
                              ((and (eq (car e) 'ash) (eql (second e) 0)) 0)
                              ((and (eq (car e) 'wrap) (eql (third e) 0)) 0)
                              (t e))))))
           (w (e) (zero `(wrap ,l ,e)))
           (slot-width (s)
             (or (cdr (find s slots :key #'car :test #'core::same-name-p)) w-total))
           (addr-slot-p (s)
             (and addr-slots (member (symbol-name s) addr-slots :test #'string=)))
           (narrow (e)
             ;; :both when E is in [0, 2^(L-1)-1], :sext in [-2^(L-1), 2^(L-1)-1],
             ;; :zext in [0, 2^L-1], nil otherwise
             (cond ((and (symbolp e) (assoc e env)) nil)
                   ((static-p e)
                    (multiple-value-bind (lo hi) (const-range e)
                      (cond ((null lo) nil)
                            ((and (>= lo 0) (< hi (ash 1 (1- l)))) :both)
                            ((and (>= lo (- (ash 1 (1- l)))) (< hi (ash 1 (1- l)))) :sext)
                            ((and (>= lo 0) (< hi (ash 1 l))) :zext))))
                   ((atom e) nil)
                   ((and (eq (car e) 'sext) (integerp (second e)) (<= (second e) l)) :sext)
                   ((and (eq (car e) 'wrap) (integerp (second e)) (< (second e) l)) :both)
                   ((and (eq (car e) 'wrap) (eql (second e) l)) :zext)
                   ((member (car e) '(b2i bit-at)) :both)
                   ((and (eq (car e) 'sext) (eql (second e) w-total)) (narrow (third e)))
                   (t nil)))
           (signed-p (e)
             (or (and (consp e) (eq (car e) 'sext))
                 (and (not (and (symbolp e) (assoc e env)))
                      (static-p e)
                      (multiple-value-bind (lo) (const-range e) (and lo (< lo 0))))))
           (range-in (k lo-ok hi-ok)
             (multiple-value-bind (lo hi) (const-range k)
               (and lo (>= lo lo-ok) (<= hi hi-ok))))
           (shift-range (k)
             (if (and (consp k) (eq (car k) '-) (= (length k) 2))
                 (multiple-value-bind (lo hi) (const-range (second k))
                   (and lo (values (- hi) (- lo))))
                 (const-range k)))
           (limbs-of (xs)
             (loop for x in xs maximize (let ((bits (uwidth x))) (if bits (ceiling bits l) 0))))
           (bool (c)
             (cond
               ((eq c t) 1)
               ((null c) 0)
               ((static-p c) `(b2i ,c))
               ((atom c) nil)
               ;; a comparison reads its operands whole: one of values wider than the split's limbs
               ;; (a 128-bit register in a split of 64 bits) is split by the values' own width
               ((and (member (car c) '(< > <= >= = /=)) (= (length c) 3) (> (limbs-of (cdr c)) n))
                (let ((parts (wide-split `(b2i ,c) :limb-width l :limbs (limbs-of (cdr c)) :reg-stride reg-stride
                                         :reg-limb reg-limb :slot-limbs slot-limbs :rf-limbs rf-limbs :slots slots
                                         :addr-slots addr-slots :space-read space-read
                                         :drop-add-zero drop-add-zero :env env)))
                  (and parts (first parts))))
               ((eq (car c) 'not) (let ((a (bool (second c)))) (and a `(logxor ,a 1))))
               ((and (eq (car c) 'if) (= (length c) 4))
                (destructuring-bind (p q r) (cdr c)
                  (if (static-p p)
                      (let ((a (bool q)) (b (bool r))) (and a b `(if ,p ,a ,b)))
                      (let ((a (bool p)) (b (bool q)) (d (bool r)))
                        (and a b d
                             (cond ((or (eq q t) (equal q p)) `(logior ,a ,d))
                                   ((null r) `(logand ,a ,b))
                                   (t `(logior (logand ,a ,b) (logand (logxor ,a 1) ,d)))))))))
               ;; comparison of a static choice of values (e.g. CMP's L bit): lift the choice
               ((and (member (car c) '(< > <= >= = /=)) (= (length c) 3)
                     (some (lambda (a) (and (consp a) (eq (car a) 'if) (= (length a) 4) (static-p (second a))))
                           (cdr c)))
                (let* ((k (if (and (consp (second c)) (eq (car (second c)) 'if) (static-p (second (second c)))) 1 2))
                       (a (nth k c)))
                  (flet ((with (v) (let ((d (copy-list c))) (setf (nth k d) v) d)))
                    (bool `(if ,(second a) ,(with (third a)) ,(with (fourth a)))))))
               ((eq (car c) 'and) (let ((xs (mapcar #'bool (cdr c)))) (and (every #'identity xs) `(logand ,@xs))))
               ((eq (car c) 'or) (let ((xs (mapcar #'bool (cdr c)))) (and (every #'identity xs) `(logior ,@xs))))
               ((and (member (car c) '(= /=)) (= (length c) 3))
                (let ((sa (split (second c))) (sb (split (third c))))
                  (when (and sa sb (not (wide-split-none-p (list sa sb))))
                    (let ((na (narrow (second c))) (nb (narrow (third c))))
                      (if (and na nb (or (eq na nb) (member :both (list na nb))))
                          `(b2i (,(car c) ,(w (first sa)) ,(w (first sb))))
                          (let ((terms (loop for ak in sa for bk in sb
                                             for wak = (w ak) for wbk = (w bk)
                                             unless (equal wak wbk)
                                               collect `(b2i (,(car c) ,wak ,wbk)))))
                            (cond ((null terms) (if (eq (car c) '=) 1 0))
                                  ((null (cdr terms)) (first terms))
                                  (t (cons (if (eq (car c) '=) 'logand 'logior) terms)))))))))
               ((and (eq (car c) '>) (= (length c) 3)) (bool `(< ,(third c) ,(second c))))
               ((and (eq (car c) '<=) (= (length c) 3)) (let ((r (bool `(< ,(third c) ,(second c))))) (and r `(logxor ,r 1))))
               ((and (eq (car c) '>=) (= (length c) 3)) (let ((r (bool `(< ,(second c) ,(third c))))) (and r `(logxor ,r 1))))
               ((and (eq (car c) '<) (= (length c) 3)) (lt (second c) (third c)))
               (t nil)))
           (lt (a b)
             (let* ((na (narrow a)) (nb (narrow b))
                    (signed (or (signed-p a) (signed-p b)))
                    (sa (split a)) (sb (split b)))
               (when (and sa sb (not (wide-split-none-p (list sa sb))))
                 (cond
                   ;; both values fit in one limb with compatible signedness: single compare
                   ((and na nb (member na '(:sext :both)) (member nb '(:sext :both)) signed)
                    `(b2i (< (sext ,l ,(w (first sa))) (sext ,l ,(w (first sb))))))
                   ((and na nb (member na '(:zext :both)) (member nb '(:zext :both)))
                    `(b2i (< ,(w (first sa)) ,(w (first sb)))))
                   ;; a signed compare against a value that may pass 2^(W-1) is not a limb compare
                   ((and signed (or (and (not (signed-p a)) (not na)) (and (not (signed-p b)) (not nb)))) nil)
                   (t
                    ;; Horner cascade from LSB (k = 0) up to MSB (k = N-1)
                    (let* ((a0 (w (first sa))) (b0 (w (first sb)))
                           (acc (if (eql b0 0) 0 `(b2i (< ,a0 ,b0)))))
                      (loop for k from 1 below n
                            for ak = (w (nth k sa))
                            for bk = (w (nth k sb))
                            for top = (= k (1- n))
                            for cmp-k = (cond
                                          ((and signed top) `(b2i (< (sext ,l ,ak) (sext ,l ,bk))))
                                          ((and (not top) (eql bk 0)) 0)
                                          (t `(b2i (< ,ak ,bk))))
                            do (setq acc `(logior ,cmp-k (logand (b2i (= ,ak ,bk)) ,acc))))
                      acc))))))
           (add2 (sa sb)
             ;; ripple-carry addition across N limbs [HD13 2-16]
             (let* ((a0 (w (first sa))) (b0 (w (first sb)))
                    (s0 (w `(+ ,a0 ,b0)))
                    (carry `(b2i (< ,s0 ,a0)))
                    (out (list s0)))
               (loop for k from 1 below (1- n)
                     for ak = (w (nth k sa))
                     for bk = (w (nth k sb))
                     for tk = (w `(+ ,ak ,bk))
                     for sk = (w `(+ ,tk ,carry))
                     do (push sk out)
                        (setq carry `(logior (b2i (< ,tk ,ak)) (b2i (< ,sk ,tk)))))
               (when (> n 1)
                 (let ((alast (w (nth (1- n) sa))) (blast (w (nth (1- n) sb))))
                   (push (w `(+ ,alast ,blast ,carry)) out)))
               (nreverse out)))
           (sub2 (sa sb)
             ;; ripple-borrow subtraction across N limbs
             (let* ((a0 (w (first sa))) (b0 (w (first sb)))
                    (d0 (w `(- ,a0 ,b0)))
                    (borrow `(b2i (< ,a0 ,b0)))
                    (out (list d0)))
               (loop for k from 1 below (1- n)
                     for ak = (w (nth k sa))
                     for bk = (w (nth k sb))
                     for tk = (w `(- ,ak ,bk))
                     for dk = (w `(- ,tk ,borrow))
                     do (push dk out)
                        (setq borrow `(logior (b2i (< ,ak ,bk)) (b2i (< ,tk ,borrow)))))
               (when (> n 1)
                 (let ((alast (w (nth (1- n) sa))) (blast (w (nth (1- n) sb))))
                   (push (w `(- ,alast ,blast ,borrow)) out)))
               (nreverse out)))
           (split-shift-n (a k signed)
             ;; exact static shift across N > 2 limbs for constant integer K or
             ;; bounded intra-limb static shift K in [0, L-1] or [-(L-1), 0]
             (let ((wa (mapcar #'w a)))
               (multiple-value-bind (lo hi) (shift-range k)
                 (cond
                   ((and lo hi (= lo hi))
                    (let ((amt lo))
                      (cond
                        ((= amt 0) wa)
                        ((> amt 0)
                         (let ((q (floor amt l)) (r (mod amt l)))
                           (loop for i below n
                                 collect (cond ((< i q) 0)
                                               ((= r 0) (nth (- i q) wa))
                                               ((= i q) (w `(ash ,(nth 0 wa) ,r)))
                                               (t (w `(logior (ash ,(nth (- i q) wa) ,r)
                                                              (ash ,(nth (- i q 1) wa) ,(- r l)))))))))
                        (t
                         (let* ((s (- amt)) (q (floor s l)) (r (mod s l))
                                (top (nth (1- n) wa))
                                (fill (if signed (w `(ash (sext ,l ,top) ,(- l))) 0)))
                           (loop for i below n
                                 for src = (+ i q)
                                 collect (cond ((>= src n) fill)
                                               ((= r 0) (nth src wa))
                                               ((= src (1- n))
                                                (w `(ash ,(if signed `(sext ,l ,top) top) ,(- r))))
                                               (t (w `(logior (ash ,(nth src wa) ,(- r))
                                                              (ash ,(nth (1+ src) wa) ,(- l r))))))))))))
                   ((and lo hi (>= lo 0) (< hi l))
                    (loop for i below n
                          collect (if (= i 0)
                                      (w `(ash ,(nth 0 wa) ,k))
                                      (w `(logior (ash ,(nth i wa) ,k) (ash ,(nth (1- i) wa) (- ,k ,l)))))))
                   ((and lo hi (> lo (- l)) (<= hi 0))
                    (let ((top (nth (1- n) wa)))
                      (loop for i below n
                            collect (if (= i (1- n))
                                        (w `(ash ,(if signed `(sext ,l ,top) top) ,k))
                                        (w `(logior (ash ,(nth i wa) ,k) (ash ,(nth (1+ i) wa) (+ ,l ,k))))))))
                   (t nil)))))
           (split (e)
             (cond
               ((and (symbolp e) (assoc e env))
                (cdr (assoc e env)))
               ((and (consp e) (eq (car e) :reg))
                (loop for k below n collect `(wrap ,l ,(funcall reg-fn (second e) k))))
               ((and (consp e) (eq (car e) :slot))
                (cond
                  (slot-limbs (funcall slot-limbs (second e) l n))
                  (slots
                   (if (or (<= (slot-width (second e)) l) (addr-slot-p (second e)))
                       (cons e (zeros (1- n)))
                       (cons `(wrap ,l ,e)
                             (loop for k from 1 below n
                                   collect (if (= n 2)
                                               (list :slot-hi (second e))
                                               (list :slot-limb (second e) k))))))
                  (t nil)))
               ((and (consp e) (eq (car e) :rf))
                (and rf-limbs (funcall rf-limbs e l n)))
               ;; static or dynamic lane splat: split per limb so identical limbs share constants
               ((and (consp e) (eq (car e) 'vsplat) (integerp (second e)) (> (second e) 0)
                     (<= (second e) l) (= (mod l (second e)) 0))
                (let ((v (split (third e))) (lw (second e)))
                  (when (and v (not (wide-split-none-p (first v))))
                    (let* ((elem (zero `(wrap ,lw ,(first v))))
                           (k (/ l lw))
                           (limb (if (= k 1)
                                     elem
                                     (w (cons 'logior
                                              (loop for i below k
                                                    collect (if (= i 0) elem `(ash ,elem ,(* i lw)))))))))
                      (make-list n :initial-element limb)))))
               ((static-p e)
                (multiple-value-bind (lo hi) (const-range e)
                  (let ((lo-limb (w e)))
                    (cond
                      ((and lo (>= lo 0) (< hi (ash 1 l)))
                       (cons lo-limb (zeros (1- n))))
                      ((and lo (>= lo (- (ash 1 (1- l)))) (< hi 0))
                       (cons lo-limb (ones (1- n))))
                      ((and lo (>= lo (- (ash 1 (1- l)))) (< hi (ash 1 (1- l))))
                       (let ((sf (w `(ash (sext ,l ,lo-limb) ,sign-shift))))
                         (cons lo-limb (make-list (1- n) :initial-element sf))))
                      (t
                       (cons lo-limb
                             (loop for k from 1 below n collect (w `(ash ,e ,(- (* k l)))))))))))
               ((atom e) nil)
               ((and (member (car e) '(wrap sext)) (eql (second e) w-total))
                (split (third e)))
               ((and (eq (car e) 'wrap) (integerp (second e)) (<= (second e) l))
                (let ((a (split (third e))))
                  (and a (cons (zero `(wrap ,(second e) ,(first a))) (zeros (1- n))))))
               ((and (eq (car e) 'wrap) (integerp (second e)) (< (second e) w-total))
                (let ((a (split (third e))) (bw (second e)))
                  (when a
                    (loop for k below n
                          for lo-bit = (* k l)
                          for hi-bit = (* (1+ k) l)
                          collect (cond ((<= hi-bit bw) (nth k a))
                                        ((>= lo-bit bw) 0)
                                        (t (zero `(wrap ,(- bw lo-bit) ,(nth k a)))))))))
               ((and (eq (car e) 'sext) (integerp (second e)) (< (second e) l))
                (let ((a (split (third e))))
                  (when a
                    (let* ((lo (w `(sext ,(second e) ,(first a))))
                           (sf (w `(ash (sext ,l ,lo) ,sign-shift))))
                      (cons lo (make-list (1- n) :initial-element sf))))))
               ((and (eq (car e) 'sext) (eql (second e) l))
                (let ((a (split (third e))))
                  (when a
                    (let* ((lo (w (first a)))
                           (sf (w `(ash (sext ,l ,lo) ,(- l)))))
                      (cons lo (make-list (1- n) :initial-element sf))))))
               ((and (eq (car e) 'sext) (integerp (second e)) (< (second e) w-total)
                     (= (mod (second e) l) 0))
                (let ((a (split (third e))) (m (/ (second e) l)))
                  (when a
                    (let ((sf (w `(ash (sext ,l ,(w (nth (1- m) a))) ,(- l)))))
                      (append (subseq a 0 m) (make-list (- n m) :initial-element sf))))))
               ;; each limb folded at once (ZERO): a limb masked by 0 is 0, whatever its other operands'
               ;; limbs are, so a value's unrepresented upper limbs under a mask of low bits drop here
               ((member (car e) '(logand logior logxor))
                (let ((parts (mapcar #'split (cdr e))))
                  (when (every #'identity parts)
                    (loop for k below n
                          collect (zero (cons (car e) (mapcar (lambda (p) (nth k p)) parts)))))))
               ((eq (car e) 'lognot)
                (let ((a (split (second e))))
                  (and a (mapcar (lambda (limb) (w `(lognot ,limb))) a))))
               ((and (eq (car e) '+) (> (length e) 3))
                (split `(+ (+ ,(second e) ,(third e)) ,@(cdddr e))))
               ((and (eq (car e) '+) (= (length e) 3))
                (let ((a (split (second e))) (b (split (third e))))
                  (and a b (add2 a b))))
               ((and (eq (car e) '-) (= (length e) 2))
                (split `(- 0 ,(second e))))
               ((and (eq (car e) '-) (= (length e) 3))
                (let ((a (split (second e))) (b (split (third e))))
                  (and a b (sub2 a b))))
               ;; product: low limb is low product; for narrow operands (<= L bits, both signed
               ;; or both unsigned), limb 1 is the high limb of the L x L -> 2L product
               ((and (eq (car e) '*) (= (length e) 3))
                (let ((a (split (second e))) (b (split (third e)))
                      (na (narrow (second e))) (nb (narrow (third e))))
                  (when (and a b)
                    (let* ((al (w (first a))) (bl (w (first b)))
                           (lo (w `(* ,al ,bl)))
                           (signed-narrow (and (member na '(:sext :both)) (member nb '(:sext :both))
                                               (or (eq na :sext) (eq nb :sext))))
                           (unsigned-narrow (and (member na '(:zext :both)) (member nb '(:zext :both)))))
                      (cond
                        (signed-narrow
                         (let ((hi (w `(ash (wrap ,(* 2 l) (* (sext ,l ,al) (sext ,l ,bl))) ,(- l)))))
                           (if (= n 2)
                               (list lo hi)
                               (cons lo (cons hi (make-list (- n 2) :initial-element (w `(ash (sext ,l ,hi) ,sign-shift))))))))
                        (unsigned-narrow
                         (let ((hi (w `(ash (* ,al ,bl) ,(- l)))))
                           (if (= n 2)
                               (list lo hi)
                               (cons lo (cons hi (zeros (- n 2)))))))
                        (t (cons lo (make-list (1- n) :initial-element '(:none)))))))))
               ;; dynamic shift of an unsigned <= L-bit value by a count in [0, 2L-1] (e.g. SLW / SRW / SLLV / SRLV)
               ((and (eq (car e) 'ash) pow2-l (not (static-p (third e)))
                     (member (narrow (second e)) '(:zext :both))
                     (let ((amt (if (and (consp (third e)) (eq (car (third e)) '-) (= (length (third e)) 2))
                                    (second (third e)) (third e))))
                       (multiple-value-bind (lo hi) (const-range amt) (and lo (>= lo 0) (< hi (* 2 l))))))
                (let* ((right (and (consp (third e)) (eq (car (third e)) '-) (= (length (third e)) 2)))
                       (amt (if right (second (third e)) (third e)))
                       (a (split (second e))) (c (split amt)))
                  (when (and a c)
                    (multiple-value-bind (lo hi) (const-range amt)
                      (declare (ignore lo))
                      (let* ((cnt `(logand ,(w (first c)) ,(1- l)))
                             (shifted (w `(ash ,(w (first a)) ,(if right `(- ,cnt) cnt)))))
                        (cons (if (< hi l)
                                  shifted
                                  (w `(logand ,shifted ,(w `(- 0 (b2i (< ,(w (first c)) ,l)))))))
                              (if right (zeros (1- n)) (make-list (1- n) :initial-element '(:none)))))))))
               ;; static right shift of a signed <= L-bit value by [-(L-1), 0]
               ((and (eq (car e) 'ash) (static-p (third e)) (consp (second e)) (eq (car (second e)) 'sext)
                     (integerp (second (second e))) (<= (second (second e)) l)
                     (multiple-value-bind (lo hi) (const-range (third e)) (and lo (>= lo sign-shift) (<= hi 0))))
                (let ((a (split (second e))))
                  (when a
                    (let* ((lo (w `(ash (sext ,l ,(w (first a))) ,(third e))))
                           (sf (w `(ash (sext ,l ,lo) ,sign-shift))))
                      (cons lo (make-list (1- n) :initial-element sf))))))
               ;; general static shift
               ((and (eq (car e) 'ash) (static-p (third e)))
                (let* ((k (third e)) (y (second e))
                       (signed (and (consp y) (eq (car y) 'sext)))
                       (a (split y)))
                  (when a
                    (if (= n 2)
                        (destructuring-bind (al ah) (list (w (first a)) (w (second a)))
                          (let ((h (if signed `(sext ,l ,ah) ah)))
                            (flet ((case4 (left-lt left-ge right-gt right-le)
                                     (multiple-value-bind (lo hi) (shift-range k)
                                       (cond ((and lo (>= lo 0) (< hi l)) left-lt)
                                             ((and lo (>= lo l)) left-ge)
                                             ((and lo (> lo (- l)) (<= hi 0)) right-gt)
                                             ((and lo (<= hi (- l))) right-le)
                                             (t `(if (>= ,k 0)
                                                     (if (< ,k ,l) ,left-lt ,left-ge)
                                                     (if (> ,k ,(- l)) ,right-gt ,right-le)))))))
                              (list (case4 (w `(ash ,al ,k)) 0
                                           (w `(logior (ash ,al ,k) (ash ,ah (+ ,l ,k)))) (w `(ash ,h (+ ,l ,k))))
                                    (case4 (w `(logior (ash ,ah ,k) (ash ,al (- ,k ,l)))) (w `(ash ,al (- ,k ,l)))
                                           (w `(ash ,h ,k)) (w `(ash ,h ,(- l))))))))
                        (split-shift-n a k signed)))))
               ;; carry-out, borrow-out, and signed add-/sub-overflow [HD13 2-13, 2-16]
               ((and (eq (car e) 'carry-out) (member (second e) (list l w-total)))
                (destructuring-bind (bw a b &optional (c 0)) (cdr e)
                  (let* ((a1 `(wrap ,bw ,a)) (s1 `(wrap ,bw (+ ,a1 (wrap ,bw ,b)))))
                    (split (if (eql c 0)
                               `(b2i (< ,s1 ,a1))
                               `(logior (b2i (< ,s1 ,a1)) (b2i (< (wrap ,bw (+ ,s1 ,c)) ,s1))))))))
               ((and (eq (car e) 'borrow-out) (member (second e) (list l w-total)))
                (destructuring-bind (bw a b &optional (c 0)) (cdr e)
                  (let* ((a1 `(wrap ,bw ,a)) (b1 `(wrap ,bw ,b)) (d1 `(wrap ,bw (- ,a1 ,b1))))
                    (split (if (eql c 0)
                               `(b2i (< ,a1 ,b1))
                               `(logior (b2i (< ,a1 ,b1)) (b2i (< ,d1 (wrap ,bw ,c)))))))))
               ((and (eq (car e) 'add-overflow) (member (second e) (list l w-total)))
                (destructuring-bind (bw a b &optional (c 0)) (cdr e)
                  (let ((s `(wrap ,bw (+ ,a ,b ,c))))
                    (split `(bit-at (logand (logxor (wrap ,bw ,a) ,s) (logxor (wrap ,bw ,b) ,s)) ,(- bw 1))))))
               ((and (eq (car e) 'sub-overflow) (member (second e) (list l w-total)))
                (destructuring-bind (bw a b &optional (c 0)) (cdr e)
                  (let ((d `(wrap ,bw ,(if (eql c 0) `(- ,a ,b) `(- (- ,a ,b) ,c)))))
                    (split `(bit-at (logand (logxor (wrap ,bw ,a) (wrap ,bw ,b)) (logxor (wrap ,bw ,a) ,d)) ,(- bw 1))))))
               ((eq (car e) 'b2i)
                (let ((c (bool (second e)))) (and c (cons c (zeros (1- n))))))
               ((and (eq (car e) 'if) (= (length e) 4))
                (let ((a (split (third e))) (b (split (fourth e))))
                  (when (and a b)
                    (if (static-p (second e))
                        (mapcar (lambda (ak bk) `(if ,(second e) ,ak ,bk)) a b)
                        (let ((c (bool (second e))))
                          (and c (let ((pred (if (and (consp c) (eq (car c) 'b2i)) (second c) `(/= ,c 0))))
                                   (mapcar (lambda (ak bk) `(if ,pred ,ak ,bk)) a b))))))))
               ;; bit and field extraction / insertion within any single limb
               ((and (eq (car e) 'bit-at) (static-p (third e)))
                (let ((a (split (second e))) (k (third e)))
                  (when a
                    (loop for j below n
                          when (range-in k (* j l) (1- (* (1+ j) l)))
                            return (cons `(bit-at ,(w (nth j a)) ,(if (= j 0) k `(- ,k ,(* j l))))
                                         (zeros (1- n)))))))
               ((and (eq (car e) 'bit-field) (static-p (third e)) (static-p (fourth e)))
                (let ((a (split (second e))) (p (third e)) (fw (fourth e)))
                  (when a
                    (loop for j below n
                          when (if (= j 0)
                                   (range-in `(+ ,p ,fw) 0 l)
                                   (and (range-in p (* j l) (1- (* (1+ j) l)))
                                        (range-in `(+ ,p ,fw) (* j l) (* (1+ j) l))))
                            return (cons `(bit-field ,(w (nth j a)) ,(if (= j 0) p `(- ,p ,(* j l))) ,fw)
                                         (zeros (1- n)))))))
               ((and (eq (car e) 'ldb) (consp (second e)) (eq (car (second e)) 'byte))
                (split `(bit-field ,(third e) ,(third (second e)) ,(second (second e)))))
               ((and (eq (car e) 'dpb) (consp (third e)) (eq (car (third e)) 'byte)
                     (static-p (second (third e))) (static-p (third (third e))))
                (let ((v (split (second e))) (y (split (fourth e)))
                      (fw (second (third e))) (p (third (third e))))
                  (when (and v y)
                    (loop for j below n
                          when (if (= j 0)
                                   (range-in `(+ ,p ,fw) 0 l)
                                   (and (range-in p (* j l) (1- (* (1+ j) l)))
                                        (range-in `(+ ,p ,fw) (* j l) (* (1+ j) l))))
                            return (loop for i below n
                                         collect (if (= i j)
                                                     `(dpb ,(w (first v))
                                                           (byte ,fw ,(if (= j 0) p `(- ,p ,(* j l))))
                                                           ,(w (nth j y)))
                                                     (nth i y)))))))
               ;; lane-wise vector operations and static lane extract/insert
               ((and (eq (car e) 'vmap) (integerp (second e)) (> (second e) 0)
                     (consp (third e)) (eq (car (third e)) 'lambda)
                     (listp (second (third e)))
                     (= (length (second (third e))) (length (cdddr e)))
                     (null (cdddr (third e))))
                (let* ((lw (second e))
                       (params (second (third e)))
                       (body (third (third e)))
                       (args (cdddr e))
                       (arg-splits (mapcar #'split args)))
                  (when (and (every #'identity arg-splits) (not (wide-split-none-p arg-splits)))
                    (cond
                      ((and (<= lw l) (= (mod l lw) 0))
                       (let ((per (/ l lw)))
                         (loop for k below n
                               collect (if (= per 1)
                                           (let* ((lanes (mapcar (lambda (sa) (w (nth k sa))) arg-splits))
                                                  (sub (simp (sublis (mapcar #'cons params lanes) body))))
                                             (w sub))
                                           (let ((parts
                                                   (loop for j below per
                                                         for lanes = (mapcar
                                                                      (lambda (sa)
                                                                        (let ((ak (w (nth k sa))))
                                                                          (if (= j 0)
                                                                              (zero `(wrap ,lw ,ak))
                                                                              (zero `(wrap ,lw (ash ,ak ,(- (* j lw))))))))
                                                                      arg-splits)
                                                         for sub = (simp (sublis (mapcar #'cons params lanes) body))
                                                         collect (zero `(wrap ,lw ,sub)))))
                                             (w (cons 'logior
                                                      (loop for p in parts for j from 0
                                                            collect (if (= j 0) p `(ash ,p ,(* j lw)))))))))))
                      ((and (> lw l) (= (mod lw l) 0) (= (mod n (/ lw l)) 0)
                            (not (mentions-p body '(:reg :slot :rf))))
                       (let ((m (/ lw l)))
                         (loop for j below (/ n m)
                               for lane-env = (loop for p in params for sa in arg-splits
                                                    collect (cons p (subseq sa (* j m) (+ (* j m) m))))
                               for sub = (wide-split body :limb-width l :limbs m :reg-stride reg-stride
                                                          :reg-limb reg-limb :slot-limbs slot-limbs
                                                          :rf-limbs rf-limbs :slots slots :addr-slots addr-slots
                                                          :space-read space-read :drop-add-zero drop-add-zero
                                                          :env lane-env)
                               unless (and sub (not (wide-split-none-p sub))) do (return nil)
                                 append sub)))))))
               ((and (eq (car e) 'lane-le) (= (length e) 4)
                     (static-p (second e)) (static-p (fourth e)))
                (let ((lw (simp (second e))) (idx (simp (fourth e))))
                  (split `(bit-field ,(third e) ,(simp `(* ,lw ,idx)) ,lw))))
               ((and (eq (car e) 'set-lane-le) (= (length e) 5)
                     (static-p (second e)) (static-p (fourth e)))
                (let ((lw (simp (second e))) (idx (simp (fourth e))))
                  (split `(dpb ,(fifth e) (byte ,lw ,(simp `(* ,lw ,idx))) ,(third e)))))
               ;; limb-width rotate and byte swaps
               ((and (eq (car e) 'rotl) (eql (second e) l))
                (let ((a (split (third e))))
                  (and a (cons `(rotl ,l ,(w (first a)) ,(fourth e)) (zeros (1- n))))))
               ((and (eq (car e) 'bswap) (integerp (second e)) (<= (second e) l) (= (mod (second e) 8) 0))
                (let ((a (split (third e))))
                  (and a (cons `(bswap ,(second e) ,(zero `(wrap ,(second e) ,(first a)))) (zeros (1- n))))))
               ((and (eq (car e) 'bswap) (eql (second e) w-total) (= (mod l 8) 0))
                (let ((a (split (third e))))
                  (and a (loop for j from (1- n) downto 0 collect `(bswap ,l ,(w (nth j a)))))))
               ;; little-endian memory loads at a limb-width address
               ((and (eq (car e) 'le-mem) (integerp (second e)) (<= (second e) l))
                (let ((a (split (third e))))
                  (and a (cons `(le-mem ,(second e) ,(w (first a))) (zeros (1- n))))))
               ((and (eq (car e) 'le-mem) (integerp (second e)) (<= (second e) w-total)
                     (= (mod l 8) 0) (= (mod (second e) l) 0))
                (let ((a (split (third e))) (m (/ (second e) l)) (step (/ l 8)))
                  (when a
                    (let ((base (w (first a))))
                      (append (loop for j below m
                                    collect `(le-mem ,l ,(if (= j 0) base (w `(+ ,base ,(* j step))))))
                              (zeros (- n m)))))))
               ;; secondary-space loads (smem-read / host :space-read) at a limb-width address
               ((and (or (eq (car e) 'smem-read) (and space-read (eq (car e) space-read)))
                     (integerp (second e)) (integerp (fourth e)) (<= (fourth e) l)
                     (or (null (nthcdr 4 e)) (eq (fifth e) :le))
                     (<= (second e) l))
                (let ((a (split (third e))))
                  (when (and a (not (wide-split-none-p (first a))))
                    (cons `(,(car e) ,(second e) ,(w (first a)) ,(fourth e)) (zeros (1- n))))))
               ((and (or (eq (car e) 'smem-read) (and space-read (eq (car e) space-read)))
                     (integerp (second e)) (integerp (fourth e)) (<= (fourth e) l)
                     (or (null (nthcdr 4 e)) (eq (fifth e) :le))
                     (<= (second e) w-total) (= (mod l 8) 0) (= (mod (second e) l) 0))
                (let ((a (split (third e))) (m (/ (second e) l)) (step (/ l 8)))
                  (when (and a (not (wide-split-none-p (first a))))
                    (let ((base (w (first a))))
                      (append (loop for j below m
                                    collect `(,(car e) ,l ,(if (= j 0) base (w `(+ ,base ,(* j step)))) ,(fourth e)))
                              (zeros (- n m)))))))
               ;; no case here (GATHER-BITS): as another form that a rewrite says it is, no head TRIED twice on the way down
               ((not (member (car e) tried)) (push (car e) tried)
                (prog1 (some (lambda (r) (and (consp r) (not (eq (car r) (car e))) (split r))) (rewrites-of e)) (pop tried))))))
        (mapcar #'zero (split x)))))

  ;; ---- sign-extension proving and proof reconstruction -----------------------------

  (defun wide-sext-p (e &key (limb-width 32) (limbs 2) fields slots isa)
    "is every upper limb (1 .. LIMBS-1) of E equal to the sign extension of
     limb 0 for every value of the registers and fields (proved by SAT)?"
    (let* ((w-total (* limbs limb-width))
           (hi-w (* (1- limbs) limb-width)))
      (eq (car (prove-same `(wrap ,hi-w (ash (wrap ,w-total ,e) ,(- limb-width)))
                           `(wrap ,hi-w (ash (sext ,limb-width (wrap ,limb-width ,e)) ,(- limb-width)))
                           :fields fields :reg-width w-total :slots slots :isa isa))
          :proved)))

  (defun wide-reassemble (limb-exprs &optional (limb-width 32))
    "reconstruct the full (* (length LIMB-EXPRS) LIMB-WIDTH)-bit expression
     from LIMB-EXPRS (LSB-0) by shifting and ORing each wrapped limb."
    (if (null (cdr limb-exprs))
        `(wrap ,limb-width ,(first limb-exprs))
        `(logior (wrap ,limb-width ,(first limb-exprs))
                 ,@(loop for expr in (cdr limb-exprs) for k from 1
                         collect `(ash (wrap ,limb-width ,expr) ,(* k limb-width))))))

  (defun wide-reg-view (insn &key (limb-width 32) (limbs 2) (reg-stride 32)
                               reg-limb slots addr-slots hi-name)
    "((guest-leaf . reassembled-limbs) ...) for every register field of INSN
     and (when SLOTS is given) every state slot wider than LIMB-WIDTH bits:
     the SUBLIS view for SAT proofs of split plans."
    (let ((reg-fn (or reg-limb (lambda (f k) (wide-reg-limb f k reg-stride))))
          (hi-fn (or hi-name #'wide-hi-name)))
      (append
       (loop for f in (insn-fields insn)
             collect (cons (list :reg (first f))
                           (wide-reassemble
                            (loop for k below limbs collect (funcall reg-fn (first f) k))
                            limb-width)))
       (loop for (s . width) in slots
             when (> width limb-width)
               collect (cons (list :slot s)
                             (if (and addr-slots (member (symbol-name s) addr-slots :test #'string=))
                                 `(wrap ,limb-width (:slot ,s))
                                 (wide-reassemble
                                  (cons (list :slot s)
                                        (loop for k from 1 below limbs
                                              collect (list :slot (funcall hi-fn s k))))
                                  limb-width)))))))

  ;; ---- write splitting -------------------------------------------------------------

  (defun wide-sequential-guards (dest limb-exprs &key (reg-stride 32))
    "-> (values guards ok) under which committing LIMB-EXPRS of register DEST
     sequentially (limb 0, then limb 1, ...) gives the same result as reading
     all source registers beforehand: generates (/= dest f) whenever limb k
     reads limb j < k of f /= dest, and returns (values nil nil) when limb
     j < k of DEST itself (or an unknown :reg leaf) is read."
    (let ((guards nil) (ok t))
      (labels ((reg-limb-of (r)
                 (cond ((symbolp r) (values r 0))
                       ((and (consp r) (eq (car r) '+) (= (length r) 3))
                        (cond ((and (integerp (second r)) (symbolp (third r))
                                    (zerop (mod (second r) reg-stride)))
                               (values (third r) (floor (second r) reg-stride)))
                              ((and (integerp (third r)) (symbolp (second r))
                                    (zerop (mod (third r) reg-stride)))
                               (values (second r) (floor (third r) reg-stride)))))
                       (t nil)))
               (reads (x)
                 (let ((out nil))
                   (labels ((walk (y)
                              (cond ((atom y))
                                    ((eq (car y) 'quote))
                                    ((eq (car y) :reg)
                                     (multiple-value-bind (f j) (reg-limb-of (second y))
                                       (if f
                                           (pushnew (cons f j) out :test #'equal)
                                           (pushnew (cons :unknown 0) out :test #'equal))))
                                    (t (mapc #'walk (cdr y))))))
                     (walk x))
                   out)))
        (loop for x in limb-exprs for k from 0
              do (dolist (r (reads x))
                   (cond ((eq (car r) :unknown) (setq ok nil))
                         ((>= (cdr r) k))
                         ((eq (car r) dest) (setq ok nil))
                         (t (pushnew `(/= ,dest ,(car r)) guards :test #'equal))))))
      (and ok (values (nreverse guards) t))))

  (defun wide-gpr-writes (insn dest e &key (limb-width 32) (limbs 2) (reg-stride 32)
                                        reg-limb slot-limbs rf-limbs slots addr-slots
                                        space-read fields isa normalizer (allow-sext-then t)
                                        (drop-add-zero t))
    "split a guest GPR write DEST <- E into LIMBS host-width writes, returning
     (values writes guards); returns nil when WIDE-SPLIT cannot decompose E or
     sequential limb emission (> 2 limbs, not wide-sext-p) would clobber DEST
     before a later limb reads it. When ALLOW-SEXT-THEN is true and WIDE-SEXT-P
     proves the upper limbs equal the sign of limb 0, upper limbs are emitted as
     (:gpr-then ...) reading the committed low limb; otherwise for LIMBS > 2
     they are emitted as (:gpr-seq ...) with any needed (/= dest f) guards."
    (let ((parts (wide-split e :limb-width limb-width :limbs limbs :reg-stride reg-stride
                               :reg-limb reg-limb :slot-limbs slot-limbs :rf-limbs rf-limbs
                               :slots slots :addr-slots addr-slots :space-read space-read
                               :drop-add-zero drop-add-zero)))
      (when (and parts (not (wide-split-none-p parts)))
        (let* ((norm (or normalizer (lambda (expr) (wide-normal expr insn :limb-width limb-width))))
               (reg-fn (or reg-limb (lambda (f k) (wide-reg-limb f k reg-stride))))
               (sext (and allow-sext-then
                          (wide-sext-p e :limb-width limb-width :limbs limbs
                                         :fields fields :slots slots :isa isa)))
               (seq (and (> limbs 2) (not sext)))
               (lo-reg (funcall reg-fn dest 0))
               (sext-expr (and sext (funcall norm `(wrap ,limb-width (ash (sext ,limb-width (wrap ,limb-width ,lo-reg)) ,(- (1- limb-width)))))))
               (norm-parts (loop for k below limbs
                                 collect (funcall norm `(wrap ,limb-width ,(nth k parts))))))
          (multiple-value-bind (seq-guards seq-ok)
              (if seq
                  (wide-sequential-guards dest norm-parts :reg-stride reg-stride)
                  (values nil t))
            (when seq-ok
              (values
               (cons (cons (list :gpr (second lo-reg)) (first norm-parts))
                     (loop for k from 1 below limbs
                           for dst-k = (second (funcall reg-fn dest k))
                           collect (if sext
                                       (cons (list :gpr-then dst-k) sext-expr)
                                       (cons (list (if seq :gpr-seq :gpr) dst-k)
                                             (nth k norm-parts)))))
               seq-guards)))))))

  ;; ---- host-neutral proof and cross-ISA pairing ------------------------------------

  (defun wide-prove-split (expr limb-exprs &key (limb-width 32) reg-fields (reg-stride 32)
                                             reg-limb fields slots isa assume)
    "SAT-prove that LIMB-EXPRS (LSB-0, each LIMB-WIDTH bits) reassembled via
     WIDE-REASSEMBLE equal EXPR wrapped to (* (length LIMB-EXPRS) LIMB-WIDTH)
     bits, under the register view substituting each field in REG-FIELDS with
     its reassembled limbs."
    (let* ((limbs (length limb-exprs))
           (w-total (* limbs limb-width))
           (reg-fn (or reg-limb (lambda (f k) (wide-reg-limb f k reg-stride))))
           (view (loop for f in reg-fields
                       collect (cons (list :reg f)
                                     (wide-reassemble
                                      (loop for k below limbs collect (funcall reg-fn f k))
                                      limb-width))))
           (want `(wrap ,w-total ,(sublis view expr :test #'equal)))
           (got (wide-reassemble limb-exprs limb-width)))
      (prove-same want got :fields fields :reg-width limb-width :slots slots :assume assume :isa isa)))

  (defun wide-pair-tilings (guest host &key host-isa host-width limb-width limbs (reg-stride 32)
                                         reg-limb static-fields (allow-sext-then t))
    "cover every one-GPR-result instruction of wide DEFINSN guest GUEST on
     DEFINSN host table HOST (no pair file) by deriving (LIMB-WIDTH, LIMBS)
     from the guest and host GPR widths and splitting each result into N
     host-width limb plans. Returns ((name cost plans dest guards traps) ...),
     where PLANS is ((target . plan) ...) or nil when uncovered."
    (let* ((*guest-value-widths* t)
           (gw (or (host-gpr-width guest) 64))
           (hw (or host-width (and host-isa (host-gpr-width host-isa)) 32)))
      (multiple-value-bind (dl dn) (wide-limb-spec gw hw)
        (let* ((l (or limb-width dl))
               (n (or limbs dn))
               (all (funcall (host-entry host :tiles)))
               (safe (remove-if (lambda (tl) (getf tl :traps)) all))
               (out nil))
          (with-isel-host (host)
            (let ((*prove-isa* guest)
                  (*port-cover-memo* (or *port-cover-memo* (make-hash-table :test 'equal))))
              (dolist (insn (isa-insn-list guest) (nreverse out))
                (multiple-value-bind (dest e traps) (insn-pair-result insn)
                  (when (and e dest (symbolp dest))
                    (let* ((fields (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn)))
                           (*tile-source* (if traps (lambda () all) (lambda () safe)))
                           (*uwidth-leaf* (wide-uwidth insn l))
                           (*field-widths* (if static-fields fields *field-widths*)))
                      (multiple-value-bind (writes seq-guards)
                          (wide-gpr-writes insn dest e
                                           :limb-width l :limbs n :reg-stride reg-stride
                                           :reg-limb reg-limb :fields fields :isa guest
                                           :allow-sext-then allow-sext-then)
                        (if (null writes)
                            (push (list (insn-name insn) nil nil dest nil traps) out)
                            (let ((total-cost 0)
                                  (plans nil)
                                  (ok t))
                              (dolist (w writes)
                                (let ((kind (if (member (caar w) '(:gpr :gpr-then :gpr-seq)) :i64 (write-kind (car w)))))
                                  (multiple-value-bind (c p)
                                      (cover (cdr w) kind fields (make-hash-table :test 'equal))
                                    (if c
                                        (progn (incf total-cost c) (push (cons (car w) p) plans))
                                        (progn (setq ok nil) (return))))))
                              (push (list (insn-name insn)
                                          (and ok total-cost)
                                          (and ok (nreverse plans))
                                          dest
                                          (and ok (append (insn-pair-guards insn) seq-guards))
                                          traps)
                                    out))))))))))))))

  (defun prove-wide-pair (guest host tilings &key host-isa host-width limb-width limbs (reg-stride 32) reg-limb)
    "SAT-prove every covered instruction in TILINGS (from WIDE-PAIR-TILINGS)
     against GUEST's raw symexec writes with guest registers viewed as their
     reassembled limbs. Returns ((name status microseconds) ...)."
    (let* ((gw (or (host-gpr-width guest) 64))
           (hw (or host-width (and host-isa (host-gpr-width host-isa)) 32)))
      (multiple-value-bind (dl dn) (wide-limb-spec gw hw)
        (let ((l (or limb-width dl))
              (n (or limbs dn))
              (reg-fn (or reg-limb (lambda (f k) (wide-reg-limb f k reg-stride)))))
          (with-isel-host (host)
            (loop for (name cost plans dest) in tilings
                  when plans
                    collect (multiple-value-bind (r us)
                                (timed
                                  (let* ((insn (find-insn guest name))
                                         (ws (guest-writes insn (guest-assumptions insn) :traps t))
                                         (e (cdr (first ws)))
                                         (fields (guest-field-widths guest insn))
                                         (slots (guest-slots guest))
                                         (view (wide-reg-view insn :limb-width l :limbs n
                                                                   :reg-stride reg-stride :reg-limb reg-fn))
                                         (v (sublis view e :test #'equal))
                                         (limb-exprs nil)
                                         (err nil))
                                    (loop for (target . plan) in plans
                                          for p = (catch 'unprovable (host-plan-expr plan host))
                                          do (cond
                                               ((and (consp p) (eq (car p) :unsupported))
                                                (setq err p) (return))
                                               (t
                                                (let ((x (funcall (host-entry host :operand) :i64 p)))
                                                  (push (if (eq (car target) :gpr-then)
                                                            (subst `(wrap ,l ,v) (funcall reg-fn dest 0) x :test #'equal)
                                                            x)
                                                        limb-exprs)))))
                                    (if err
                                        err
                                        (prove-same `(wrap ,(* n l) ,v)
                                                    (wide-reassemble (nreverse limb-exprs) l)
                                                    :fields fields :reg-width l :slots slots :isa guest))))
                              (list name r us))))))))

  ) ; eval-when
