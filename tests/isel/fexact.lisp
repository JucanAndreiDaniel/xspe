;; The float exact cases (src/isel/fexact.lisp): the facts read off the SPU's widened single,
;; the identities offered only where their conditions hold, and each identity checked on
;; sampled operands in every mode against the reference primitives, with the conditions
;; shown to be needed (the same rule on operands that break them differs).
(in-package :isel)

(defparameter *wide-x* (macroexpand-1 '(isa.spu::spu-wide x)))
(defparameter *wide-y* (macroexpand-1 '(isa.spu::spu-wide y)))

;; 1. the facts of a widened single: 29 trailing zero fraction bits, exponents 896..1151
(let ((*print-pretty* nil))
  (format t "widened single: ~S~%" (multiple-value-list (double-facts *wide-x*)))
  (format t "a plain double: ~S~%" (multiple-value-list (double-facts 'd)))
  (format t "product of widened singles exact: ~A; of plain doubles: ~A~%"
          (and (fexact-product *wide-x* *wide-y*) t) (and (fexact-product 'd 'e) t))
  (format t "alternatives of a product rounded toward zero:~%  ~S~%"
          (fexact-alternatives `(fmul :f64 :rtz ,*wide-x* ,*wide-y*)))
  (format t "  of plain doubles: ~S~%" (fexact-alternatives '(fmul :f64 :rtz d e)))
  (format t "a sum rounded toward zero has ~D alternative; rounded down ~D (rdn's -0 of x + -x)~%"
          (length (fexact-alternatives `(fadd :f64 :rtz ,*wide-x* ,*wide-y*)))
          (length (fexact-alternatives `(fadd :f64 :rdn ,*wide-x* ,*wide-y*)))))

;; 2. sampled checks: SPU singles, half of them at the edges of the extended range
(defun rbit ()
  ;; a coin from the generator's top bit: its low bits have short periods
  ;; (bit 0 alternates), so (rnd 1) would give every sample of a sequence one sign
  (ash (rnd 31) -30))

(defun sample-single ()
  (let ((e (if (= (rbit) 0) (nth (rnd 3) '(0 1 2 127 128 253 254 255)) (rnd 8)))
        (f (if (= (rbit) 0) (nth (rnd 2) '(0 1 #x7FFFFF #x400000)) (rnd 23))))
    (logior (ash (rbit) 31) (ash e 23) f)))

(defun sample-double ()
  ;; a finite binary64 of any exponent but the top ones (no infinities or NaNs)
  (logior (ash (rbit) 63) (ash (mod (rnd 11) 2040) 52) (rnd 52)))

(defun count-differences (a b pairs vars)
  "how many of PAIRS (values of VARS) give A and B different bits"
  (let ((fa (eval `(function (lambda ,vars ,a)))) (fb (eval `(function (lambda ,vars ,b)))) (n 0))
    (dolist (p pairs n)
      (unless (= (funcall fa (car p) (cdr p)) (funcall fb (car p) (cdr p))) (incf n)))))

(let ((singles (loop repeat 300 collect (cons (sample-single) (sample-single))))
      (doubles (loop repeat 300 collect (cons (sample-double) (sample-double)))))
  ;; the samples' signs, so a generator that gives one sign shows
  (format t "negative samples: ~D and ~D of 300 singles, ~D and ~D of 300 doubles~%"
          (count-if (lambda (p) (logbitp 31 (car p))) singles) (count-if (lambda (p) (logbitp 31 (cdr p))) singles)
          (count-if (lambda (p) (logbitp 63 (car p))) doubles) (count-if (lambda (p) (logbitp 63 (cdr p))) doubles))
  (dolist (rm '(:rtz :rup :rdn :rne))
    (format t "product in ~(~A~) = in rne, widened singles: ~D of 300 differ~%" rm
            (count-differences `(fmul :f64 ,rm ,*wide-x* ,*wide-y*) `(fmul :f64 :rne ,*wide-x* ,*wide-y*)
                               singles '(x y))))
  (format t "  plain doubles, toward zero (the condition broken): ~D of 300 differ~%"
          (count-differences '(fmul :f64 :rtz d e) '(fmul :f64 :rne d e) doubles '(d e)))
  (dolist (rm '(:rtz :rup))
    (format t "sum in ~(~A~) = TwoSum's step, widened singles: ~D of 300 differ~%" rm
            (count-differences `(fadd :f64 ,rm ,*wide-x* ,*wide-y*) (fexact-step-sum *wide-x* *wide-y* rm)
                               singles '(x y))))
  (format t "  the step toward +inf used for toward zero (wrong): ~D of 300 differ~%"
          (count-differences `(fadd :f64 :rtz ,*wide-x* ,*wide-y*) (fexact-step-sum *wide-x* *wide-y* :rup)
                             singles '(x y)))
  (format t "  no step at all (wrong): ~D of 300 differ~%"
          (count-differences `(fadd :f64 :rtz ,*wide-x* ,*wide-y*) `(fadd :f64 :rne ,*wide-x* ,*wide-y*)
                             singles '(x y))))

;; 3. the cases the x86 float lanes use: a fused multiply-add of an exact product is
;; the sum of that product; a difference is the sum of the negated subtrahend; the
;; sign-bit spellings of a sign, a zero test and an order; the facts of an exact product
(defparameter *wide-z* (macroexpand-1 '(isa.spu::spu-wide z)))

(defun count-differences-n (a b tuples vars)
  "how many of TUPLES (values of VARS) give A and B different values"
  (let ((fa (eval `(function (lambda ,vars ,a)))) (fb (eval `(function (lambda ,vars ,b)))) (n 0))
    (dolist (p tuples n)
      (unless (eql (apply fa p) (apply fb p)) (incf n)))))

(defun low-zero-count (x) (if (= x 0) 52 (min 52 (1- (integer-length (logand x (- x)))))))

(let* ((*print-pretty* nil)
       (triples (loop repeat 300 collect (list (sample-single) (sample-single) (sample-single))))
       (dtriples (loop repeat 300 collect (list (sample-double) (sample-double) (sample-double))))
       (fma `(ffma :f64 :rtz ,*wide-x* ,*wide-y* ,*wide-z*))
       (alt (fexact-alternatives fma)))
  (format t "a fused multiply-add of widened singles has ~D alternative: ~S~%"
          (length alt) (and alt (list (car (first alt)) (car (fourth (first alt))))))
  (dolist (rm '(:rtz :rup :rdn :rne))
    (format t "fused multiply-add in ~(~A~) = the sum of the product, widened singles: ~D of 300 differ~%" rm
            (count-differences-n `(ffma :f64 ,rm ,*wide-x* ,*wide-y* ,*wide-z*)
                                 (first (fexact-alternatives `(ffma :f64 ,rm ,*wide-x* ,*wide-y* ,*wide-z*)))
                                 triples '(x y z))))
  (format t "  plain doubles (the condition broken): ~D alternatives; the same rule differs on ~D of 300~%"
          (length (fexact-alternatives '(ffma :f64 :rtz d e g)))
          (count-differences-n '(ffma :f64 :rtz d e g) '(fadd :f64 :rtz (fmul :f64 :rne d e) g) dtriples '(d e g)))
  (dolist (rm '(:rtz :rup :rdn))
    (format t "difference in ~(~A~) = the sum of the negated subtrahend, plain doubles: ~D of 300 differ~%" rm
            (count-differences-n `(fsub :f64 ,rm d e) (first (fexact-alternatives `(fsub :f64 ,rm d e)))
                                 dtriples '(d e g))))
  (format t "  the sum of the subtrahend itself (wrong): ~D of 300 differ~%"
          (count-differences-n '(fsub :f64 :rtz d e) '(fadd :f64 :rtz d e) dtriples '(d e g)))
  ;; the sign-bit spellings, on doubles with zeros among them
  (let ((ds (loop repeat 300 collect (list (if (= (rnd 2) 0) (ash (rbit) 63) (sample-double))
                                           (if (= (rnd 2) 0) (ash (rbit) 63) (sample-double)) 0)))
        (wx `(wrap 63 ,*wide-x*)) (wy `(wrap 63 ,*wide-y*)))
    (format t "sign = bit 63: ~D of 300 differ; zero test = the magnitude bits zero: ~D of 300 differ~%"
            (count-differences-n '(fsign :f64 d) (first (fexact-alternatives '(fsign :f64 d))) ds '(d e g))
            (count-differences-n '(b2i (fzero-p :f64 d)) `(b2i ,(first (fexact-alternatives '(fzero-p :f64 d))))
                                 ds '(d e g)))
    (format t "order of two widened singles' magnitudes = their patterns' order: ~D alternative, ~D of 300 differ~%"
            (length (fexact-alternatives `(flt :f64 ,wx ,wy)))
            (count-differences-n `(flt :f64 ,wx ,wy) (first (fexact-alternatives `(flt :f64 ,wx ,wy)))
                                 triples '(x y z)))
    (format t "  of signed doubles (the condition broken): ~D alternatives; the patterns' order differs on ~D of 300~%"
            (length (fexact-alternatives '(flt :f64 d e)))
            (count-differences-n '(flt :f64 d e) '(b2i (< d e)) ds '(d e g)))
    ;; any two patterns that are no NaN, by their order keys: the signed widened singles
    ;; (the facts allow it), and the rule itself on signed doubles and zeros of both signs
    (dolist (op '(flt fle feq))
      (format t "~(~A~) of signed widened singles by order keys: ~D alternative, ~D of 300 differ; of doubles: ~D of 300 differ~%"
              op (length (fexact-alternatives `(,op :f64 ,*wide-x* ,*wide-y*)))
              (count-differences-n `(,op :f64 ,*wide-x* ,*wide-y*) (first (fexact-alternatives `(,op :f64 ,*wide-x* ,*wide-y*)))
                                   triples '(x y z))
              (count-differences-n `(,op :f64 d e)
                                   `(b2i (,(ecase op (flt '<) (fle '<=) (feq '=)) ,(fkey 'd) ,(fkey 'e)))
                                   ds '(d e g))))
    (format t "  the patterns as two's complement integers, no key (wrong): ~D of 300 differ~%"
            (count-differences-n '(flt :f64 d e) '(b2i (< (sext 64 d) (sext 64 e))) ds '(d e g)))
    ;; a signed word converted, by the magic number
    (let ((words (loop repeat 300 collect (list (if (= (rnd 2) 0) (nth (rnd 2) '(0 1 #x7FFFFFFF #x80000000)) (rnd 32)) 0 0))))
      (format t "a signed word converted = by its offset fraction: ~D alternative, ~D of 300 differ~%"
              (length (fexact-alternatives '(int-to-f :f64 :rne (sext 32 d))))
              (count-differences-n '(int-to-f :f64 :rne (sext 32 d)) (first (fexact-alternatives '(int-to-f :f64 :rne (sext 32 d))))
                                   words '(d e g)))
      (format t "  a signed word without the 2^31 offset (wrong): ~D of 300 differ~%"
              (count-differences-n '(int-to-f :f64 :rne (sext 32 d))
                                   '(fsub :f64 :rne (logior (wrap 32 d) #x4330000000000000) #x4330000000000000)
                                   words '(d e g))))
    ;; a widened single scaled and truncated to a word, signed and unsigned, by the magic number
    (dolist (b '((#x-80000000 #x7FFFFFFF) (0 #xFFFFFFFF)))
      (let ((e `(fcvt-to-int :f64 :rtz (fmul :f64 :rne ,*wide-x* ,(ash (+ 1023 20) 52)) ,@b)))
        (format t "truncation to [~D, ~D] by the magic number: ~D alternative, ~D of 300 differ; as a word: ~D of 300 differ~%"
                (first b) (second b) (length (fexact-alternatives e))
                (count-differences-n e (first (fexact-alternatives e)) triples '(x y z))
                (count-differences-n `(wrap 32 ,e) (first (fexact-alternatives `(wrap 32 ,e))) triples '(x y z)))))
    (let ((e `(fcvt-to-int :f64 :rtz (fmul :f64 :rne ,*wide-x* ,(ash (+ 1023 20) 52)) #x-80000000 #x7FFFFFFF)))
      (format t "  rounded to nearest, no step toward zero (wrong): ~D of 300 differ~%"
              (count-differences-n e `(let ((d (fmul :f64 :rne ,*wide-x* ,(ash (+ 1023 20) 52))))
                                       (if (= (fle :f64 ,(integer-double-bits #x80000000) d) 1) #x7FFFFFFF
                                           (if (= (fle :f64 d ,(integer-double-bits #x-80000001)) 1) #x-80000000
                                               (sext 64 (wrap 64 (- (fadd :f64 :rne d #x4338000000000000) #x4338000000000000))))))
                                   triples '(x y z)))))
  ;; the facts of an exact product, against the products themselves
  (multiple-value-bind (z lo hi) (double-facts `(fmul :f64 :rtz ,*wide-x* ,*wide-y*))
    (let ((fp (eval `(function (lambda (x y) (fmul :f64 :rne ,*wide-x* ,*wide-y*))))) (bad 0))
      (dolist (p triples)
        (let ((v (funcall fp (first p) (second p))))
          (unless (or (= (ldb (byte 63 0) v) 0)
                      (and (>= (low-zero-count (ldb (byte 52 0) v)) z) (<= lo (ldb (byte 11 52) v) hi)))
            (incf bad))))
      (format t "product of widened singles: ~D trailing zeros, exponents ~D..~D; ~D of 300 products outside~%"
              z lo hi bad))))

;; 4. the prover's floats (src/isel/prove.lisp): an IEEE operation is a function of its
;; operands' bits (equal operands, swapped ones for a product, give equal results), its
;; result free when an operand is not finite, and the guest is spelled by the exact
;; cases first; each wrong question must be refuted
(let ((*print-pretty* nil) (singles '((x . 32) (y . 32) (z . 32))) (doubles '((d . 64) (e . 64)))
      (finite '(and (/= (bit-field d 52 11) 2047) (/= (bit-field e 52 11) 2047))))
  (flet ((show (what r) (format t "~A: ~(~S~)~%" what (if (eq (car r) :refuted) :refuted r))))
    (show "a product of widened singles toward zero = to nearest even"
          (prove-same `(fmul :f64 :rtz ,*wide-x* ,*wide-y*) `(fmul :f64 :rne ,*wide-x* ,*wide-y*) :fields singles))
    (show "  its operands swapped"
          (prove-same `(fmul :f64 :rtz ,*wide-x* ,*wide-y*) `(fmul :f64 :rne ,*wide-y* ,*wide-x*) :fields singles))
    (show "  a sum for the product (wrong)"
          (prove-same `(fmul :f64 :rtz ,*wide-x* ,*wide-y*) `(fadd :f64 :rne ,*wide-x* ,*wide-y*) :fields singles))
    (show "  of plain doubles (wrong: not exact)"
          (prove-same '(fmul :f64 :rtz d e) '(fmul :f64 :rne d e) :fields doubles))
    (show "one product of plain doubles against itself (an operand may not be finite)"
          (prove-same '(fmul :f64 :rne d e) '(fmul :f64 :rne d e) :fields doubles))
    (show "  finite operands assumed"
          (prove-same '(fmul :f64 :rne d e) '(fmul :f64 :rne d e) :fields doubles :assume finite))
    (show "a fused multiply-add of widened singles = the sum of the product"
          (prove-same `(ffma :f64 :rtz ,*wide-x* ,*wide-y* ,*wide-z*)
                      `(fadd :f64 :rtz (fmul :f64 :rne ,*wide-x* ,*wide-y*) ,*wide-z*) :fields singles))
    (show "a difference = the sum of the negated subtrahend"
          (prove-same '(fsub :f64 :rne d e) '(fadd :f64 :rne d (fneg :f64 e)) :fields doubles :assume finite))
    (show "  of the subtrahend itself (wrong)"
          (prove-same '(fsub :f64 :rne d e) '(fadd :f64 :rne d e) :fields doubles :assume finite))))

;; 5. a value a LET names is read as the value written in place. The cover reads a guest's
;; lane as one tree with no names; the prover meets the same lane with its LETs (a narrowing's
;; double, VMAP's lane variable). Every fact must give both the same answer, or the prover
;; spells the guest otherwise than the plan was made and refutes a plan that is right: an
;; order of a named quotient left a free function where the plan compares integers, and the
;; magic-number sum of a named word left free where the plan's product needs it finite.
(let* ((*print-pretty* nil) (singles '((x . 32)))
       (one #x3FF0000000000000) (magic #x4330000000000000)
       (quotient `(fdiv :f64 :rtz ,one ,*wide-x*))
       (narrow (macroexpand-1 '(isa.spu::spu-narrow d))))
  (labels ((show (what r) (format t "~A: ~(~S~)~%" what (if (eq (car r) :refuted) :refuted r)))
           ;; a narrowing of D as symexec hands it over (a magnitude is the sign cleared),
           ;; D a name or a form written in place
           (narrowing (d &optional (x narrow))
             (cond ((eq x 'd) d)
                   ((atom x) x)
                   ((equal x '(fabs :f64 d)) `(wrap 63 ,d))
                   (t (mapcar (lambda (y) (narrowing d y)) x))))
           (named (form) `(let ((d ,form)) ,(narrowing 'd))))
    ;; the facts, asked of the name and of the form
    (let ((*fexact-bindings* (list (list* 'd quotient nil))))
      (format t "a quotient no NaN: in place ~A, by its name ~A; its magnitude ordered by keys: in place ~D alternative, by its name ~D~%"
              (and (fnonnan-p quotient) t) (and (fnonnan-p 'd) t)
              (length (fexact-alternatives `(flt :f64 (wrap 63 ,quotient) ,isa.spu::+smin-d+)))
              (length (fexact-alternatives `(flt :f64 (wrap 63 d) ,isa.spu::+smin-d+)))))
    (let ((*fexact-bindings* (list (list* 'v '(lane 32 r 0) nil))))
      (format t "a word's magic-number pattern: facts in place ~S, by its name ~S~%"
              (multiple-value-list (double-facts `(logior (wrap 32 x) ,magic)))
              (multiple-value-list (double-facts `(logior v ,magic)))))
    ;; a name is its form where the form stands: d names a widened single outside (finite);
    ;; inside, a d bound to 1 divided by that d (an infinity when it is zero, never a NaN)
    (let* ((outer (list (list* 'd *wide-x* nil)))
           (*fexact-bindings* (cons (list* 'd `(fdiv :f64 :rne ,one d) outer) outer)))
      (format t "a name bound to a form of the outer name: finite ~A (the outer one alone: ~A), no NaN ~A~%"
              (and (fexact-finite-p 'd) t) (let ((*fexact-bindings* outer)) (and (fexact-finite-p 'd) t))
              (and (fnonnan-p 'd) t)))
    ;; one reading for every fact (FEXACT-FORM, FEXACT-SIGN): a sign cleared or flipped in each
    ;; of its spellings, of the quotient in place and by its name; a constant by a name; the
    ;; low zero bits, the range and the width of what a name names, a name's name too
    (let ((*fexact-bindings* (list (list* 'd quotient nil))) (m (1- (ash 1 63))) (top (ash 1 63)))
      (format t "no NaN, the sign cleared or flipped:~{ ~A~}~%"
              (loop for q in (list quotient 'd)
                    append (loop for e in (list `(fabs :f64 ,q) `(wrap 63 ,q) `(logand ,q ,m) `(logand ,m ,q)
                                                `(fneg :f64 ,q) `(logxor ,q ,top) `(logxor ,top ,q))
                                 collect (if (fnonnan-p e) "T" "NIL"))))
      (format t "  ordered by keys under each: ~{~D~^ ~} alternative~%"
              (loop for e in (list `(fabs :f64 d) `(wrap 63 d) `(logand ,m d) `(fneg :f64 d))
                    collect (length (fexact-alternatives `(flt :f64 ,e ,isa.spu::+smin-d+))))))
    (let* ((names (list (list* 'k one nil)))
           (*fexact-bindings* (cons (list* 'c 'k names) names)))
      (format t "a quotient of a constant by its name's name: no NaN ~A, ~D alternative toward zero~%"
              (and (fnonnan-p `(fdiv :f64 :rne c ,*wide-x*)) t)
              (length (fexact-alternatives `(fdiv :f64 :rtz c ,*wide-x*)))))
    (let* ((n1 (list (list* 'w '(lane 32 r 0) nil)))
           (n2 (cons (list* 'f '(ash w 29) n1) n1))
           (*fexact-bindings* (cons (list* 'e '(+ (bit-field w 23 8) 896) n2) n2))
           (*field-widths* '((w . 5))))
      ;; (w is a field's name too, 5 bits wide: the variable is not the field)
      (format t "named parts of a pattern: low zero bits ~D, width ~S, an exponent's range ~S, the word's ~S, facts ~S~%"
              (low-zero-bits 'f) (fexact-int-width '(logior f 1))
              (multiple-value-list (fexact-range 'e)) (multiple-value-list (fexact-range 'w))
              (multiple-value-list (double-facts '(logior (ash e 52) (wrap 52 f))))))
    ;; the prover's two readings of one lane: the guest's with its LET, the plan's in place
    (show "1/x toward zero narrowed, its double named = written in place"
          (prove-same (named quotient) (narrowing quotient) :fields singles))
    (show "  the quotient to nearest even, no step toward zero (wrong)"
          (prove-same (named quotient) (narrowing `(fdiv :f64 :rne ,one ,*wide-x*)) :fields singles))
    (show "  the square root's quotient for it (wrong)"
          (prove-same (named quotient)
                      (narrowing `(fdiv :f64 :rtz ,one (fsqrt :f64 :rne (wrap 63 ,*wide-x*)))) :fields singles))
    (show "an unsigned word converted and narrowed, the word named = written in place"
          (prove-same `(let ((v (wrap 32 x))) ,(named `(fmul :f64 :rne (int-to-f :f64 :rne v) ,one)))
                      (narrowing `(fmul :f64 :rne (int-to-f :f64 :rne (wrap 32 x)) ,one)) :fields singles))
    (show "  the signed conversion for it (wrong)"
          (prove-same `(let ((v (wrap 32 x))) ,(named `(fmul :f64 :rne (int-to-f :f64 :rne v) ,one)))
                      (narrowing `(fmul :f64 :rne (int-to-f :f64 :rne (sext 32 (wrap 32 x))) ,one)) :fields singles))
    ;; the narrowing as the description writes it (a magnitude by fabs), named and in place
    (show "1/x toward zero narrowed as written (fabs), its double named = written in place"
          (prove-same `(isa.spu::spu-narrow ,quotient) (subst quotient 'd narrow) :fields singles))
    (show "  the quotient to nearest even, no step toward zero (wrong)"
          (prove-same `(isa.spu::spu-narrow ,quotient) (subst `(fdiv :f64 :rne ,one ,*wide-x*) 'd narrow) :fields singles))))

;; 6. a counterexample that reads a float application the other side has no pair for says so.
;; Such a value is free in the prover's model (no constraint ties it to the other side or to
;; IEEE 754), so the refutation may be the model's and not the machine's: an order of two
;; doubles left a function on one side and compared by keys on the other is refuted, though the
;; two are equal (part 3 samples it). A refutation whose applications all have their pair, and
;; a proof, carry no such line.
(let ((*print-pretty* nil) (doubles '((d . 64) (e . 64)))
      (finite '(and (/= (bit-field d 52 11) 2047) (/= (bit-field e 52 11) 2047))))
  (flet ((unpaired (r) (and (eq (car r) :refuted) (getf (cddr r) :unpaired))))
    (let ((free (prove-same '(fmul :f64 :rne d e) `(b2i (< ,(fkey 'd) ,(fkey 'e))) :fields doubles :assume finite))
          (paired (prove-same '(fmul :f64 :rne d e) '(logxor (fmul :f64 :rne d e) 1) :fields doubles :assume finite))
          (wrong (prove-same '(fsub :f64 :rne d e) '(fadd :f64 :rne d e) :fields doubles :assume finite))
          (proved (prove-same '(fmul :f64 :rne d e) '(fmul :f64 :rne e d) :fields doubles :assume finite)))
      (format t "a product against an integer comparison: ~(~A~), unpaired ~S~%" (car free) (unpaired free))
      (format t "a product against itself with a bit flipped (wrong, every application paired): ~(~A~), unpaired ~S~%"
              (car paired) (unpaired paired))
      (format t "a difference against the sum (wrong, each side's sum on other operands): ~(~A~), unpaired ~S~%"
              (car wrong) (and (unpaired wrong) (list (first (unpaired wrong)) (second (unpaired wrong))
                                                      (fourth (unpaired wrong)) (fifth (unpaired wrong)))))
      (format t "a product against its operands swapped: ~(~A~), unpaired ~S~%" (car proved) (getf (cdr proved) :unpaired))
      ;; the line a report prints (the counterexample left out here: the solver's choice)
      (format t "~A~%" (float-unpaired-text (list 1 1 1 0 0 0)))
      (prove-report "the report's rows" (list (list "paired" (list :refuted nil) 0)
                                               (list "free" (list :refuted nil :unpaired (list 2 4 1 0 3 0)) 0))))))
