;;;; host-x86.lisp - what the x86 family's host layers share: x86-64 (x86.lisp) and IA-32 (i386.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Both hosts' forms are DEFX86 forms (src/isa/x86/defx86.lisp, one
;;;; description in two modes), so what reads a form, or an operand's view,
;;;; is written once here:
;;;;
;;;;  - flags: their names, an expression's free flags, what a form that
;;;;    sets them leaves in each (X86-FLAG-VALUES);
;;;;  - a producer's flags read by a consumer (SETcc, CMOVcc) as the
;;;;    canonical comparison of the producer's operands they equal
;;;;    (X86-CC-CANON: x86.lisp's header, "flags as tile operands");
;;;;  - an operand's views ((wrap 5 v), (sext 32 v), (logand v 31)) and
;;;;    the subjects they bind (X86-UNIFY-HOOK), and what a tile reads of an
;;;;    operand (MODULAR-WIDTH, SIGNED-ONLY-P);
;;;;  - the stores outside the ordering of ordinary ones, never selected.
;;;;
;;;; files.cmake loads it before the host layer of each ISA of the family
;;;; (XSPE_ISEL_FAMILY_<isa>, set by src/isa/i386/files.cmake).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defun x86-mem-operand-p (o)
    "can operand O be memory: an r/m that may be (:mem w), or memory only"
    (and (eq (second o) :rm)
         (or (eq (third o) 'isa.x86::mem) (getf (nthcdr 5 o) :mem))))

  (defun x86-mem-width (o) (or (getf (nthcdr 5 o) :mem) (fourth o)))

  (defparameter *x86-flag-names* '("CF" "OF" "SF" "ZF" "PF" "AF" "MVAL"))

  (defun x86-flag-p (x)
    (and (symbolp x) (member (symbol-name x) *x86-flag-names* :test #'string=)))

  (defun strip-operand-wraps (e ops)
    "drop (wrap w o) of an operand O where only its low w bits are used
     anyway (under a (wrap v ...), v <= w, through modular operations)"
    (labels ((walk (x m)
               (cond ((atom x) x)
                     ((and (eq (car x) 'wrap) (integerp (second x)) (symbolp (third x))
                           (member (third x) ops) m (<= m (second x)))
                      (third x))
                     ((and (eq (car x) 'wrap) (integerp (second x)))
                      (list 'wrap (second x) (walk (third x) (if m (min m (second x)) (second x)))))
                     ((member (car x) '(+ - * logand logior logxor lognot))
                      (cons (car x) (mapcar (lambda (y) (walk y m)) (cdr x))))
                     ((and (eq (car x) 'ash) (integerp (third x)) (>= (third x) 0))
                      (list 'ash (walk (second x) m) (third x)))
                     (t (cons (car x) (mapcar (lambda (y) (walk y nil)) (cdr x)))))))
      (walk e nil)))

  (defun x86-weakly-ordered-p (f)
    "a non-temporal or direct store (MOVNTI, MOVDIRI, ...): the same value,
     but outside the ordering of ordinary stores, which the semantics do not
     model; never selected"
    (let* ((n (symbol-name (isa.x86:x86f-name f)))
           ;; the VEX forms' names start with V (VMOVNTDQ)
           (n (if (and (> (length n) 5) (char= (char n 0) #\V) (string= (subseq n 1 6) "MOVNT")) (subseq n 1) n)))
      (or (and (>= (length n) 5) (string= (subseq n 0 5) "MOVNT"))
          (and (>= (length n) 7) (string= (subseq n 0 7) "MOVDIRI")))))

  (defun free-flags-p (e)
    (cond ((x86-flag-p e) t)
          ((consp e) (some #'free-flags-p e))
          (t nil)))

  (defun x86-flag-values (f)
    "-> alist flag symbol -> its expression over F's operand names"
    (let ((w (symexec (isa.x86:x86f-body f)
                      (mapcar (lambda (o) (cons (first o) (first o))) (isa.x86:x86f-operands f)))))
      (loop for (k . v) in w
            when (and (x86-flag-p k) (not (eq v :unknown))) collect (cons k v))))

  (defun x86-operand-value-range (o)
    "-> lo, hi of the values operand O's name stands for in a semantics body"
    (destructuring-bind (name role class width access &rest opts) o
      (declare (ignore name role access))
      (if (eq class 'isa.x86::imm)
          (if (member :sext opts)
              (values (- (ash 1 (1- width))) (1- (ash 1 (1- width))))
              (values 0 (1- (ash 1 width))))
          (values 0 (1- (ash 1 (min width 64)))))))

  (defun x86-cc-candidates (x y w)
    "canonical comparisons of operands X and Y read at width W"
    (let* ((a `(wrap ,w ,x)) (b `(wrap ,w ,y)) (sa `(sext ,w ,a)) (sb `(sext ,w ,b)) (ab `(logand ,a ,b)))
      (list `(< ,sa ,sb) `(<= ,sa ,sb) `(> ,sa ,sb) `(>= ,sa ,sb)
            `(< ,a ,b) `(<= ,a ,b) `(> ,a ,b) `(>= ,a ,b) `(= ,a ,b) `(/= ,a ,b)
            `(= ,ab 0) `(/= ,ab 0) `(< (sext ,w ,ab) 0) `(>= (sext ,w ,ab) 0)
            `(= (bit-at ,a (logand ,y ,(1- w))) 1) `(= (bit-at ,a (logand ,y ,(1- w))) 0))))

  (defun x86-cc-samples (o)
    "edge and random values for operand O"
    (multiple-value-bind (lo hi) (x86-operand-value-range o)
      (let ((w (fourth o)))
        (remove-if-not (lambda (v) (<= lo v hi))
                       (append (list 0 1 2 hi lo (ash hi -1) (1- (ash 1 (1- w))) (ash 1 (1- w)) (1+ (ash 1 (1- w)))
                                     (1- hi) (max lo -1))
                               (loop repeat 12 collect (+ lo (mod (rnd 64) (1+ (- hi lo))))))))))

  (defun x86-cc-seed (producer consumer)
    "RND's seed for the samples that tell what CONSUMER reads of PRODUCER's flags: from the two
     forms' names alone, so that the pair's tile does not depend on what ran before it, nor what
     runs after it on whether the tiles were made or loaded"
    (let ((s 12345))
      (dolist (n (list (symbol-name (isa.x86:x86f-name producer)) (symbol-name (isa.x86:x86f-name consumer))) s)
        (dotimes (i (length n))
          (setq s (mod (+ (* s 31) (char-code (char n i))) 2147483648))))))

  (defun x86-cc-canon (producer cond)
    "the canonical comparison of PRODUCER's operands that COND (over flag
     symbols) is once the producer's flags are put in, or nil"
    (let* ((ops (isa.x86:x86f-operands producer))
           (x (first (first ops))) (y (first (second ops)))
           (w (fourth (first ops)))
           (flags (x86-flag-values producer))
           (composed (sublis flags cond))
           (xs (x86-cc-samples (first ops))) (ys (x86-cc-samples (second ops)))
           (pairs nil))
      (when (and (not (free-flags-p composed)) (not (mentions-p composed '(:unknown))))
        (multiple-value-bind (lo hi) (x86-operand-value-range (second ops))
          (dolist (a xs)
            (dolist (b (cons a ys))
              (when (<= lo b hi) (push (cons a b) pairs)))))
        ;; the composed condition's value on each pair, once
        (let* ((fn (eval `(function (lambda (,x ,y) (if ,composed 1 0)))))
               (want (mapcar (lambda (p) (funcall fn (car p) (cdr p))) pairs)))
          (dolist (c (x86-cc-candidates x y w) nil)
            (let ((g (eval `(function (lambda (,x ,y) (if ,c 1 0))))))
              (when (loop for p in pairs for v in want
                          always (= v (funcall g (car p) (cdr p))))
                (return c))))))))

  (defun modular-only-p (var form &optional (max-width 64))
    "is every use of VAR in FORM under (wrap w ...) (w <= MAX-WIDTH) through
     + - *, the logic operations and left shifts only?"
    (labels ((walk (x modular)
               (cond ((eq x var) modular)
                     ((atom x) t)
                     ((and (eq (car x) 'wrap) (integerp (second x)) (<= (second x) max-width))
                      (walk (third x) t))
                     ((member (car x) '(+ - * logand logior logxor lognot))
                      (every (lambda (y) (walk y modular)) (cdr x)))
                     ((and (eq (car x) 'ash) (integerp (third x)) (>= (third x) 0))
                      (walk (second x) modular))
                     (t (every (lambda (y) (walk y nil)) (cdr x))))))
      (walk form nil)))

  (defun modular-width (var form)
    "w when every use of VAR in FORM is under a (wrap v ...), v <= w, through
     + - *, the logic operations and left shifts only (the largest such v);
     else nil"
    (let ((most 0))
      (labels ((walk (x m)
                 (cond ((eq x var) (if m (progn (setq most (max most m)) t) nil))
                       ((atom x) t)
                       ((and (eq (car x) 'wrap) (integerp (second x)))
                        (walk (third x) (if m (min m (second x)) (second x))))
                       ((member (car x) '(+ - * logand logior logxor lognot))
                        (every (lambda (y) (walk y m)) (cdr x)))
                       ((and (eq (car x) 'ash) (integerp (third x)) (>= (third x) 0))
                        (walk (second x) m))
                       (t (every (lambda (y) (walk y nil)) (cdr x))))))
        (and (walk form nil) (> most 0) most))))

  (defun signed-only-p (var w form)
    "is every use of VAR in FORM as (sext W VAR)?"
    (cond ((eq form var) nil)
          ((atom form) t)
          ((and (eq (car form) 'sext) (eql (second form) w) (eq (third form) var)) t)
          (t (every (lambda (y) (signed-only-p var w y)) (cdr form)))))

  (defun signed-64-only-p (var form) (signed-only-p var 64 form))

  (defun view-chain (p vars)
    "-> the views of a variable P is ((wrap k) (sext k) (logand m) ...,
     outermost first) and the variable, or nil"
    (let ((views nil))
      (loop
        (cond ((member p vars) (return (values (nreverse views) p)))
              ((and (consp p) (member (car p) '(wrap sext)) (= (length p) 3) (integerp (second p)))
               (push (list (car p) (second p)) views) (setq p (third p)))
              ((and (consp p) (eq (car p) 'logand) (= (length p) 3) (integerp (third p)) (> (third p) 0)
                    (= (logand (third p) (1+ (third p))) 0))
               (push (list 'logand (third p)) views) (setq p (second p)))
              (t (return nil))))))

  (defun view-maps-p (views l h lo hi)
    "do VIEWS (outermost first), applied to every value of [L, H], give
     exactly [LO, HI] (each one the identity or, for a wrap, a shift by its
     modulus)?"
    (let ((vs (reverse views)))
      (loop
        (when (null vs) (return (and (= l lo) (= h hi))))
        (let ((op (first (car vs))) (k (second (car vs))))
          ;; (sext k (wrap k x)) is x on the signed k-bit range
          (when (and (eq op 'wrap) (equal (second vs) (list 'sext k)))
            (setq op 'sext vs (cdr vs)))
          (case op
            (sext (unless (and (>= l (- (ash 1 (1- k)))) (< h (ash 1 (1- k)))) (return nil)))
            (logand (unless (and (>= l 0) (<= h k)) (return nil)))
            (wrap (cond ((and (>= l 0) (< h (ash 1 k))))
                        ((and (< h 0) (>= l (- (ash 1 k)))) (incf l (ash 1 k)) (incf h (ash 1 k)))
                        (t (return nil)))))
          (setq vs (cdr vs))))))

  (defun x86-unify-hook (pattern subject vars bindings)
    "an operand under views ((sext 32 v), (wrap 5 v), (logand v 31) ...)
     binds a subject that fits them: one known to fit (wrap k v)'s k bits,
     or a static value the views give back (a negative immediate for a
     wrapped one: (wrap 64 (sext 8 v)) binds 2^64 - 4 as -4)"
    (multiple-value-bind (views var) (view-chain pattern vars)
      (cond ((and (consp pattern) (eq (car pattern) '-) (= (length pattern) 2) (static-p subject))
             ;; a negated operand ((- (logand count 31)), a right shift)
             ;; binds the negated value
             (x86-unify-hook (second pattern) (simp `(- ,subject)) vars bindings))
            ((and (consp pattern) (eq (car pattern) '*) (= (length pattern) 3) (integerp subject))
             ;; a scaled immediate ((* (wrap 2 imm) 32), PEXTRD/PINSRD lane index)
             (cond ((and (integerp (third pattern)) (> (third pattern) 0) (zerop (mod subject (third pattern))))
                    (x86-unify-hook (second pattern) (floor subject (third pattern)) vars bindings))
                   ((and (integerp (second pattern)) (> (second pattern) 0) (zerop (mod subject (second pattern))))
                    (x86-unify-hook (third pattern) (floor subject (second pattern)) vars bindings))
                   (t :none)))
            ((or (null views) (assoc var bindings)) :none)
            ((and (= (length views) 1) (eq (car (first views)) 'wrap) (not (static-p subject))
                  (uwidth subject) (<= (uwidth subject) (second (first views))))
             (acons var subject bindings))
            ;; (logand v 2^k-1) (a shift count read modulo 2^k): a value of k
            ;; bits, or the register whose low k bits the subject is
            ((and (= (length views) 1) (eq (car (first views)) 'logand) (not (static-p subject)))
             (let ((k (integer-length (second (first views)))))
               (cond ((and (consp subject) (eq (car subject) 'wrap) (eql (second subject) k)
                           (uwidth (third subject)) (<= (uwidth (third subject)) 64))
                      (acons var (third subject) bindings))
                     ((and (consp subject) (eq (car subject) 'bit-field) (eql (third subject) 0)
                           (eql (fourth subject) k) (uwidth (second subject)) (<= (uwidth (second subject)) 64))
                      (acons var (second subject) bindings))
                     ((and (uwidth subject) (<= (uwidth subject) k)) (acons var subject bindings))
                     (t :none))))
            ((static-p subject)
             (multiple-value-bind (lo hi) (const-range subject)
               (cond ((null lo) :none)
                     ((view-maps-p views lo hi lo hi) (acons var subject bindings))
                     ((and (eq (car (first views)) 'wrap)
                           (let ((m (ash 1 (second (first views)))))
                             (view-maps-p views (- lo m) (- hi m) lo hi)))
                      (acons var `(- ,subject ,(ash 1 (second (first views)))) bindings))
                     (t :none))))
            (t :none)))))
