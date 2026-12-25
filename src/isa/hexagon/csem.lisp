;;;; csem.lisp - the meaning of the semantics' C: types, conversions, statements, the f-macros' dispatch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; gen/insns.lisp gives each instruction's semantics as the tree of its C
;;;; (Qualcomm's idef text, which tools/isagen/hexagon.lisp reads; the tree's forms:
;;;; tools/isagen/hexagon.lisp). This file gives that C its meaning at transpile
;;;; time: CS-LOWER turns a tree into a body in the core vocabulary. It
;;;; follows C99's rules for the integers the semantics use [C99]:
;;;;
;;;;   types        :s8 :u8 :s16 :u16 :s32 :u32 :s64 :u64 :s128 :u128 (and
;;;;                :f32 :f64, which the float macros use); int is :s32
;;;;   promotion    a type narrower than int is int (6.3.1.1)
;;;;   conversions  the usual arithmetic conversions of two operands
;;;;                (6.3.1.8): the wider, and at one width the unsigned
;;;;   a value      every value is held as the integer it is in its type:
;;;;                a signed one in [-2^(n-1), 2^(n-1)), an unsigned one in
;;;;                [0, 2^n). An operation's result is brought into its type
;;;;                by (sext n x) or (wrap n x), which is two's complement
;;;;                wrapping: the semantics are C compiled so that signed
;;;;                overflow wraps, as QEMU compiles them (-fwrapv)
;;;;   shifts       x << n is (ash x n) brought into x's promoted type; x >>
;;;;                n is (ash x (- n)), arithmetic for a signed x (what
;;;;                QEMU's compilers do: implementation-defined in C99)
;;;;
;;;; An identifier is a variable of the instruction (an operand: RdV RsV
;;;; PuN siV EA ..., each with its type, defhex.lisp) or a local, or an
;;;; f-macro of zero arguments (CANCEL, fLSBNEW0). A call is an f-macro of
;;;; macros.lisp, one of two kinds:
;;;;
;;;;   (defcrw NAME (args) template)   a rewrite: the C tree the macro
;;;;                stands for, lowered in its place (QEMU's macros.h, as C)
;;;;   (defcprim NAME (args) body)     a primitive: Lisp run here, with the
;;;;                argument trees, giving (values form type): the effects
;;;;                (fLOAD, fBRANCH) and what the core vocabulary says better
;;;;
;;;; What the lowering cannot read (an f-macro not written yet, a construct
;;;; not described) is thrown to CS-LOWER's caller with the reason: the
;;;; instruction is then refused at run time with that reason (defhex.lisp),
;;;; never a wrong result. The lowered bodies are written once per
;;;; instruction and kept (*cs-cache*): every model instantiates the same
;;;; body, whose model forms its own expansion resolves.

(in-package :isa.hexagon)

;; H.264 CABAC tables for S2_cabacdecbin ([QEMUHEX] arch.c: rLPS_table_64x4, AC_next_state_{MPS,LPS}_64)
(declaim (type (simple-array (unsigned-byte 8) (256)) *hex-cabac-rlps*))
(declaim (type (simple-array (unsigned-byte 8) (64)) *hex-cabac-mps* *hex-cabac-lps*))
(defparameter *hex-cabac-rlps*
  (make-array 256 :element-type '(unsigned-byte 8) :initial-contents
    '(128 176 208 240  128 167 197 227  128 158 187 216  123 150 178 205
      116 142 169 195  111 135 160 185  105 128 152 175  100 122 144 166
       95 116 137 158   90 110 130 150   85 104 123 142   81  99 117 135
       77  94 111 128   73  89 105 122   69  85 100 116   66  80  95 110
       62  76  90 104   59  72  86  99   56  69  81  94   53  65  77  89
       51  62  73  85   48  59  69  80   46  56  66  76   43  53  63  72
       41  50  59  69   39  48  56  65   37  45  54  62   35  43  51  59
       33  41  48  56   32  39  46  53   30  37  43  50   29  35  41  48
       27  33  39  45   26  31  37  43   24  30  35  41   23  28  33  39
       22  27  32  37   21  26  30  35   20  24  29  33   19  23  27  31
       18  22  26  30   17  21  25  28   16  20  23  27   15  19  22  25
       14  18  21  24   14  17  20  23   13  16  19  22   12  15  18  21
       12  14  17  20   11  14  16  19   11  13  15  18   10  12  15  17
       10  12  14  16    9  11  13  15    9  11  12  14    8  10  12  14
        8   9  11  13    7   9  11  12    7   9  10  12    7   8  10  11
        6   8   9  11    6   7   9  10    6   7   8   9    2   2   2   2)))
(defmacro make-hex-cabac-mps-table ()
  "H.264 CABAC MPS next-state table: min(s + 1, 62), with absorbing state 63 -> 63."
  `(make-array 64 :element-type '(unsigned-byte 8)
               :initial-contents ',(loop for s below 64 collect (if (= s 63) 63 (min (1+ s) 62)))))
(defparameter *hex-cabac-mps* (make-hex-cabac-mps-table))
(defparameter *hex-cabac-lps*
  (make-array 64 :element-type '(unsigned-byte 8) :initial-contents
    '( 0  0  1  2  2  4  4  5  6  7  8  9  9 11 11 12
      13 13 15 15 16 16 18 18 19 19 21 21 22 22 23 24
      24 25 26 26 27 27 28 29 29 30 30 30 31 32 32 33
      33 33 34 34 35 35 35 36 36 36 37 37 37 38 38 63)))

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defvar *cs-vars* nil "the variables in scope: ((c-symbol lisp-var type) ...), innermost first")
  (defvar *cs-break* nil "the block a break leaves")
  (defvar *cs-continue* nil "the block a continue leaves")
  (defvar *cs-labels* 0 "a counter for the blocks of loops and switches")
  (defvar *cs-insn* nil "the instruction being lowered: its DEFHEXINSN plist (defhex.lisp)")
  (defvar *cs-vscratch* 0 "the HVX scratch vectors the instruction's locals took (hvx.lisp)")
  (defvar *hex-crewrites* (make-hash-table :test 'equal) "an f-macro's name -> its rewrite (lambda (args...) tree)")
  (defvar *hex-cprims* (make-hash-table :test 'equal) "an f-macro's name -> its primitive (lambda (args...) (values form type))")

  (defun cfail (fmt &rest args)
    "leave the lowering: the instruction is refused with this reason"
    (throw 'hex-csem (apply #'format nil fmt args)))

  ;; ---- types -------------------------------------------------------------------

  (defun ct-bits (ty)
    (case ty
      ((:s8 :u8) 8) ((:s16 :u16) 16) ((:s32 :u32 :f32) 32) ((:s64 :u64 :f64) 64) ((:s128 :u128) 128)
      (t (cfail "no width for the type ~S" ty))))

  (defun ct-signed-p (ty) (member ty '(:s8 :s16 :s32 :s64 :s128)))
  (defun ct-float-p (ty) (member ty '(:f32 :f64)))
  (defun ct-int-p (ty) (member ty '(:s8 :u8 :s16 :u16 :s32 :u32 :s64 :u64 :s128 :u128)))

  (defun ct-make (signed bits)
    (ecase bits
      (8 (if signed :s8 :u8)) (16 (if signed :s16 :u16)) (32 (if signed :s32 :u32))
      (64 (if signed :s64 :u64)) (128 (if signed :s128 :u128))))

  (defun ct-check-int (ty what)
    (unless (ct-int-p ty) (cfail "~A of a ~S value is not described" what ty)))

  (defun ct-promote (ty)
    "C99 6.3.1.1: a type narrower than int is int"
    (ct-check-int ty "integer promotion")
    (if (< (ct-bits ty) 32) :s32 ty))

  (defun ct-common (a b)
    "C99 6.3.1.8: the common type of two (promoted) integer types"
    (let ((a (ct-promote a)) (b (ct-promote b)))
      (cond ((eq a b) a)
            ((eq (and (ct-signed-p a) t) (and (ct-signed-p b) t))
             (if (>= (ct-bits a) (ct-bits b)) a b))
            (t (let* ((u (if (ct-signed-p a) b a)) (s (if (ct-signed-p a) a b)))
                 (cond ((>= (ct-bits u) (ct-bits s)) u)
                       (t s)))))))

  (defun ct-norm (ty form)
    "FORM, an exact integer, brought into TY"
    (if (ct-signed-p ty) `(sext ,(ct-bits ty) ,form) `(wrap ,(ct-bits ty) ,form)))

  (defun ct-fits-p (from to)
    "is every value of FROM a value of TO?"
    (let ((fb (ct-bits from)) (tb (ct-bits to)))
      (if (ct-signed-p from)
          (and (ct-signed-p to) (>= tb fb))
          (if (ct-signed-p to) (> tb fb) (>= tb fb)))))

  (defun ct-conv (from to form)
    "FORM of type FROM as a value of type TO (C99 6.3.1.3: modulo 2^n)"
    (cond ((eq from to) form)
          ((and (ct-int-p from) (ct-int-p to))
           (if (ct-fits-p from to) form (ct-norm to form)))
          (t (cfail "the conversion from ~S to ~S is not described" from to))))

  (defun ct-lisp-type (ty)
    (if (eq ty :unfloat) (return-from ct-lisp-type '(unsigned-byte 128)))
    (if (ct-signed-p ty) `(signed-byte ,(ct-bits ty)) `(unsigned-byte ,(ct-bits ty))))

  ;; ---- variables ---------------------------------------------------------------

  (defun cs-var-name (sym)
    "the Lisp variable of the C identifier SYM: $NAME, apart from CL's and core's names"
    (intern (concatenate 'string "$" (symbol-name sym)) :isa.hexagon))

  (defun cs-lookup (sym)
    (find sym *cs-vars* :key #'first))

  (defun cs-type-key (x)
    "the type keyword X names (a keyword the reader gave)"
    (if (and (keywordp x) (or (ct-int-p x) (ct-float-p x) (eq x :unfloat))) x (cfail "~S is not a type" x)))

  ;; QEMU's unfloat (mmvec_qfloat.h): a value of qfloat.lisp's packed form; its members sign, exp
  ;; (places) and inf, nan, zero
  (defun cs-unfloat-member (var field)
    (let ((acc (cdr (assoc (symbol-name field) '(("SIGN" . qu-sign) ("EXP" . qu-exp) ("INF" . qu-inf)
                                                  ("NAN" . qu-nan) ("ZERO" . qu-zero))
                           :test #'string=))))
      (unless acc (cfail "the unfloat member ~S is not described" field))
      (values (list acc var) :s32)))
  (defun cs-unfloat-var (x)
    "the Lisp variable of X when X names an unfloat local"
    (let ((v (and (symbolp x) (cs-lookup x)))) (and v (eq (third v) :unfloat) (second v))))

  ;; ---- expressions -------------------------------------------------------------

  (defun cs-name (x)
    "an f-macro's key: the symbol's name"
    (symbol-name x))

  (defun cs-stmt-tree-p (x)
    "is the tree X a statement (a rewrite that is a do { } while (0) in C)?"
    (and (consp x) (member (car x) '(progn :if :for :while :do :decl :switch :nop))))

  (defun cs-macro (name args)
    "the f-macro NAME applied to ARGS (trees): (values form type); a statement's type is :void"
    (let ((rw (gethash name *hex-crewrites*)) (pr (gethash name *hex-cprims*)))
      (cond (pr (apply pr args))
            (rw (let ((tree (apply rw args)))
                  (if (cs-stmt-tree-p tree) (values (cs-stmt tree) :void) (cs-expr tree))))
            (t (cfail "the f-macro ~A is not described yet" name)))))

  (defun cs-expr (x)
    "the C expression X: (values form type)"
    (cond
      ((integerp x) (values x :s32))
      ((symbolp x)
       (let ((v (cs-lookup x)))
         (cond (v (values (second v) (third v)))
               (t (cs-macro (cs-name x) nil)))))
      ((not (consp x)) (cfail "the expression ~S" x))
      ((not (keywordp (car x))) (cs-macro (cs-name (car x)) (cdr x)))
      (t
       (case (car x)
         (:index (cs-element x))
         (:member (let ((u (cs-unfloat-var (second x))))
                    (if u (cs-unfloat-member u (third x))
                        (cfail "the member ~S of ~S is not described" (third x) (second x)))))
         (:lit (values (second x) (ecase (third x) (:int :s32) (:uint :u32) (:ll :s64) (:ull :u64))))
         (:= (cs-assign (second x) (third x)))
         ((:add :sub :mul :and :or :xor) (cs-arith (car x) (second x) (third x)))
         ((:div :mod) (cs-divide (car x) (second x) (third x)))
         (:shl (multiple-value-bind (a at) (cs-expr (second x))
                 (multiple-value-bind (n nt) (cs-expr (third x))
                   (ct-check-int nt "a shift count")
                   (let ((lt (ct-promote at)))
                     (values (ct-norm lt `(ash ,(ct-conv at lt a) ,n)) lt)))))
         (:shr (multiple-value-bind (a at) (cs-expr (second x))
                 (multiple-value-bind (n nt) (cs-expr (third x))
                   (ct-check-int nt "a shift count")
                   (let ((lt (ct-promote at)))
                     (values (if (integerp n)
                                 `(ash ,(ct-conv at lt a) ,(- n))
                                 `(ash ,(ct-conv at lt a) (- ,n)))
                             lt)))))
         ((:eq :ne :lt :gt :le :ge :land :lor :lnot) (values `(b2i ,(cs-test x)) :s32))
         (:neg (multiple-value-bind (a at) (cs-expr (second x))
                 (let ((lt (ct-promote at))) (values (ct-norm lt `(- ,(ct-conv at lt a))) lt))))
         (:plus (multiple-value-bind (a at) (cs-expr (second x))
                  (let ((lt (ct-promote at))) (values (ct-conv at lt a) lt))))
         (:not (multiple-value-bind (a at) (cs-expr (second x))
                 (let ((lt (ct-promote at))) (values (ct-norm lt `(lognot ,(ct-conv at lt a))) lt))))
         (:cond (multiple-value-bind (a at) (cs-expr (third x))
                  (multiple-value-bind (b bt) (cs-expr (fourth x))
                    (let ((ct (if (and (ct-int-p at) (ct-int-p bt)) (ct-common at bt)
                                  (if (eq at bt) at (cfail "?: of ~S and ~S" at bt)))))
                      (values `(if ,(cs-test (second x)) ,(ct-conv at ct a) ,(ct-conv bt ct b)) ct)))))
         (:comma (let ((a (cs-expr (second x))))
                   (multiple-value-bind (b bt) (cs-expr (third x))
                     (values `(progn ,a ,b) bt))))
         (:cast (let ((to (cs-type-key (second x))))
                  (multiple-value-bind (a at) (cs-expr (third x))
                    (values (ct-conv at to a) to))))
         ((:preinc :predec :postinc :postdec) (cs-incdec (car x) (second x)))
         (t (cfail "the C form ~S is not described" (car x)))))))

  (defun cs-arith (op a b)
    (multiple-value-bind (x xt) (cs-expr a)
      (multiple-value-bind (y yt) (cs-expr b)
        (let* ((ct (ct-common xt yt)) (x (ct-conv xt ct x)) (y (ct-conv yt ct y)))
          (values
           (case op
             (:add (ct-norm ct `(+ ,x ,y)))
             (:sub (ct-norm ct `(- ,x ,y)))
             (:mul (ct-norm ct `(* ,x ,y)))
             ;; two values of TY combine bit by bit into a value of TY: no wrap needed
             (:and `(logand ,x ,y))
             (:or (if (ct-signed-p ct) `(logior ,x ,y) `(logior ,x ,y)))
             (:xor `(logxor ,x ,y)))
           ct)))))

  (defun cs-divide (op a b)
    "C99 6.5.5: / truncates toward zero, % has the sign of the dividend"
    (multiple-value-bind (x xt) (cs-expr a)
      (multiple-value-bind (y yt) (cs-expr b)
        (let* ((ct (ct-common xt yt)) (x (ct-conv xt ct x)) (y (ct-conv yt ct y)))
          (values (ct-norm ct (if (eq op :div) `(values (truncate ,x ,y)) `(rem ,x ,y))) ct)))))

  (defun cs-test (x)
    "the C expression X as a truth: a boolean form"
    (if (and (consp x) (keywordp (car x)))
        (case (car x)
          ((:eq :ne :lt :gt :le :ge)
           (multiple-value-bind (a at) (cs-expr (second x))
             (multiple-value-bind (b bt) (cs-expr (third x))
               (let* ((ct (ct-common at bt)) (a (ct-conv at ct a)) (b (ct-conv bt ct b)))
                 (ecase (car x)
                   (:eq `(= ,a ,b)) (:ne `(/= ,a ,b)) (:lt `(< ,a ,b)) (:gt `(> ,a ,b))
                   (:le `(<= ,a ,b)) (:ge `(>= ,a ,b)))))))
          (:land `(and ,(cs-test (second x)) ,(cs-test (third x))))
          (:lor `(or ,(cs-test (second x)) ,(cs-test (third x))))
          (:lnot `(not ,(cs-test (second x))))
          (t (multiple-value-bind (a at) (cs-expr x)
               (ct-check-int at "a truth value")
               `(/= ,a 0))))
        (multiple-value-bind (a at) (cs-expr x)
          (ct-check-int at "a truth value")
          `(/= ,a 0))))

  (defun cs-place (x)
    "the lvalue X: (values place type), the place a variable or an HVX element (hvx.lisp's hex-velt,
     which SETF writes)"
    (cond ((and (consp x) (eq (car x) :index)) (cs-element x))
          ((and (consp x) (eq (car x) :member) (cs-unfloat-var (second x)))
           (cs-unfloat-member (cs-unfloat-var (second x)) (third x)))
          ((and (consp x) (symbolp (car x)) (not (keywordp (car x))))
           ;; an f-macro that names an element (fVARRAY_ELEMENT_ACCESS)
           (multiple-value-bind (f ft) (cs-macro (cs-name (car x)) (cdr x))
             (unless (and (consp f) (member (car f) '(hex-velt hex-velts))) (cfail "the place ~S is not described" x))
             (values f ft)))
          (t (let ((v (and (symbolp x) (cs-lookup x))))
               (unless v (cfail "the place ~S is not described" x))
               (when (cs-vec-type-p (third v)) (cfail "the vector ~S as a scalar place" x))
               (values (second v) (third v))))))

  (defun cs-vec-place-p (x)
    "is X a vector variable or a pair's slice PAIR.v[K]?"
    (or (and (symbolp x) (cs-lookup x) (cs-vec-type-p (third (cs-lookup x))))
        (and (consp x) (eq (car x) :index) (consp (second x)) (eq (car (second x)) :member)
             (string= (symbol-name (third (second x))) "V"))))

  (defun cs-assign (l r)
    (if (cs-vec-place-p l)
        (values (cs-vec-assign l r) :void)
        (multiple-value-bind (place pt) (cs-place l)
          (multiple-value-bind (v vt) (cs-expr r)
            (values `(progn (setf ,place ,(ct-conv vt pt v)) ,place) pt)))))

  (defun cs-set (l form type)
    "a statement: the lvalue L <- FORM (of TYPE)"
    (multiple-value-bind (place pt) (cs-place l)
      `(setf ,place ,(ct-conv type pt form))))

  (defun cs-incdec (op l)
    (multiple-value-bind (place pt) (cs-place l)
      (let ((new (ct-norm pt `(,(if (member op '(:preinc :postinc)) '+ '-) ,place 1))))
        (if (member op '(:preinc :predec))
            (values `(progn (setf ,place ,new) ,place) pt)
            (let ((old (gensym "OLD")))
              (values `(let ((,old ,place)) (setf ,place ,new) ,old) pt))))))

  ;; ---- HVX vectors (hvx.lisp) --------------------------------------------------------
  ;;
  ;; A vector operand or local is a variable of type :vec (one vector), :vpair
  ;; (a pair: its form the list of its two vectors' forms) or :qreg (a
  ;; predicate). A vector's form gives its base, the index of its first word
  ;; in the state's vbuf; an element is (hex-velt base bits index mask) or,
  ;; signed, hex-velts: a place.

  (defun cs-vec-type-p (ty) (member ty '(:vec :vpair :qreg)))

  (defparameter *cs-vec-members*
    '(("W" 32 t) ("UW" 32 nil) ("H" 16 t) ("UH" 16 nil) ("B" 8 t) ("UB" 8 nil)
      ;; the floating-point elements, their bits (hvxfp.lisp)
      ("SF" 32 nil) ("HF" 16 nil) ("BF" 16 nil) ("F8" 8 nil)
      ;; qfloat's elements, their bits (qfloat.lisp)
      ("QF32" 32 nil) ("QF16" 16 nil))
    "an element member: (name bits signed)")

  (defun cs-vector (a)
    "the vector tree A: (values base-form type), type :vec, :qreg or :vpair"
    (cond ((symbolp a)
           (let ((v (cs-lookup a)))
             (unless (and v (cs-vec-type-p (third v))) (cfail "~S is not a vector" a))
             (values (second v) (third v))))
          ;; PAIR.v[K]: one of a pair's vectors
          ((and (consp a) (eq (car a) :index) (consp (second a)) (eq (car (second a)) :member)
                (string= (symbol-name (third (second a))) "V"))
           (multiple-value-bind (p pt) (cs-vector (second (second a)))
             (unless (eq pt :vpair) (cfail "v[] of a ~S" pt))
             (let ((k (third a)))
               (if (integerp k)
                   (values (nth (logand k 1) p) :vec)
                   (multiple-value-bind (kf kt) (cs-expr k)
                     (ct-check-int kt "a pair's index")
                     (values `(if (= (logand ,kf 1) 0) ,(first p) ,(second p)) :vec))))))
          (t (multiple-value-bind (f ft) (cs-expr a)
               (unless (cs-vec-type-p ft) (cfail "~S is not a vector" a))
               (values f ft)))))

  (defun cs-element (x)
    "(:index M I): an element of a vector, predicate, or CABAC lookup table: (values form type)"
    (let ((m (second x)))
      (cond
        ((and (consp m) (eq (car m) :index) (symbolp (second m))
              (string= (symbol-name (second m)) "RLPS_TABLE_64X4"))
         (multiple-value-bind (s st) (cs-expr (third m))
           (multiple-value-bind (q qt) (cs-expr (third x))
             (ct-check-int st "rLPS state") (ct-check-int qt "rLPS q")
             (values `(aref *hex-cabac-rlps*
                            (logior (ash (logand ,(ct-conv st :u32 s) 63) 2)
                                    (logand ,(ct-conv qt :u32 q) 3)))
                     :u8))))
        ((and (symbolp m) (string= (symbol-name m) "AC_NEXT_STATE_MPS_64"))
         (multiple-value-bind (s st) (cs-expr (third x))
           (ct-check-int st "AC_next_state_MPS state")
           (values `(aref *hex-cabac-mps* (logand ,(ct-conv st :u32 s) 63)) :u8)))
        ((and (symbolp m) (string= (symbol-name m) "AC_NEXT_STATE_LPS_64"))
         (multiple-value-bind (s st) (cs-expr (third x))
           (ct-check-int st "AC_next_state_LPS state")
           (values `(aref *hex-cabac-lps* (logand ,(ct-conv st :u32 s) 63)) :u8)))
        (t
         (unless (and (consp m) (eq (car m) :member)) (cfail "the index of ~S is not described" m))
         (let* ((field (symbol-name (third m)))
                (e (assoc field *cs-vec-members* :test #'string=)))
           (unless e (cfail "the vector element type ~A is not described yet" (string-downcase field)))
           (multiple-value-bind (base bt) (cs-vector (second m))
             (when (eq bt :vpair) (cfail "an element of a whole pair"))
             (multiple-value-bind (i it) (cs-expr (third x))
               (ct-check-int it "an element's index")
               (values (list (if (third e) 'hex-velts 'hex-velt) base (second e) (ct-conv it :s32 i)
                             (if (eq bt :qreg) 3 31))
                       (ct-make (third e) (second e))))))))))

  (defun cs-vec-assign (l r)
    "the vector L <- the vector R: a copy of its words"
    (multiple-value-bind (d dt) (cs-vector l)
      (multiple-value-bind (s st) (cs-vector r)
        (unless (eq dt st) (cfail "a ~S assigned a ~S" dt st))
        (case dt
          (:vpair `(progn (hex-vcopy ,(first d) ,(first s) 32) (hex-vcopy ,(second d) ,(second s) 32)))
          (:qreg `(hex-vcopy ,d ,s 4))
          (t `(hex-vcopy ,d ,s 32))))))

  ;; ---- statements --------------------------------------------------------------

  (defun cs-new-label (what)
    "a name no label of this file has yet, for WHAT's place in a loop or a switch"
    (intern (format nil "HEX-~A-~D" what (incf *cs-labels*)) :isa.hexagon))

  (defun cs-decl-p (s) (and (consp s) (eq (car s) :decl)))

  (defun cs-decl-rewrite (s)
    "the declaration the rewrite S stands for (INIT_UNFLOAT(v)), or nil"
    (and (consp s) (symbolp (car s)) (member (cs-name (car s)) '("INIT_UNFLOAT") :test #'string=)
         (let ((rw (gethash (cs-name (car s)) *hex-crewrites*)))
           (and rw (let ((tree (apply rw (cdr s)))) (and (cs-decl-p tree) tree))))))

  (defun cs-block (stmts)
    "a list of statements, its declarations as LETs around what follows them"
    (cond
      ((null stmts) nil)
      ((cs-decl-rewrite (car stmts)) (cs-block (cons (cs-decl-rewrite (car stmts)) (cdr stmts))))
      ((and (cs-decl-p (car stmts)) (eq (second (car stmts)) :hvx-vec))
       ;; an HVX local: a scratch vector of vbuf (hvx.lisp)
       (let ((name (third (car stmts))))
         (when (fourth (car stmts)) (cfail "an initialised vector local"))
         (when (>= *cs-vscratch* +vb-nscratch+) (cfail "more than ~D vector locals" +vb-nscratch+))
         (let ((*cs-vars* (cons (list name (+ +vb-scratch+ (* 32 *cs-vscratch*)) :vec) *cs-vars*)))
           (incf *cs-vscratch*)
           (cs-block (cdr stmts)))))
      ((cs-decl-p (car stmts))
       (let* ((d (car stmts)) (ty (second d)) (name (third d)))
         (when (consp ty) (cfail "the array ~S is not described" name))
         (let* ((ty (cs-type-key ty)) (var (cs-var-name name))
                (init (if (fourth d)
                          (multiple-value-bind (f ft) (cs-expr (fourth d)) (ct-conv ft ty f))
                          0)))
           (when (ct-float-p ty) (cfail "a float local is not described"))
           (let ((*cs-vars* (cons (list name var ty) *cs-vars*)))
             `((let ((,var ,init))
                 (declare (type ,(ct-lisp-type ty) ,var) (ignorable ,var))
                 ,@(cs-block (cdr stmts))))))))
      ;; a progn of declarations (int a, b;) opens them into this block
      ((and (consp (car stmts)) (eq (caar stmts) 'progn) (cdar stmts) (every #'cs-decl-p (cdar stmts)))
       (cs-block (append (cdar stmts) (cdr stmts))))
      (t (let ((f (cs-stmt (car stmts))))
           (if f (cons f (cs-block (cdr stmts))) (cs-block (cdr stmts)))))))

  (defun cs-stmt (s)
    "the C statement S as a form, or nil"
    (cond
      ((and (consp s) (eq (car s) 'progn)) (let ((b (cs-block (cdr s)))) (and b `(progn ,@b))))
      ((and (consp s) (keywordp (car s)))
       (case (car s)
         (:nop nil)
         (:decl (cs-stmt `(progn ,s)))
         (:if `(if ,(cs-test (second s)) ,(or (cs-stmt (third s)) nil) ,(and (fourth s) (cs-stmt (fourth s)))))
         ;; for (int i = 0; ...): the declaration's scope is the loop (C99 6.8.5.3)
         (:for (if (cs-decl-p (second s))
                   (cs-stmt `(progn ,(second s) (:for nil ,@(cddr s))))
               (let ((brk (cs-new-label "BREAK")) (cont (cs-new-label "NEXT")))
                 (let ((init (and (second s) (cs-stmt (second s))))
                       (test (cs-test (third s)))
                       (step (and (fourth s) (cs-stmt (fourth s))))
                       (body (let ((*cs-break* brk) (*cs-continue* cont)) (cs-stmt (fifth s)))))
                   `(progn ,@(and init (list init))
                           (block ,brk
                             (loop
                               (unless ,test (return-from ,brk 0))
                               (block ,cont ,body)
                               ,@(and step (list step)))))))))
         (:while (let ((brk (cs-new-label "BREAK")) (cont (cs-new-label "NEXT")))
                   `(block ,brk
                      (loop
                        (unless ,(cs-test (second s)) (return-from ,brk 0))
                        (block ,cont ,(let ((*cs-break* brk) (*cs-continue* cont)) (cs-stmt (third s))))))))
         (:do (let ((brk (cs-new-label "BREAK")) (cont (cs-new-label "NEXT")))
                `(block ,brk
                   (loop
                     (block ,cont ,(let ((*cs-break* brk) (*cs-continue* cont)) (cs-stmt (second s))))
                     (unless ,(cs-test (third s)) (return-from ,brk 0))))))
         (:break (if *cs-break* `(return-from ,*cs-break* 0) (cfail "break outside a loop")))
         (:continue (if *cs-continue* `(return-from ,*cs-continue* 0) (cfail "continue outside a loop")))
         (:return (when (second s) (cfail "return with a value"))
          `(return-from hex-body 0))
         (:switch (cs-switch s))
         (:macro-stmt (cs-macro-stmt (second s) (third s)))
         (t (multiple-value-bind (f) (cs-expr s) f))))
      (t (multiple-value-bind (f) (cs-expr s) f))))

  (defun cs-switch (s)
    "(:switch E (:case V) S ... (:default) S ...): a TAGBODY with a GO for each label (C99 6.8.4.2)"
    (multiple-value-bind (e et) (cs-expr (second s))
      (let* ((brk (cs-new-label "BREAK")) (v (gensym "SW")) (tags nil) (body nil) (default nil))
        (dolist (item (cddr s))
          (cond ((and (consp item) (eq (car item) :case))
                 (let ((tag (cs-new-label "CASE")))
                   (push (list (second item) tag) tags)
                   (push tag body)))
                ((and (consp item) (eq (car item) :default))
                 (setq default (cs-new-label "DEFAULT"))
                 (push default body))
                (t (let ((f (let ((*cs-break* brk)) (cs-stmt item))))
                     (when f (push f body))))))
        (let ((pt (ct-promote et)))
          `(block ,brk
             (let ((,v ,(ct-conv et pt e)))
               (tagbody
                  (cond ,@(mapcar (lambda (c) `((= ,v ,(ct-conv :s32 pt (cs-expr (first c)))) (go ,(second c))))
                                  (reverse tags))
                        (t (go ,(or default 'hex-switch-end))))
                  ,@(reverse body)
                  hex-switch-end)))))))

  (defvar *hex-cloops* (make-hash-table :test 'equal) "a loop f-macro's name -> (lambda (args body) form)")

  (defun cs-macro-stmt (call body)
    (let ((f (gethash (cs-name (car call)) *hex-cloops*)))
      (unless f (cfail "the loop macro ~A is not described yet" (car call)))
      (funcall f (cdr call) body)))

  ;; ---- the entry -----------------------------------------------------------------

  (defun cs-lower (sem vars)
    "the semantics tree SEM with the variables VARS ((c-symbol lisp-var type) ...) in scope: (values body nil),
     or (values nil reason) when it cannot be read"
    (let ((reason nil) (body nil))
      (setq reason
            (catch 'hex-csem
              (let ((*cs-vars* vars) (*cs-break* nil) (*cs-continue* nil) (*cs-vscratch* 0))
                (setq body (cs-stmt sem)))
              nil))
      (if reason (values nil reason) (values body nil)))))

;;; ---- defining f-macros ------------------------------------------------------------

(defmacro defcrw (name args &body body)
  "the f-macro NAME as the C tree BODY gives for the argument trees ARGS"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ,(symbol-name name) *hex-crewrites*) (lambda ,args ,@body))
     ',name))

(defmacro defcprim (name args &body body)
  "the f-macro NAME as Lisp: BODY gives (values form type) for the argument trees ARGS"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ,(symbol-name name) *hex-cprims*) (lambda ,args ,@body))
     ',name))

(defmacro defcloop (name args body-var &body body)
  "a loop f-macro NAME (fVFOREACH(N, I) STATEMENT): BODY gives the form for the argument trees ARGS and the
   statement tree BODY-VAR"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ,(symbol-name name) *hex-cloops*) (lambda (%args ,body-var) (destructuring-bind ,args %args ,@body)))
     ',name))
