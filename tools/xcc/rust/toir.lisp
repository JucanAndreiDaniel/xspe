;;;; toir.lisp - a borrow-checked function's flow graph to the shared IR (../ir.md) [RUSTREF]
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The functions that main reaches are lowered, each from the graph of build.lisp, made again in each
;;;; pass of the lowering. Each local has a place in the frame and no value stays in a register from one
;;;; statement to the next. What Rust panics on is checked, and the program then ends with status 134,
;;;; where rustc -C panic=abort with overflow checks ends by SIGABRT: overflow of + - * / % and unary -, a zero divisor, a
;;;; shift by the width or more, an index past the end. Whatever this file does not lower is refused by
;;;; name. README.md says what is lowered.

(in-package :xcc.rust)

(defconstant +rl-cap+ 4096)
(def-u32s +rl-cap+ *rl-slot* *rl-blab* *rl-queue*)
(def-u32s +def-cap+ *rl-lab*)
(def-u32-vars
  (*rl-nq* 0 "the functions that something calls, in the order of the first call")
  (*rl-fn* 0 "the function being lowered")
  (*rl-panic* 0 "its label of the abort")
  (*rl-res* 0 "the frame's place that keeps the address of its aggregate result")
  (*rl-bad* 0 "1: something was refused")
  *rl-depth*)

(defmacro rl-r (d) `(xcc::rr ,d))

;;; ---- refusals -----------------------------------------------------------------------------------

(defun rl-where (node)
  (declare (type (unsigned-byte 32) node))
  (let ((pos (tok-start (aref *nd-t0* node))))
    (declare (type (unsigned-byte 32) pos))
    (xcc::lerr-sep)
    (xcc::lerr-udec (line-of pos))
    (xcc::lerr-byte 58)
    (xcc::lerr-udec (column-of pos))))

(defmacro rl-no (text)
  "refuse what is at the node *HERE*, one time"
  `(progn
     (when (= *rl-bad* 0)
       (rl-where *here*)
       (xcc::lerr-lit ,(concatenate 'string ": not lowered: " text)))
     (setq *rl-bad* 1)))

(defmacro with-rl-depth ((fn fallback) &body body)
  "guard *RL-DEPTH* against nesting beyond 32"
  `(progn
     (when (> *rl-depth* 32) (rl-no "a type nested this deep") (return-from ,fn ,fallback))
     (setq *rl-depth* (+ *rl-depth* 1))
     ,@body
     (setq *rl-depth* (- *rl-depth* 1))))

;;; ---- types and layout ---------------------------------------------------------------------------

(defun rl-int-width (code)
  "the width code of the integer type CODE: 0 to 3, or 4 where there is none"
  (declare (type (unsigned-byte 32) code))
  (case code
    ((0 6) 0) ((1 7) 1) ((2 8) 2) ((3 5 9 11) 3) (t 4)))

(defun rl-signed (ty)
  (declare (type (unsigned-byte 32) ty))
  (and (= (tk ty) +ty-int+) (< (ta ty) +int-u8+)))

(defun rl-scalar (ty)
  "is a value of TY one register's"
  (declare (type (unsigned-byte 32) ty))
  (or (in-set ty +ty-bool+ +ty-char+) (in-set (tk ty) +ty-int+ +ty-ref+ +ty-ptr+ +ty-fnptr+)))

(defun rl-width (ty)
  "the width code of a scalar type"
  (declare (type (unsigned-byte 32) ty))
  (cond ((= ty +ty-bool+) 0)
        ((= ty +ty-char+) 2)
        ((= (tk ty) +ty-int+) (min 3 (rl-int-width (ta ty))))
        (t 3)))

(defun rl-bits (ty)
  (declare (type (unsigned-byte 32) ty))
  (ash 8 (rl-width ty)))

(defun rl-round (n a)
  (declare (type (unsigned-byte 32) n a))
  (* (floor (+ n (- a 1)) a) a))

(defun rl-struct-def (ty)
  (declare (type (unsigned-byte 32) ty))
  (= (dk (ta ty)) +d-struct+))

(defun rl-field-ty (ty v i)
  "the type of the field I of the tuple or struct TY, or of the variant V of the enum TY"
  (declare (type (unsigned-byte 32) ty v i))
  (if (= (tk ty) +ty-tuple+)
      (targ ty i)
      (let ((d (if (rl-struct-def ty) (ta ty) (df-kid (ta ty) v))))
        (declare (type (unsigned-byte 32) d))
        (zonk (field-type (df-kid d i) ty)))))

(defun rl-nfields (ty v)
  (declare (type (unsigned-byte 32) ty v))
  (cond ((= (tk ty) +ty-tuple+) (tn ty))
        ((rl-struct-def ty) (aref *df-nkids* (ta ty)))
        (t (aref *df-nkids* (df-kid (ta ty) v)))))

(defun rl-nvariants (ty)
  (declare (type (unsigned-byte 32) ty))
  (if (and (= (tk ty) +ty-adt+) (not (rl-struct-def ty))) (aref *df-nkids* (ta ty)) 1))

(defun rl-align (ty)
  (declare (type (unsigned-byte 32) ty))
  (letu ((k (tk ty)) (a 1))
    (cond
      ((rl-scalar ty) (ash 1 (rl-width ty)))
      ((= k +ty-array+) (rl-align (zonk (elem ty))))
      ((in-set k +ty-tuple+ +ty-adt+)
       (with-rl-depth (rl-align 1)
         (when (and (= k +ty-adt+) (not (rl-struct-def ty))) (setq a 4))
         (dotimes (v (rl-nvariants ty))
           (dotimes (i (rl-nfields ty v))
             (setq a (max a (rl-align (rl-field-ty ty v i)))))))
       a)
      (t 1))))

(defun rl-offset (ty v i)
  "where the field I (of the variant V) of TY begins; I the number of fields gives where the last ends"
  (declare (type (unsigned-byte 32) ty v i))
  (letu ((at 0))
    ;; an enum's tag is 4 bytes; its fields begin at the largest alignment of any variant's
    (when (and (= (tk ty) +ty-adt+) (not (rl-struct-def ty))) (setq at (rl-align ty)))
    (dotimes (j i)
      (letu ((f (rl-field-ty ty v j)))
        (setq at (+ (rl-round at (rl-align f)) (rl-size f)))))
    (if (< i (rl-nfields ty v)) (rl-round at (rl-align (rl-field-ty ty v i))) at)))

(defun rl-size (ty)
  "the bytes of a value of TY"
  (declare (type (unsigned-byte 32) ty))
  (kcase (tk ty)
    (+ty-float+ (rl-no "floating point") 0)
    (+ty-int+
     (when (= (rl-int-width (ta ty)) 4) (rl-no "a 128-bit integer"))
     (ash 1 (rl-width ty)))
    ((+ty-ref+ +ty-ptr+)
     (when (in-set (tk (zonk (elem ty))) +ty-str+ +ty-slice+) (rl-no "a slice or a str"))
     8)
    ((+ty-bool+ +ty-char+ +ty-fnptr+) (ash 1 (rl-width ty)))
    ((+ty-never+ +ty-fnitem+) 0)
    (+ty-array+
     (let ((n (* (ta ty) (rl-size (zonk (elem ty))))))
       (declare (type (unsigned-byte 64) n))
       (when (> n 1048576) (rl-no "an array above 1 MiB") (setq n 0))
       n))
    (+ty-tuple+ (if (= (tn ty) 0) 0 (rl-round (rl-offset ty 0 (tn ty)) (rl-align ty))))
    (+ty-adt+
     (letu ((n 0))
       (with-rl-depth (rl-size 0)
         (dotimes (v (rl-nvariants ty))
           (setq n (max n (rl-offset ty v (rl-nfields ty v))))))
       (rl-round n (rl-align ty))))
    (t (rl-no "a value of this type") 0)))

;;; ---- functions ----------------------------------------------------------------------------------

(defun rl-user-fn (d)
  "is D a function of the source, not of core"
  (declare (type (unsigned-byte 32) d))
  (and (= (dk d) +d-fn+) (not (core-p d))))

(defun rl-generic (d)
  (declare (type (unsigned-byte 32) d))
  (let ((o (aref *df-owner* d)))
    (declare (type (unsigned-byte 32) o))
    (or (> (aref *df-ngens* d) 0)
        (and (= (dk o) +d-impl+) (> (aref *df-ngens* o) 0))
        (= (dk o) +d-trait+))))

(defun rl-label (d)
  "the label of the function D in this pass; D is lowered after what calls it"
  (declare (type (unsigned-byte 32) d))
  (when (= (aref *rl-lab* d) 0)
    (cond ((>= *rl-nq* +rl-cap+) (rl-no "this many functions"))
          (t (setf (aref *rl-lab* d) (xcc::ir-new-label))
             (setf (aref *rl-queue* *rl-nq*) d)
             (setq *rl-nq* (+ *rl-nq* 1)))))
  (aref *rl-lab* d))

(defun rl-find-main ()
  "the function main of the crate's root, or 0"
  (do-items (d)
    (when (and (rl-user-fn d) (= (aref *df-mod* d) *root-mod*) (= (aref *df-owner* d) 0) (not (df-is d +df-foreign+))
               (sym-is (aref *df-sym* d) "main"))
      (return-from rl-find-main d)))
  0)

(defun rl-refuse-drop ()
  "a destructor of the source's would have to run at the end of each scope"
  (dotimes (i *nimpls*)
    (letu ((im (aref *impls* i)) (tr (aref *df-trait* im)))
      (when (and (/= tr 0) (core-p tr) (sym-is (aref *df-sym* tr) "Drop"))
        (setq *here* (aref *df-node* im))
        (when (not (core-p im)) (rl-no "an impl of Drop"))))))

;;; ---- places and operands ------------------------------------------------------------------------

(defun rl-local-addr (v r)
  "the address of the local V to the register of depth R"
  (declare (type (unsigned-byte 32) v r))
  (kcase (aref *lv-kind* v)
    (+lv-static+ (rl-no "a static"))
    (+lv-promoted+ (rl-no "a promoted constant"))
    (t nil))
  (xcc::ir-lea (rl-r r) xcc::+r-sp+ (xcc::ir-frame-off (aref *rl-slot* v))))

(defun rl-add-offset (off r)
  (declare (type (unsigned-byte 32) off r))
  (when (> off 0)
    (let ((o (xcc::ir-disp off r)))
      (declare (type (signed-byte 64) o))
      (when (/= o 0) (xcc::ir-lea (rl-r r) (rl-r r) o)))))

(defun rl-addr (p r)
  "the address of the place P to the register of depth R; R + 1 and R + 2 are free"
  (declare (type (unsigned-byte 32) p r))
  (letu ((up (aref *pl-up* p)) (arg (aref *pl-arg* p)))
    (kcase (aref *pl-kind* p)
      (+pj-base+ (rl-local-addr arg r))
      (+pj-deref+ (rl-addr up r) (xcc::ir-load 3 (rl-r r) (rl-r r) 0))
      (+pj-field+
       (rl-addr up r)
       (letu ((ty (zonk (aref *pl-ty* up)))
              (v (if (= (aref *pl-kind* up) +pj-variant+) (aref *pl-arg* up) 0)))
         (rl-add-offset (rl-offset ty v arg) r)))
      (+pj-variant+ (rl-addr up r))
      (t
       (rl-addr up r)
       (xcc::ir-load 3 (rl-r (+ r 1)) xcc::+r-sp+ (xcc::ir-frame-off (aref *rl-slot* arg)))
       (xcc::ir-const (rl-r (+ r 2)) (rl-size (zonk (aref *pl-ty* p))))
       (xcc::ir-mul 3 (rl-r (+ r 1)) (rl-r (+ r 1)) (rl-r (+ r 2)))
       (xcc::ir-add 3 (rl-r r) (rl-r r) (rl-r (+ r 1)))))))

(defun rl-const (node ty r)
  "the scalar constant that NODE writes, of type TY, to the register of depth R"
  (declare (type (unsigned-byte 32) node ty r))
  ;; the condition of a for loop is no node's: its graph says only that it may end
  (when (= node 0) (rl-no "a for loop") (return-from rl-const 0))
  (letu ((n (peel-paren node)) (neg 0))
    (when (and (= (nk n) +n-path+) (< (aref *nr* n) +res-local+))
      (letu ((d (aref *nr* n)))
        (cond ((= (dk d) +d-fn+)
               (if (and (rl-user-fn d) (not (df-is d +df-foreign+)) (not (rl-generic d)))
                   (xcc::ir-addr (rl-r r) (xcc::ir-code-address (rl-label d)))
                   (rl-no "a pointer to this function"))
               (return-from rl-const 0))
              ((and (= (dk d) +d-const+) (df-is d +df-body+))
               (setq n (peel-paren (last-kid (aref *df-node* d)))))
              (t (rl-no "a constant of this kind") (return-from rl-const 0)))))
    (when (= (nk n) +n-neg+) (setq neg 1 n (peel-paren (kid n 0))))
    (unless (= (nk n) +n-lit+)
      (rl-no "a constant expression that is not a literal")
      (return-from rl-const 0))
    (let ((tok (aref *nd-t0* n)) (v 0))
      (declare (type (unsigned-byte 32) tok) (type (unsigned-byte 64) v))
      (kcase (tok-kind tok)
        (+k-true+ (setq v 1))
        (+k-false+ (setq v 0))
        (+k-int+ (setq v (lit-value tok n)))
        (+k-byte+ (setq v (char-code-at tok 1 n)))
        (+k-char+ (setq v (char-code-at tok 0 n)))
        (t (rl-no "a literal of this kind")))
      (when (= neg 1) (setq v (wrap 64 (- 0 v))))
      ;; a register holds its value zero-extended from the type's width
      (when (< (rl-bits ty) 64) (setq v (ldb (byte (rl-bits ty) 0) v)))
      (xcc::ir-const (rl-r r) v)))
  0)

(defun rl-value (o r)
  "the value of the scalar operand O to the register of depth R; R + 1 and R + 2 are free"
  (declare (type (unsigned-byte 32) o r))
  (letu ((ty (zonk (aref *opd-ty* o))) (val (aref *opd-val* o)))
    (if (= (aref *opd-kind* o) +o-const+)
        (rl-const val ty r)
        (progn (rl-addr val r)
               (xcc::ir-load (rl-width ty) (rl-r r) (rl-r r) 0))))
  0)

(defun rl-put (o)
  "the operand O to the memory whose address is in the register of depth 0"
  (declare (type (unsigned-byte 32) o))
  (letu ((ty (zonk (aref *opd-ty* o))))
    (cond
      ((rl-scalar ty)
       (rl-value o 1)
       (xcc::ir-store (rl-width ty) (rl-r 1) (rl-r 0) 0))
      (t
       (letu ((size (rl-size ty)))
         (when (> size 0)
           (if (= (aref *opd-kind* o) +o-const+)
               (rl-no "a constant of this type")
               (progn (rl-addr (aref *opd-val* o) 1)
                      (xcc::ir-copy (rl-r 0) (rl-r 1) size (rl-align ty) 2)))))))))

(defun rl-store (p r)
  "the scalar in the register of depth R to the place P; the depths above R are free"
  (declare (type (unsigned-byte 32) p r))
  (rl-addr p (+ r 1))
  (xcc::ir-store (rl-width (zonk (aref *pl-ty* p))) (rl-r r) (rl-r (+ r 1)) 0))

;;; ---- checked arithmetic -------------------------------------------------------------------------

(defun rl-panic-if (r)
  "abort if the register of depth R is not zero"
  (declare (type (unsigned-byte 32) r))
  (xcc::ir-br-nz (rl-r r) *rl-panic*))

(defun rl-panic-unless (r)
  (declare (type (unsigned-byte 32) r))
  (xcc::ir-br-z (rl-r r) *rl-panic*))

(defun rl-extend (ty r)
  "the value of the type TY in the register of depth R, at 64 bits"
  (declare (type (unsigned-byte 32) ty r))
  (when (and (rl-signed ty) (< (rl-width ty) 3))
    (xcc::ir-sext (rl-width ty) (rl-r r) (rl-r r))))

(defun rl-narrow (ty r)
  (declare (type (unsigned-byte 32) ty r))
  (when (< (rl-width ty) 3)
    (xcc::ir-zext (rl-width ty) (rl-r r) (rl-r r))))

(defun rl-fits (ty)
  "abort unless the 64-bit result of depth 2 is a value of TY, narrower than 64 bits"
  (declare (type (unsigned-byte 32) ty))
  (if (rl-signed ty)
      (xcc::ir-sext (rl-width ty) (rl-r 3) (rl-r 2))
      (xcc::ir-zext (rl-width ty) (rl-r 3) (rl-r 2)))
  (xcc::ir-ne 3 (rl-r 3) (rl-r 3) (rl-r 2))
  (rl-panic-if 3))

(defun rl-add-sub (op ty)
  "depth 2 = depth 0 + or - depth 1, both at 64 bits"
  (declare (type (unsigned-byte 32) op ty))
  (if (= op +k-plus+)
      (xcc::ir-add 3 (rl-r 2) (rl-r 0) (rl-r 1))
      (xcc::ir-sub 3 (rl-r 2) (rl-r 0) (rl-r 1)))
  (cond
    ((< (rl-width ty) 3) (rl-fits ty))
    ((rl-signed ty)
     ;; the result's sign differs from what the operands' signs allow
     (if (= op +k-plus+)
         (progn (xcc::ir-xor 3 (rl-r 3) (rl-r 0) (rl-r 2))
                (xcc::ir-xor 3 (rl-r 4) (rl-r 1) (rl-r 2)))
         (progn (xcc::ir-xor 3 (rl-r 3) (rl-r 0) (rl-r 1))
                (xcc::ir-xor 3 (rl-r 4) (rl-r 0) (rl-r 2))))
     (xcc::ir-and 3 (rl-r 3) (rl-r 3) (rl-r 4))
     (xcc::ir-const (rl-r 4) 0)
     (xcc::ir-lt t 3 (rl-r 3) (rl-r 3) (rl-r 4))
     (rl-panic-if 3))
    (t
     (if (= op +k-plus+)
         (xcc::ir-lt nil 3 (rl-r 3) (rl-r 2) (rl-r 0))
         (xcc::ir-lt nil 3 (rl-r 3) (rl-r 0) (rl-r 1)))
     (rl-panic-if 3))))

(defun rl-min (ty r)
  "the least value of the signed type TY, at 64 bits"
  (declare (type (unsigned-byte 32) ty r))
  (xcc::ir-const (rl-r r) (wrap 64 (- 0 (ash 1 (- (rl-bits ty) 1))))))

(defun rl-mul (ty)
  (declare (type (unsigned-byte 32) ty))
  (xcc::ir-mul 3 (rl-r 2) (rl-r 0) (rl-r 1))
  (if (< (rl-width ty) 3)
      (rl-fits ty)
      (letu ((done (xcc::ir-new-label)) (divide (xcc::ir-new-label)))
        (xcc::ir-br-z (rl-r 0) done)
        (when (rl-signed ty)
          ;; -1 * b overflows only for the least b, and the division below would too
          (xcc::ir-const (rl-r 3) #xFFFFFFFFFFFFFFFF)
          (xcc::ir-ne 3 (rl-r 3) (rl-r 0) (rl-r 3))
          (xcc::ir-br-nz (rl-r 3) divide)
          (rl-min ty 3)
          (xcc::ir-eq 3 (rl-r 3) (rl-r 1) (rl-r 3))
          (rl-panic-if 3)
          (xcc::ir-br done))
        (xcc::ir-label divide)
        (xcc::ir-div (rl-signed ty) 3 (rl-r 3) (rl-r 2) (rl-r 0))
        (xcc::ir-ne 3 (rl-r 3) (rl-r 3) (rl-r 1))
        (rl-panic-if 3)
        (xcc::ir-label done))))

(defun rl-div-rem (op ty)
  (declare (type (unsigned-byte 32) op ty))
  (rl-panic-unless 1)
  (when (rl-signed ty)
    (rl-min ty 3)
    (xcc::ir-eq 3 (rl-r 3) (rl-r 0) (rl-r 3))
    (xcc::ir-const (rl-r 4) #xFFFFFFFFFFFFFFFF)
    (xcc::ir-eq 3 (rl-r 4) (rl-r 1) (rl-r 4))
    (xcc::ir-and 3 (rl-r 3) (rl-r 3) (rl-r 4))
    (rl-panic-if 3))
  (if (= op +k-slash+)
      (xcc::ir-div (rl-signed ty) 3 (rl-r 2) (rl-r 0) (rl-r 1))
      (xcc::ir-rem (rl-signed ty) 3 (rl-r 2) (rl-r 0) (rl-r 1))))

(defun rl-plain-op (op)
  "the operator of a compound assignment, else OP"
  (declare (type (unsigned-byte 32) op))
  (kcase op
    (+k-pluseq+ +k-plus+) (+k-minuseq+ +k-minus+) (+k-stareq+ +k-star+)
    (+k-slasheq+ +k-slash+) (+k-pcteq+ +k-pct+) (+k-careteq+ +k-caret+)
    (+op-ampeq+ +k-amp+) (+op-pipeeq+ +k-pipe+)
    (+op-shleq+ +op-shl+) (+op-shreq+ +op-shr+)
    (t op)))

(defun rl-primitive (ty)
  (declare (type (unsigned-byte 32) ty))
  (or (in-set ty +ty-bool+ +ty-char+) (in-set (tk ty) +ty-int+ +ty-ptr+)))

(defun rl-binary (first code)
  "the result of the operator CODE on the operands FIRST and FIRST + 1 to the register of depth 2"
  (declare (type (unsigned-byte 32) first code))
  (letu ((op (rl-plain-op code)) (ty (zonk (aref *opd-ty* first)))
         (rty (zonk (aref *opd-ty* (+ first 1)))))
    (unless (and (rl-primitive ty) (rl-primitive rty))
      (rl-no "an operator on a type that is not a primitive")
      (return-from rl-binary 0))
    (rl-size ty)
    (rl-size rty)
    (rl-value first 0)
    (rl-value (+ first 1) 1)
    (rl-extend ty 0)
    (rl-extend rty 1)
    (kcase op
      ((+k-plus+ +k-minus+) (rl-add-sub op ty) (rl-narrow ty 2))
      (+k-star+ (rl-mul ty) (rl-narrow ty 2))
      ((+k-slash+ +k-pct+) (rl-div-rem op ty) (rl-narrow ty 2))
      (+k-amp+ (xcc::ir-and 3 (rl-r 2) (rl-r 0) (rl-r 1)) (rl-narrow ty 2))
      (+k-pipe+ (xcc::ir-or 3 (rl-r 2) (rl-r 0) (rl-r 1)) (rl-narrow ty 2))
      (+k-caret+ (xcc::ir-xor 3 (rl-r 2) (rl-r 0) (rl-r 1)) (rl-narrow ty 2))
      ((+op-shl+ +op-shr+)
       ;; a negative amount is a large unsigned one
       (xcc::ir-const (rl-r 3) (rl-bits ty))
       (xcc::ir-lt nil 3 (rl-r 3) (rl-r 1) (rl-r 3))
       (rl-panic-unless 3)
       (if (= op +op-shl+)
           (xcc::ir-shl 3 (rl-r 2) (rl-r 0) (rl-r 1))
           (xcc::ir-shr (rl-signed ty) 3 (rl-r 2) (rl-r 0) (rl-r 1)))
       (rl-narrow ty 2))
      (+k-eqeq+ (xcc::ir-eq 3 (rl-r 2) (rl-r 0) (rl-r 1)))
      (+k-ne+ (xcc::ir-ne 3 (rl-r 2) (rl-r 0) (rl-r 1)))
      (+k-lt+ (xcc::ir-lt (rl-signed ty) 3 (rl-r 2) (rl-r 0) (rl-r 1)))
      (+k-gt+ (xcc::ir-lt (rl-signed ty) 3 (rl-r 2) (rl-r 1) (rl-r 0)))
      (+op-le+ (xcc::ir-le (rl-signed ty) 3 (rl-r 2) (rl-r 0) (rl-r 1)))
      (+op-ge+ (xcc::ir-le (rl-signed ty) 3 (rl-r 2) (rl-r 1) (rl-r 0)))
      (t (rl-no "this operator"))))
  0)

(defun rl-unary (o negate)
  "the result to the register of depth 2"
  (declare (type (unsigned-byte 32) o negate))
  (letu ((ty (zonk (aref *opd-ty* o))))
    (unless (or (= ty +ty-bool+) (= (tk ty) +ty-int+))
      (rl-no "an operator on a type that is not a primitive")
      (return-from rl-unary 0))
    (rl-size ty)
    (rl-value o 0)
    (cond ((= negate 1)
           (rl-extend ty 0)
           (rl-min ty 1)
           (xcc::ir-eq 3 (rl-r 1) (rl-r 0) (rl-r 1))
           (rl-panic-if 1)
           (xcc::ir-const (rl-r 1) 0)
           (xcc::ir-sub 3 (rl-r 2) (rl-r 1) (rl-r 0)))
          (t (xcc::ir-const (rl-r 1) (if (= ty +ty-bool+) 1 #xFFFFFFFFFFFFFFFF))
             (xcc::ir-xor 3 (rl-r 2) (rl-r 0) (rl-r 1))))
    (rl-narrow ty 2))
  0)

(defun rl-cast (o to)
  "the operand O as the scalar type TO, to the register of depth 2"
  (declare (type (unsigned-byte 32) o to))
  (letu ((from (zonk (aref *opd-ty* o))))
    (cond
      ((not (or (in-set (tk to) +ty-int+ +ty-ptr+) (= to +ty-char+)))
       (rl-no "this cast"))
      ((or (rl-primitive from) (= (tk from) +ty-ref+))
       (rl-size from)
       (rl-value o 2)
       (rl-extend from 2)
       (rl-narrow to 2))
      ((and (= (tk from) +ty-adt+) (not (rl-struct-def from)) (/= (aref *opd-kind* o) +o-const+))
       ;; an enum without fields: its discriminant, by the tag
       (letu ((done (xcc::ir-new-label)))
         (rl-addr (aref *opd-val* o) 0)
         (xcc::ir-load 2 (rl-r 0) (rl-r 0) 0)
         (dotimes (v (rl-nvariants from))
           (letu ((next (xcc::ir-new-label)))
             (xcc::ir-const (rl-r 1) v)
             (xcc::ir-eq 3 (rl-r 1) (rl-r 0) (rl-r 1))
             (xcc::ir-br-z (rl-r 1) next)
             (xcc::ir-const (rl-r 2) (wrap 64 (aref *df-discr* (df-kid (ta from) v))))
             (xcc::ir-br done)
             (xcc::ir-label next)))
         (xcc::ir-br *rl-panic*)
         (xcc::ir-label done)
         (rl-narrow to 2)))
      (t (rl-no "this cast"))))
  0)

;;; ---- patterns -----------------------------------------------------------------------------------

(defun rl-test (p n)
  "1 in the register of depth 2 if the value at P matches the literal, range or constant pattern N"
  (declare (type (unsigned-byte 32) p n))
  (let ((ty (zonk (aref *pl-ty* p))) (lo 0) (hi 0) (excl 0))
    (declare (type (unsigned-byte 32) ty excl) (type (signed-byte 64) lo hi))
    (unless (or (in-set ty +ty-bool+ +ty-char+) (= (tk ty) +ty-int+))
      (rl-no "a pattern of this type")
      (return-from rl-test 0))
    (rl-size ty)
    (kcase (nk n)
      (+n-pat-range+
       (setq lo (pattern-end (kid n 0) n)
             hi (cond ((> (nn n) 1)
                       (unless (flag-p n +fl-incl+) (setq excl 1))
                       (pattern-end (kid n 1) n))
                      ((= ty +ty-char+) #x10FFFF)
                      ((rl-signed ty)
                       (if (= (rl-bits ty) 64) #x7FFFFFFFFFFFFFFF (- (ash 1 (- (rl-bits ty) 1)) 1)))
                      ((>= (rl-bits ty) 64) -1)
                      (t (- (ash 1 (rl-bits ty)) 1)))))
      (+n-pat-lit+ (setq lo (literal-number (kid n 0) n) hi lo))
      (t (letu ((e (const-literal (aref *nr* n) n)))
           (setq lo (if (= e 0) 0 (literal-number e n)) hi lo))))
    (rl-addr p 0)
    (xcc::ir-load (rl-width ty) (rl-r 0) (rl-r 0) 0)
    (rl-extend ty 0)
    (xcc::ir-const (rl-r 1) (wrap 64 lo))
    (xcc::ir-le (rl-signed ty) 3 (rl-r 2) (rl-r 1) (rl-r 0))
    (xcc::ir-const (rl-r 1) (wrap 64 hi))
    (if (= excl 1)
        (xcc::ir-lt (rl-signed ty) 3 (rl-r 1) (rl-r 0) (rl-r 1))
        (xcc::ir-le (rl-signed ty) 3 (rl-r 1) (rl-r 0) (rl-r 1)))
    (xcc::ir-and 3 (rl-r 2) (rl-r 2) (rl-r 1)))
  0)

;;; ---- statements ---------------------------------------------------------------------------------

(defun rl-field-put (p ty v i o)
  "the operand O to the field I (of the variant V) of the value of TY at the place P"
  (declare (type (unsigned-byte 32) p ty v i o))
  (when (/= (zonk (aref *opd-ty* o)) (rl-field-ty ty v i))
    (rl-no "a conversion of an aggregate's field")
    (return-from rl-field-put 0))
  (rl-addr p 0)
  (rl-add-offset (rl-offset ty v i) 0)
  (rl-put o))

(defun rl-aggregate (dest first count variant)
  (declare (type (unsigned-byte 32) dest first count variant))
  (letu ((ty (zonk (aref *pl-ty* dest))))
    (rl-size ty)
    (when (/= *rl-bad* 0) (return-from rl-aggregate 0))
    (cond
      ((= (tk ty) +ty-array+)
       (letu ((n (ta ty)) (each (rl-size (zonk (elem ty)))))
         (if (= count n)
             (dotimes (i n)
               (rl-addr dest 0)
               (rl-add-offset (* i each) 0)
               (rl-put (+ first i)))
             ;; [x; n]: one element, n times
             (when (> n 0)
               (if (> n 4096)
                   (rl-no "a repeated array above 4096 elements")
                   (dotimes (i n)
                     (rl-addr dest 0)
                     (rl-add-offset (* i each) 0)
                     (rl-put first)))))))
      ((and (= (tk ty) +ty-adt+) (not (rl-struct-def ty)))
       (rl-addr dest 0)
       (xcc::ir-const (rl-r 1) variant)
       (xcc::ir-store 2 (rl-r 1) (rl-r 0) 0)
       (dotimes (i count) (rl-field-put dest ty variant i (+ first i))))
      (t (dotimes (i count) (rl-field-put dest ty 0 i (+ first i))))))
  0)

(defun rl-assign (s)
  (declare (type (unsigned-byte 32) s))
  (letu ((dest (aref *st-a* s)) (c (aref *st-c* s)) (d (aref *st-d* s)) (e (aref *st-e* s))
         (ty (zonk (aref *pl-ty* dest))))
    (kcase (aref *st-b* s)
      (+rv-use+
       (unless (or (= (tk (zonk (aref *opd-ty* c))) +ty-never+) (= (rl-size ty) 0))
         (cond ((rl-scalar ty)
                ;; a function's name that the coercion made a pointer of
                (if (and (= (aref *opd-kind* c) +o-const+) (= (tk ty) +ty-fnptr+))
                    (rl-const (aref *opd-val* c) ty 0)
                    (rl-value c 0))
                (rl-store dest 0))
               (t (rl-addr dest 0) (rl-put c)))))
      ((+rv-ref+ +rv-raw+) (rl-size ty) (rl-addr c 0) (rl-store dest 0))
      (+rv-bin+ (rl-binary c e) (rl-size ty) (rl-store dest 2))
      (+rv-un+ (rl-unary c e) (rl-store dest 2))
      (+rv-cast+ (rl-size ty) (rl-cast c ty) (rl-store dest 2))
      (+rv-agg+ (rl-aggregate dest c d e))
      (+rv-discr+
       (rl-addr c 0)
       (xcc::ir-load 2 (rl-r 0) (rl-r 0) 0)
       (xcc::ir-const (rl-r 1) e)
       (xcc::ir-eq 3 (rl-r 2) (rl-r 0) (rl-r 1))
       (rl-store dest 2))
      (+rv-test+ (rl-test c e) (rl-store dest 2))
      (+rv-next+ (rl-no "a for loop"))
      (t (rl-no "this value"))))
  0)

(defun rl-call (s)
  (declare (type (unsigned-byte 32) s))
  (letu ((dest (aref *st-a* s)) (d (aref *st-b* s)) (first (aref *st-c* s)) (count (aref *st-d* s))
         (next (aref *st-e* s)) (pointer 0) (lab 0) (res 0) (k 0) (foreign 0)
         (ty (zonk (aref *pl-ty* dest))))
    (when (= d 0)
      (letu ((fty (zonk (aref *opd-ty* first))))
        (kcase (tk fty)
          (+ty-fnptr+ (setq pointer 1))
          (+ty-fnitem+ (setq d (ta fty)))
          (t (rl-no "a call of an operator's method") (return-from rl-call 0))))
      (setq k 1))
    (when (= pointer 0)
      (cond ((not (rl-user-fn d)) (rl-no "a call of core") (return-from rl-call 0))
            ((df-is d +df-foreign+) (setq foreign 1))
            ((rl-generic d) (rl-no "a call of a generic function or a trait's method")
             (return-from rl-call 0))
            ((= (find-kid (aref *df-node* d) +n-block+) 0) (rl-no "a function without a body")
             (return-from rl-call 0))
            (t (setq lab (rl-label d)))))
    (when (> (- count k) 8) (rl-no "more than 8 arguments") (return-from rl-call 0))
    ;; the arguments to the depths 8 up, a pointer called to 20
    (when (= pointer 1) (rl-value first 20))
    (loop for i from k below count
          do (letu ((o (+ first i)) (at (+ 8 (- i k))) (aty (zonk (aref *opd-ty* o))))
               (cond ((rl-scalar aty) (rl-size aty) (rl-value o at))
                     (t (when (= foreign 1) (rl-no "an aggregate argument of an extern function"))
                        (if (= (rl-size aty) 0)
                            (xcc::ir-const (rl-r at) 0)
                            (if (= (aref *opd-kind* o) +o-const+)
                                (rl-no "a constant of this type")
                                ;; the callee copies it before it runs
                                (rl-addr (aref *opd-val* o) at)))))))
    (let* ((size (rl-size ty)) (big (and (not (rl-scalar ty)) (> size 0))))
      (declare (type (unsigned-byte 32) size))
      (when big
        (when (= foreign 1) (rl-no "an aggregate result of an extern function"))
        (setq res (xcc::ir-frame-alloc size (rl-align ty))))
      (when (= foreign 1)
        (setq lab (xcc::rs-c-label (aref *df-sym* d)))
        (when (= lab 0) (rl-no "an extern function that no file defines")))
      (when (/= *rl-bad* 0) (return-from rl-call 0))
      (xcc::ir-pass-args 8 (- count k) nil 0 big res)
      (if (= pointer 1)
          (xcc::ir-call-reg (rl-r 20) 0)
          (xcc::ir-call-label lab))
      (cond
        ((= next 0) (xcc::ir-br *rl-panic*))
        (t (cond (big
                  (rl-addr dest 0)
                  (xcc::ir-lea (rl-r 1) xcc::+r-sp+ (xcc::ir-frame-off res))
                  (xcc::ir-copy (rl-r 0) (rl-r 1) size (rl-align ty) 2))
                 ((rl-scalar ty)
                  (xcc::ir-move (rl-r 0) 0)
                  (rl-store dest 0))
                 (t nil))
           (xcc::ir-br (aref *rl-blab* next))))))
  0)

(defun rl-statement (s exit)
  (declare (type (unsigned-byte 32) s exit))
  (setq *here* (aref *st-node* s))
  (kcase (aref *st-kind* s)
    (+s-assign+ (rl-assign s))
    (+s-goto+ (xcc::ir-br (aref *rl-blab* (aref *st-a* s))))
    (+s-switch+
     (rl-value (aref *st-c* s) 0)
     (xcc::ir-br-nz (rl-r 0) (aref *rl-blab* (aref *st-a* s)))
     (xcc::ir-br (aref *rl-blab* (aref *st-e* s))))
    (+s-call+ (rl-call s))
    (+s-return+
     (letu ((ty (zonk (aref *lv-ty* 1))))
       (cond ((rl-scalar ty)
              (rl-local-addr 1 0)
              (xcc::ir-load (rl-width ty) (rl-r 0) (rl-r 0) 0)
              (xcc::ir-return-value (rl-r 0)))
             ((> (rl-size ty) 0)
              (rl-local-addr 1 0)
              (xcc::ir-return-block *rl-res* (rl-size ty) (rl-align ty)))
             ;; a unit: 0, which is also main's status
             (t (xcc::ir-const 0 0)))
       (xcc::ir-br exit)))
    (+s-unreach+ (xcc::ir-br *rl-panic*))
    (+s-bounds+
     (if (= (aref *st-d* s) 1)
         (rl-no "a slice or a str")
         (progn (rl-local-addr (aref *st-a* s) 0)
                (xcc::ir-load 3 (rl-r 0) (rl-r 0) 0)
                (xcc::ir-const (rl-r 1) (aref *st-c* s))
                (xcc::ir-lt nil 3 (rl-r 0) (rl-r 0) (rl-r 1))
                (rl-panic-unless 0))))
    ;; reads, ends of storage and the borrows' marks do nothing at run time
    (t nil))
  0)

;;; ---- a function ---------------------------------------------------------------------------------

(defun rl-abort ()
  "status 134 and no handler run, as abort of xcc's library (libc/sys.c): what a host's SIGABRT gives"
  (xcc::ir-label *rl-panic*)
  (xcc::ir-const 0 134)
  (xcc::ir-sys 0)
  (xcc::ir-halt))

(defun rl-emit (d)
  "the function D's words, from its flow graph"
  (declare (type (unsigned-byte 32) d))
  (letu ((exit 0) (frame 0))
    (setq *rl-fn* d)
    (xcc::fe-function-begin)
    (xcc::ir-label (aref *rl-lab* d))
    (setq exit (xcc::ir-new-label) *rl-panic* (xcc::ir-new-label))
    (dotimes (b *nbb*) (setf (aref *rl-blab* b) (xcc::ir-new-label)))
    ;; a place in the frame for each local, known before the prologue says how large the frame is
    (loop for v from 1 below *nlv*
          do (letu ((ty (zonk (aref *lv-ty* v))) (size 0))
               (setq *here* (aref *lv-node* v))
               (unless (in-set (aref *lv-kind* v) +lv-static+ +lv-promoted+)
                 (setq size (rl-size ty)))
               (setf (aref *rl-slot* v)
                     (xcc::ir-frame-alloc size (if (= size 0) 1 (rl-align ty))))))
    (setq frame (xcc::fe-frame-bytes))
    (xcc::ir-prologue frame)
    (letu ((i 0) (ret (zonk (aref *lv-ty* 1))))
      (when (and (not (rl-scalar ret)) (> (rl-size ret) 0)) (setq *rl-res* (xcc::ir-save-result)))
      (loop for v from 2 below *nlv*
            do (when (= (aref *lv-kind* v) +lv-param+)
                 (letu ((ty (zonk (aref *lv-ty* v))))
                   (cond ((>= i 8) (rl-no "more than 8 parameters"))
                         ((rl-scalar ty)
                          (xcc::ir-store (rl-width ty) i xcc::+r-sp+
                                         (xcc::ir-frame-off (aref *rl-slot* v))))
                         ((> (rl-size ty) 0)
                          ;; a copy moves no argument register: they are read first of all
                          (xcc::ir-move (rl-r (+ 8 i)) i))
                         (t nil))
                   (setq i (+ i 1)))))
      (setq i 0)
      (loop for v from 2 below *nlv*
            do (when (= (aref *lv-kind* v) +lv-param+)
                 (letu ((ty (zonk (aref *lv-ty* v))))
                   (when (and (< i 8) (not (rl-scalar ty)) (> (rl-size ty) 0))
                     (rl-local-addr v 0)
                     (xcc::ir-copy (rl-r 0) (rl-r (+ 8 i)) (rl-size ty) (rl-align ty) 1))
                   (setq i (+ i 1))))))
    (xcc::ir-br (aref *rl-blab* 1))
    (loop for b from 1 below *nbb*
          do (xcc::ir-label (aref *rl-blab* b))
             (letu ((s (aref *bb-first* b)))
               (loop while (and (/= s 0) (= *rl-bad* 0))
                     do (when (= (aref *reach* s) 1) (rl-statement s exit))
                        (setq s (aref *st-next* s))))
             (when (= (aref *bb-end* b) 0) (xcc::ir-br *rl-panic*)))
    (xcc::ir-label exit)
    (xcc::ir-epilogue frame)
    (rl-abort)
    (xcc::fe-function-end))
  0)

(defun rl-pass-begin ()
  "a pass of the lowering starts: only main is known to be called -> main's label"
  (dotimes (i *rl-nq*) (setf (aref *rl-lab* (aref *rl-queue* i)) 0))
  (setq *rl-nq* 0)
  (let ((d (rl-find-main)))
    (declare (type (unsigned-byte 32) d))
    (if (= d 0) 0 (rl-label d))))

(defun rl-lower ()
  "main and what it calls -> 1, or 0 after saying what was refused"
  (let ((i 0))
    (declare (type (unsigned-byte 32) i))
    (rl-refuse-drop)
    (loop while (and (< i *rl-nq*) (= *rl-bad* 0))
          do (let ((d (aref *rl-queue* i)))
               (declare (type (unsigned-byte 32) d))
               (setq *here* (aref *df-node* d))
               (when (= i 0)
                 (cond ((rl-generic d) (rl-no "a generic main"))
                       ((or (/= (tn (aref *df-type* d)) 1) (/= (targ (aref *df-type* d) 0) (unit)))
                        (rl-no "a main that takes arguments or returns a value"))))
               (when (= *rl-bad* 0)
                 (borrowck-fn d)
                 (when (/= *bad* 0) (rl-no "a function that the checker did not take again"))
                 (when (= *rl-bad* 0) (rl-emit d)))
               (setq i (+ i 1)))))
  (if (= *rl-bad* 0) 1 0))
