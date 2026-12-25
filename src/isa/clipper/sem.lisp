;;;; sem.lisp - the CLIPPER C100/C300 instructions: the rows of table 5 and their semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The rows follow [DS100] table 5 (pp.28 to 31) in its order; each
;;;; instruction's rule is from its page of [IS85] (chapter 2), checked
;;;; against [DS100]. Where the two disagree, the README gives the choice.
;;;; Notation as [IS85]: the first operand is the source, the second the
;;;; source and the destination (SUBW R1,R2: R2 <- R2 - R1). An "l" operand
;;;; is an even/odd pair, the low word in the even register ([DS100] p.11):
;;;; its field LP is the pair's number, so an odd register decodes to no row.
;;;; The condition codes change only where table 5 gives them.

(in-package :isa.clipper)

;;; ---- the condition codes ----------------------------------------------------------------------

(defmacro r (n) `(reg r ,n))
(defmacro setr (n v) `(set-reg r ,n ,v))

;; The flags are macros, so that the symbolic execution of a body sees
;; the value and the write of PSW (the host's tiles, src/isel/clipper.lisp)
(defmacro cvzn (c v z n)
  "PSW's C, V, Z and N (bits 3 to 0) set to C V Z N"
  `(set-reg-fields psw c ,c v ,v z ,z n ,n))

(defmacro logic-flags (x)
  "the flags 00**: C and V cleared, Z and N from the word X"
  `(let ((%x ,x)) (cvzn 0 0 (if (= %x 0) 1 0) (bit-at %x 31))))

(defmacro add-cc (a b cin)
  "A + B + CIN with the flags ****: C the carry out, V when two operands of one sign give the other sign"
  `(let* ((%a ,a) (%b ,b) (%s (+ %a %b ,cin)) (%x (wrap 32 %s)))
     (cvzn (bit-at %s 32)
           (if (and (= (bit-at %a 31) (bit-at %b 31)) (/= (bit-at %x 31) (bit-at %a 31))) 1 0)
           (if (= %x 0) 1 0) (bit-at %x 31))
     %x))

(defmacro sub-cc (a b bin)
  "A - B - BIN with the flags ****: C the borrow, V when A and B differ in sign and the result has B's"
  `(let* ((%a ,a) (%b ,b) (%c ,bin) (%x (wrap 32 (- %a %b %c))))
     (cvzn (if (< %a (+ %b %c)) 1 0)
           (if (and (/= (bit-at %a 31) (bit-at %b 31)) (= (bit-at %x 31) (bit-at %b 31))) 1 0)
           (if (= %x 0) 1 0) (bit-at %x 31))
     %x))

;; the conditions of B* ([DS100] p.31 table 6A, [IS85] 2-16 table 2-7): a
;; condition holds when the flags C V Z N match one of its patterns (X: either)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *clipper-conditions*
    '((0 "XXXX") (1 "X000" "X101") (2 "X0X0" "X101") (3 "XX10") (4 "X001" "X1X0")
      (5 "X1X0" "X001" "XX10") (6 "XX0X" "XX11") (7 "0X0X") (8 "0XXX") (9 "1XXX")
      (10 "1XXX" "XX1X") (11 "X1XX") (12 "X0XX") (13 "XX01") (14 "XXX0") (15 "XX11"))))

(defmacro define-clipper-condition-table ()
  `(progn
     (defparameter *clipper-cond*
       (make-array 256 :element-type '(unsigned-byte 8)
                       :initial-contents
                       ',(loop for i below 256
                               collect (let ((cc (ash i -4)) (f (logand i 15)))
                                         (if (some (lambda (p)
                                                     (loop for k below 4
                                                           always (or (char= (char p k) #\X)
                                                                      (char= (char p k)
                                                                             (if (logbitp (- 3 k) f) #\1 #\0)))))
                                                   (cdr (assoc cc *clipper-conditions*)))
                                             1 0)))))
     (declaim (type (simple-array (unsigned-byte 8) (256)) *clipper-cond*))))
(define-clipper-condition-table)

(defmacro cond-p (cc)
  "1 when the condition CC holds"
  `(aref *clipper-cond* (logior (ash ,cc 4) (logand (clipper-psw cpu) 15))))

;;; ---- shifts ([IS85] 2-87 to 2-103) --------------------------------------------------------------
;;; The count N is signed: left when positive, right when negative. The
;;; sources give no result for |N| >= the width: here a logical shift then
;;; gives 0, an arithmetic right shift the sign, a rotate N modulo the width
;;; (*our choice*, README).

(defmacro shl-bits (x n mask)
  "X shifted left by N (0 <= N < the width) inside MASK, with no wider value"
  `(ash (logand ,x (ash ,mask (- ,n))) ,n))

(defun sha-res (x n w)
  "the arithmetic shift of the W-bit X by N"
  (declare (type (unsigned-byte 64) x) (type (signed-byte 33) n) (type (unsigned-byte 8) w))
  (let ((mask (if (= w 64) #xFFFFFFFFFFFFFFFF #xFFFFFFFF)))
    (declare (type (unsigned-byte 64) mask))
    (the (unsigned-byte 64)
         (if (>= n 0)
             (if (>= n w) 0 (shl-bits x n mask))
             (let ((k (min (- n) (- w 1))))
               (logior (ash x (- k)) (if (logbitp (- w 1) x) (logand mask (lognot (ash mask (- k)))) 0)))))))

(defun sha-v (x n w)
  "V of the arithmetic shift: the sign changes at any time, so the top N+1 bits of X differ (any bit for N >= W)"
  (declare (type (unsigned-byte 64) x) (type (signed-byte 33) n) (type (unsigned-byte 8) w))
  (let ((mask (if (= w 64) #xFFFFFFFFFFFFFFFF #xFFFFFFFF)))
    (declare (type (unsigned-byte 64) mask))
    (the (unsigned-byte 8)
         (cond ((< n 0) 0)
               ((>= n w) (if (= x 0) 0 1))
               (t (let ((top (ash x (- n (- w 1)))))
                    (if (or (= top 0) (= top (ash mask (- n (- w 1))))) 0 1)))))))

(defun shl-res (x n w)
  "the logical shift of the W-bit X by N"
  (declare (type (unsigned-byte 64) x) (type (signed-byte 33) n) (type (unsigned-byte 8) w))
  (let ((mask (if (= w 64) #xFFFFFFFFFFFFFFFF #xFFFFFFFF)))
    (declare (type (unsigned-byte 64) mask))
    (the (unsigned-byte 64)
         (cond ((or (>= n w) (<= n (- w))) 0)
               ((>= n 0) (shl-bits x n mask))
               (t (ash x n))))))

(defun rot-res (x n w)
  "the rotation of the W-bit X left by N, modulo W"
  (declare (type (unsigned-byte 64) x) (type (signed-byte 33) n) (type (unsigned-byte 8) w))
  (let ((mask (if (= w 64) #xFFFFFFFFFFFFFFFF #xFFFFFFFF))
        (k (mod n w)))
    (declare (type (unsigned-byte 64) mask) (type (unsigned-byte 8) k))
    (the (unsigned-byte 64) (if (= k 0) x (logior (shl-bits x k mask) (ash x (- k w)))))))

(defmacro shift-cc (fn vform x n w)
  "the shift FN of X by N on W bits, the flags 0V** (V from VFORM, or 0)"
  `(let* ((%x ,x) (%n ,n) (%r (,fn %x %n ,w)))
     (cvzn 0 ,(if vform `(,vform %x %n ,w) 0) (if (= %r 0) 1 0) (if (logbitp ,(- w 1) %r) 1 0))
     %r))
(defmacro sha-cc (x n w) `(shift-cc sha-res sha-v ,x ,n ,w))
(defmacro shl-cc (x n w) `(shift-cc shl-res nil ,x ,n ,w))
(defmacro rot-cc (x n w) `(shift-cc rot-res nil ,x ,n ,w))

(defmacro pair (lp) `(logior (ash (r (+ (* 2 ,lp) 1)) 32) (r (* 2 ,lp))))
(defmacro set-pair (lp v)
  (let ((g (gensym "V")))
    `(let ((,g ,v))
       (declare (type (unsigned-byte 64) ,g))
       (setr (* 2 ,lp) (ldb (byte 32 0) ,g))
       (setr (+ (* 2 ,lp) 1) (ldb (byte 32 32) ,g)))))

;;; ---- the FP registers and the PSW's FP flags ([DS100] p.11, p.35, p.36) ---------------------------

(declaim (inline s->reg reg->s))
(defun s->reg (s)
  "the IEEE single S as an FP register holds it ([DS100] p.11)"
  (declare (type (unsigned-byte 32) s))
  (the (unsigned-byte 64)
       (logior (ash (bit-at s 31) 63) (ash (ldb (byte 8 23) s) 52) (ash (ldb (byte 23 0) s) 29))))
(defun reg->s (x)
  "the IEEE single that the FP register X holds"
  (declare (type (unsigned-byte 64) x))
  (the (unsigned-byte 32)
       (logior (ash (bit-at x 63) 31) (ash (ldb (byte 8 52) x) 23) (ldb (byte 23 29) x))))

(defmacro fr (n) `(reg f ,n))
(defmacro setf-reg (n v)
  "an FP register written: SSW's FRD is set ([DS100] p.12)"
  `(progn (set-reg f ,n ,v) (setf (clipper-ssw cpu) (logior (clipper-ssw cpu) #x400000)) nil))

(defun clip-rm (cpu)
  "core's rounding mode of PSW's FR: 0 nearest, 1 toward +inf, 2 toward -inf, 3 toward zero"
  (declare (type clipper cpu))
  (let ((fr (ldb (byte 2 15) (clipper-psw cpu))))
    (the (unsigned-byte 8) (cond ((= fr 0) 0) ((= fr 1) 3) ((= fr 2) 4) (t 2)))))

(defun clip-fflags (cpu fl mask)
  "core's IEEE flags FL (invalid 1, divide 2, overflow 4, underflow 8, inexact 16) into PSW's FI FD FV FU FX,
   those of MASK (the same code); -> 1 when a set flag's trap is enabled (EFT and its own bit)"
  (declare (type clipper cpu) (type (unsigned-byte 8) fl mask))
  (let* ((f (logand fl mask))
         (bits (logior (if (logbitp 4 f) #x10 0) (if (logbitp 3 f) #x20 0) (if (logbitp 1 f) #x40 0)
                       (if (logbitp 2 f) #x80 0) (if (logbitp 0 f) #x100 0)))
         (psw (logior (clipper-psw cpu) bits)))
    (declare (type (unsigned-byte 8) f) (type (unsigned-byte 32) bits psw))
    (setf (clipper-psw cpu) psw)
    (the (unsigned-byte 8)
         (if (and (logbitp 14 psw) (/= (logand (ash bits 5) psw #x3E00) 0)) 1 0))))

(defconstant +fl-arith+ 29)     ; FI FV FU FX: add, sub, mul ("**.**")
(defconstant +fl-all+ 31)       ; and FD: div
(defconstant +fl-cvt+ 17)       ; FI FX: the conversions to a word

;; The result of an operation with a NaN: the NaN operand made quiet, the
;; second's when both are; a NaN made of numbers (0/0, inf-inf) is the
;; default NaN, "all ones in the fraction and exponent fields" ([DS100] p.35).
;; The manuals do not give the sign of the default NaN: 0 here *(unverified)*.
(defmacro clip-arith (fmt op y x mask)
  "Y OP X (Y the second operand, X the first) in FMT with CLIPPER's NaNs, the flags of MASK set -> (values bits trap)"
  `(let* ((rm (clip-rm cpu)) (xa ,x) (yb ,y)
          (res (cond ((fnan-p ,fmt yb) (fquiet ,fmt yb))
                     ((fnan-p ,fmt xa) (fquiet ,fmt xa))
                     (t (let ((v (,op ,fmt rm yb xa)))
                          (if (fnan-p ,fmt v) ,(if (eq fmt :f32) #x7FFFFFFF #x7FFFFFFFFFFFFFFF) v)))))
          (trap (clip-fflags cpu (fflags ,op ,fmt rm yb xa :tiny :before) ,mask)))
     (values res trap)))

(defmacro fp-single (op mask)
  `(multiple-value-bind (v trap) (clip-arith :f32 ,op (reg->s (fr r2)) (reg->s (fr r1)) ,mask)
     (setf-reg r2 (s->reg v))
     (when (= trap 1) (raise :float))))
(defmacro fp-double (op mask)
  `(multiple-value-bind (v trap) (clip-arith :f64 ,op (fr r2) (fr r1) ,mask)
     (setf-reg r2 v)
     (when (= trap 1) (raise :float))))

(defmacro fp-compare (fmt y x)
  "the flags 00** of Y against X: N for less or unordered, Z for equal or unordered; no FP flag"
  `(let ((yb ,y) (xa ,x))
     (cvzn 0 0 (logior (feq ,fmt yb xa) (funord ,fmt yb xa)) (logior (flt ,fmt yb xa) (funord ,fmt yb xa)))))

;;; ---- privilege -----------------------------------------------------------------------------------

(defmacro supervisor (&body body)
  "BODY in the supervisor mode; in the user mode the trap of a privileged instruction ([DS100] p.37)"
  `(if (logbitp 30 (clipper-ssw cpu)) (raise :privileged) (progn ,@body)))

;;; ---- the rows: control ([IS85] 2-17, 2-18, 2-64, 2-65, 2-75, 2-80, 2-81, 2-85) -------------------

(defclip noop "00000000 b:8" (:asm "noop" b) (:doc "no operation"))

(defclip movwp "00010000 p:4 r2:4" (:asm "movwp" r2 p)
  (:doc "PSW (P=0), SSW (1) or SSW without a pipeline flush (3) <- R2; the SSW in the user mode is not written")
  (cond ((= p 0) (setf (clipper-psw cpu) (logand (r r2) #xFF81FFFF)))
        ((or (= p 1) (= p 3))
         (unless (logbitp 30 (clipper-ssw cpu))
           (let ((v (r r2)))
             (clipper-set-mode cpu (bit-at v 30))
             (setf (clipper-ssw cpu) v))))
        (t (raise :illegal))))

(defclip movpw "00010001 p:4 r2:4" (:asm "movpw" p r2) (:doc "R2 <- PSW (P=0) or SSW (1, 3)")
  (cond ((= p 0) (setr r2 (clipper-psw cpu)))
        ((or (= p 1) (= p 3)) (setr r2 (clipper-ssw cpu)))
        (t (raise :illegal))))

(defclip calls "00010010 b:8" (:asm "calls" b)
  (:doc "the supervisor call (logand B #x7F): vector 0x400 + 8n ([DS100] p.33: the lower 7 bits)")
  (raise :svc :address (logand b #x7F)))

(defclip ret "00010011 r1:4 r2:4" (:asm "ret" r2) (:doc "PC <- (R2); R2 <- R2 + 4")
  (let ((to (mem 32 (r r2))))
    (setr r2 (wrap 32 (+ (r r2) 4)))
    (branch-to to)))

(defclip pushw "00010100 r1:4 r2:4" (:asm "pushw" r2 r1) (:doc "R1 <- R1 - 4; (R1) <- R2")
  (let ((sp (wrap 32 (- (r r1) 4))))
    (set-mem 32 sp (r r2))
    (setr r1 sp)))

(defclip popw "00010110 r1:4 r2:4" (:asm "popw" r1 r2) (:doc "R1 <- R1 + 4; R2 <- (old R1)")
  (let ((v (mem 32 (r r1))))
    (setr r1 (wrap 32 (+ (r r1) 4)))
    (setr r2 v)))

;;; ---- FP, register format ([IS85] 2-7 to 2-71) -----------------------------------------------------

(defclip adds "00100000 0 r1:3 0 r2:3" (:asm "adds" r1 r2) (:doc "F2 <- F2 + F1, single") (fp-single fadd +fl-arith+))
(defclip subs "00100001 0 r1:3 0 r2:3" (:asm "subs" r1 r2) (:doc "F2 <- F2 - F1, single") (fp-single fsub +fl-arith+))
(defclip addd "00100010 0 r1:3 0 r2:3" (:asm "addd" r1 r2) (:doc "F2 <- F2 + F1, double") (fp-double fadd +fl-arith+))
(defclip subd "00100011 0 r1:3 0 r2:3" (:asm "subd" r1 r2) (:doc "F2 <- F2 - F1, double") (fp-double fsub +fl-arith+))
(defclip movs "00100100 0 r1:3 0 r2:3" (:asm "movs" r1 r2) (:doc "F2 <- F1, single") (setf-reg r2 (fr r1)))
(defclip cmps "00100101 0 r1:3 0 r2:3" (:asm "cmps" r1 r2) (:doc "the flags of F2 against F1, single")
  (fp-compare :f32 (reg->s (fr r2)) (reg->s (fr r1))))
(defclip movd "00100110 0 r1:3 0 r2:3" (:asm "movd" r1 r2) (:doc "F2 <- F1, double") (setf-reg r2 (fr r1)))
(defclip cmpd "00100111 0 r1:3 0 r2:3" (:asm "cmpd" r1 r2) (:doc "the flags of F2 against F1, double")
  (fp-compare :f64 (fr r2) (fr r1)))
(defclip muls "00101000 0 r1:3 0 r2:3" (:asm "muls" r1 r2) (:doc "F2 <- F2 * F1, single") (fp-single fmul +fl-arith+))
(defclip divs "00101001 0 r1:3 0 r2:3" (:asm "divs" r1 r2) (:doc "F2 <- F2 / F1, single") (fp-single fdiv +fl-all+))
(defclip muld "00101010 0 r1:3 0 r2:3" (:asm "muld" r1 r2) (:doc "F2 <- F2 * F1, double") (fp-double fmul +fl-arith+))
(defclip divd "00101011 0 r1:3 0 r2:3" (:asm "divd" r1 r2) (:doc "F2 <- F2 / F1, double") (fp-double fdiv +fl-all+))
(defclip movsw "00101100 0 r1:3 r2:4" (:asm "movsw" r1 r2) (:doc "R2 <- the bits of the single F1")
  (setr r2 (reg->s (fr r1))))
(defclip movws "00101101 r1:4 0 r2:3" (:asm "movws" r1 r2) (:doc "F2 <- the bits of R1 as a single")
  (setf-reg r2 (s->reg (r r1))))
(defclip movdl "00101110 0 r1:3 lp:3 0" (:asm "movdl" r1 lp)
  (:doc "the pair L2 <- the bits of F1, the low fraction word in the even register") (set-pair lp (fr r1)))
(defclip movld "00101111 lp:3 0 0 r2:3" (:asm "movld" lp r2) (:doc "F2 <- the bits of the pair L1")
  (setf-reg r2 (pair lp)))

;;; ---- shifts --------------------------------------------------------------------------------------

(defclip shaw "00110000 r1:4 r2:4" (:asm "shaw" r1 r2) (:doc "R2 <- R2 shifted arithmetically by R1")
  (setr r2 (sha-cc (r r2) (sext 32 (r r1)) 32)))
(defclip shal "00110001 r1:4 lp:3 0" (:asm "shal" r1 lp) (:doc "the pair L2 shifted arithmetically by R1")
  (set-pair lp (sha-cc (pair lp) (sext 32 (r r1)) 64)))
(defclip shlw "00110010 r1:4 r2:4" (:asm "shlw" r1 r2) (:doc "R2 <- R2 shifted logically by R1")
  (setr r2 (shl-cc (r r2) (sext 32 (r r1)) 32)))
(defclip shll "00110011 r1:4 lp:3 0" (:asm "shll" r1 lp) (:doc "the pair L2 shifted logically by R1")
  (set-pair lp (shl-cc (pair lp) (sext 32 (r r1)) 64)))
(defclip rotw "00110100 r1:4 r2:4" (:asm "rotw" r1 r2) (:doc "R2 <- R2 rotated by R1")
  (setr r2 (rot-cc (r r2) (sext 32 (r r1)) 32)))
(defclip rotl "00110101 r1:4 lp:3 0" (:asm "rotl" r1 lp) (:doc "the pair L2 rotated by R1")
  (set-pair lp (rot-cc (pair lp) (sext 32 (r r1)) 64)))
(defclip shai "00111000 1011 r2:4 imm:16" (:asm "shai" imm r2) (:doc "R2 shifted arithmetically by IMM")
  (setr r2 (sha-cc (r r2) (sext 16 imm) 32)))
(defclip shali "00111001 1011 lp:3 0 imm:16" (:asm "shali" imm lp) (:doc "the pair L2 shifted arithmetically by IMM")
  (set-pair lp (sha-cc (pair lp) (sext 16 imm) 64)))
(defclip shli "00111010 1011 r2:4 imm:16" (:asm "shli" imm r2) (:doc "R2 shifted logically by IMM")
  (setr r2 (shl-cc (r r2) (sext 16 imm) 32)))
(defclip shlli "00111011 1011 lp:3 0 imm:16" (:asm "shlli" imm lp) (:doc "the pair L2 shifted logically by IMM")
  (set-pair lp (shl-cc (pair lp) (sext 16 imm) 64)))
(defclip roti "00111100 1011 r2:4 imm:16" (:asm "roti" imm r2) (:doc "R2 rotated by IMM")
  (setr r2 (rot-cc (r r2) (sext 16 imm) 32)))
(defclip rotli "00111101 1011 lp:3 0 imm:16" (:asm "rotli" imm lp) (:doc "the pair L2 rotated by IMM")
  (set-pair lp (rot-cc (pair lp) (sext 16 imm) 64)))

;;; ---- the instructions with a memory operand ([IS85] 2-15, 2-19, 2-41 to 2-61, 2-104 to 2-116) ----

(defclip-mem call #x44 "call" "R2 <- R2 - 4; (R2) <- the next PC; PC <- the address"
  (let ((sp (wrap 32 (- (r r2) 4))))
    (set-mem 32 sp (clipper-npc cpu))
    (setr r2 sp)
    (branch-to ea)))
(defclip-mem b #x48 "b" "PC <- the address when the condition R2 holds ([DS100] table 6A)"
  (when (= (cond-p r2) 1) (branch-to ea)))
(defclip-mem bf #x4c "bf" "a branch on a floating condition: refused, the manuals do not define the conditions"
  (raise :refused :address ea))

(defclip-mem loadw #x60 "loadw" "R2 <- the word" (setr r2 (mem 32 ea)))
(defclip-mem loada #x62 "loada" "R2 <- the address" (setr r2 ea))
(defclip-mem loads #x64 "loads" "F2 <- the single"
  (if (> r2 7) (raise :illegal) (setf-reg r2 (s->reg (mem 32 ea)))))
(defclip-mem loadd #x66 "loadd" "F2 <- the double"
  (if (> r2 7) (raise :illegal) (setf-reg r2 (mem 64 ea))))
(defclip-mem loadb #x68 "loadb" "R2 <- the byte, sign-extended" (setr r2 (wrap 32 (sext 8 (mem 8 ea)))))
(defclip-mem loadbu #x6a "loadbu" "R2 <- the byte" (setr r2 (mem 8 ea)))
(defclip-mem loadh #x6c "loadh" "R2 <- the halfword, sign-extended" (setr r2 (wrap 32 (sext 16 (mem 16 ea)))))
(defclip-mem loadhu #x6e "loadhu" "R2 <- the halfword" (setr r2 (mem 16 ea)))
(defclip-mem storw #x70 "storw" "the word <- R2" (set-mem 32 ea (r r2)))
(defclip-mem tsts #x72 "tsts" "R2 <- the word, then its bit 31 set, in one access ([IS85] 2-116)"
  (let ((v (mem 32 ea)))
    (set-mem 32 ea (logior v #x80000000))
    (setr r2 v)))
(defclip-mem stors #x74 "stors" "the single <- F2"
  (if (> r2 7) (raise :illegal) (set-mem 32 ea (reg->s (fr r2)))))
(defclip-mem stord #x76 "stord" "the double <- F2"
  (if (> r2 7) (raise :illegal) (set-mem 64 ea (fr r2))))
(defclip-mem storb #x78 "storb" "the byte <- R2" (set-mem 8 ea (logand (r r2) #xFF)))
(defclip-mem storh #x7c "storh" "the halfword <- R2" (set-mem 16 ea (logand (r r2) #xFFFF)))

;;; ---- integer arithmetic and logic ([IS85] 2-7 to 2-14, 2-21 to 2-26, 2-38 to 2-79, 2-104 to 2-119) --

(defclip addw "10000000 r1:4 r2:4" (:asm "addw" r1 r2) (:doc "R2 <- R2 + R1")
  (setr r2 (add-cc (r r2) (r r1) 0)))
(defclip addq "10000010 q:4 r2:4" (:asm "addq" q r2) (:doc "R2 <- R2 + Q") (setr r2 (add-cc (r r2) q 0)))
(defclip addi "10000011 1011 r2:4 imm:16" (:asm "addi" imm r2) (:doc "R2 <- R2 + IMM")
  (setr r2 (add-cc (r r2) (wrap 32 (sext 16 imm)) 0)))
(defclip addi32 "10000011 0011 r2:4 lo:16 hi:16" (:asm "addi" lo hi r2) (:doc "R2 <- R2 + the 32-bit immediate")
  (setr r2 (add-cc (r r2) (logior (ash hi 16) lo) 0)))
(defclip movw "10000100 r1:4 r2:4" (:asm "movw" r1 r2) (:doc "R2 <- R1")
  (let ((v (r r1))) (setr r2 v) (logic-flags v)))
(defclip loadq "10000110 q:4 r2:4" (:asm "loadq" q r2) (:doc "R2 <- Q; the flags 00*0")
  (setr r2 q) (cvzn 0 0 (if (= q 0) 1 0) 0))
(defclip loadi "10000111 1011 r2:4 imm:16" (:asm "loadi" imm r2) (:doc "R2 <- IMM, sign-extended")
  (let ((v (wrap 32 (sext 16 imm)))) (setr r2 v) (logic-flags v)))
(defclip loadi32 "10000111 0011 r2:4 lo:16 hi:16" (:asm "loadi" lo hi r2) (:doc "R2 <- the 32-bit immediate")
  (let ((v (logior (ash hi 16) lo))) (setr r2 v) (logic-flags v)))
(defclip andw "10001000 r1:4 r2:4" (:asm "andw" r1 r2) (:doc "R2 <- R2 and R1")
  (let ((v (logand (r r2) (r r1)))) (setr r2 v) (logic-flags v)))
(defclip andi "10001011 1011 r2:4 imm:16" (:asm "andi" imm r2) (:doc "R2 <- R2 and IMM, sign-extended")
  (let ((v (logand (r r2) (wrap 32 (sext 16 imm))))) (setr r2 v) (logic-flags v)))
(defclip andi32 "10001011 0011 r2:4 lo:16 hi:16" (:asm "andi" lo hi r2) (:doc "R2 <- R2 and the immediate")
  (let ((v (logand (r r2) (logior (ash hi 16) lo)))) (setr r2 v) (logic-flags v)))
(defclip orw "10001100 r1:4 r2:4" (:asm "orw" r1 r2) (:doc "R2 <- R2 or R1")
  (let ((v (logior (r r2) (r r1)))) (setr r2 v) (logic-flags v)))
(defclip ori "10001111 1011 r2:4 imm:16" (:asm "ori" imm r2) (:doc "R2 <- R2 or IMM, sign-extended")
  (let ((v (logior (r r2) (wrap 32 (sext 16 imm))))) (setr r2 v) (logic-flags v)))
(defclip ori32 "10001111 0011 r2:4 lo:16 hi:16" (:asm "ori" lo hi r2) (:doc "R2 <- R2 or the immediate")
  (let ((v (logior (r r2) (logior (ash hi 16) lo)))) (setr r2 v) (logic-flags v)))
(defclip addwc "10010000 r1:4 r2:4" (:asm "addwc" r1 r2) (:doc "R2 <- R2 + R1 + C")
  (setr r2 (add-cc (r r2) (r r1) (reg-field psw c))))
(defclip subwc "10010001 r1:4 r2:4" (:asm "subwc" r1 r2) (:doc "R2 <- R2 - R1 - C")
  (setr r2 (sub-cc (r r2) (r r1) (reg-field psw c))))
(defclip negw "10010011 r1:4 r2:4" (:asm "negw" r1 r2) (:doc "R2 <- -R1: C when R1 /= 0, V for -2^31 ([IS85] 2-74)")
  (setr r2 (sub-cc 0 (r r1) 0)))

;; multiply and divide: the flags 0*00 (C, Z, N cleared), and 0000 for the unsigned divide ([DS100] table 5)
(defclip mulw "10011000 r1:4 r2:4" (:asm "mulw" r1 r2) (:doc "R2 <- the low word of R2 * R1, signed; V when it does not fit")
  (let* ((p (* (sext 32 (r r2)) (sext 32 (r r1)))) (lo (wrap 32 p)))
    (setr r2 lo)
    (cvzn 0 (if (= (sext 32 lo) p) 0 1) 0 0)))
(defclip mulwx "10011001 r1:4 lp:3 0" (:asm "mulwx" r1 lp) (:doc "the pair L2 <- R2 * R1 (R2 the even register), signed")
  (let ((p (* (sext 32 (r (* 2 lp))) (sext 32 (r r1)))))
    (set-pair lp (wrap 64 p))
    (cvzn 0 (if (= (sext 32 (wrap 32 p)) p) 0 1) 0 0)))
(defclip mulwu "10011010 r1:4 r2:4" (:asm "mulwu" r1 r2) (:doc "R2 <- the low word of R2 * R1, unsigned")
  (let ((p (* (r r2) (r r1))))
    (setr r2 (wrap 32 p))
    (cvzn 0 (if (< p #x100000000) 0 1) 0 0)))
(defclip mulwux "10011011 r1:4 lp:3 0" (:asm "mulwux" r1 lp) (:doc "the pair L2 <- R2 * R1, unsigned")
  (let ((p (* (r (* 2 lp)) (r r1))))
    (set-pair lp p)
    (cvzn 0 (if (< p #x100000000) 0 1) 0 0)))

(defmacro divide (signed op)
  "R2 <- R2 OP R1; a divisor of 0 traps and R2 keeps its value ([DS100] p.36)"
  `(let ((d (r r1)))
     (if (= d 0)
         (raise :divide)
         ,(if signed
              `(let* ((x (sext 32 (r r2))) (y (sext 32 d))
                      (q (truncate x y)) (m (- x (* q y))))
                 ;; -2^31 / -1: V; the word is the wrapped quotient (*our choice*: no source gives it)
                 (setr r2 (wrap 32 ,(if (eq op :quotient) 'q 'm)))
                 (cvzn 0 (if (and (= x -2147483648) (= y -1)) 1 0) 0 0))
              `(progn
                 (setr r2 ,(if (eq op :quotient) '(floor (r r2) d) '(mod (r r2) d)))
                 (cvzn 0 0 0 0))))))
(defclip divw "10011100 r1:4 r2:4" (:asm "divw" r1 r2) (:doc "R2 <- R2 / R1, signed, toward zero") (divide t :quotient))
(defclip modw "10011101 r1:4 r2:4" (:asm "modw" r1 r2) (:doc "R2 <- the remainder, with the dividend's sign") (divide t :remainder))
(defclip divwu "10011110 r1:4 r2:4" (:asm "divwu" r1 r2) (:doc "R2 <- R2 / R1, unsigned") (divide nil :quotient))
(defclip modwu "10011111 r1:4 r2:4" (:asm "modwu" r1 r2) (:doc "R2 <- the remainder, unsigned") (divide nil :remainder))

(defclip subw "10100000 r1:4 r2:4" (:asm "subw" r1 r2) (:doc "R2 <- R2 - R1")
  (setr r2 (sub-cc (r r2) (r r1) 0)))
(defclip subq "10100010 q:4 r2:4" (:asm "subq" q r2) (:doc "R2 <- R2 - Q") (setr r2 (sub-cc (r r2) q 0)))
(defclip subi "10100011 1011 r2:4 imm:16" (:asm "subi" imm r2) (:doc "R2 <- R2 - IMM")
  (setr r2 (sub-cc (r r2) (wrap 32 (sext 16 imm)) 0)))
(defclip subi32 "10100011 0011 r2:4 lo:16 hi:16" (:asm "subi" lo hi r2) (:doc "R2 <- R2 - the 32-bit immediate")
  (setr r2 (sub-cc (r r2) (logior (ash hi 16) lo) 0)))
(defclip cmpw "10100100 r1:4 r2:4" (:asm "cmpw" r1 r2) (:doc "the flags of R2 - R1")
  (sub-cc (r r2) (r r1) 0))
(defclip cmpq "10100110 q:4 r2:4" (:asm "cmpq" q r2) (:doc "the flags of R2 - Q") (sub-cc (r r2) q 0))
(defclip cmpi "10100111 1011 r2:4 imm:16" (:asm "cmpi" imm r2) (:doc "the flags of R2 - IMM")
  (sub-cc (r r2) (wrap 32 (sext 16 imm)) 0))
(defclip cmpi32 "10100111 0011 r2:4 lo:16 hi:16" (:asm "cmpi" lo hi r2) (:doc "the flags of R2 - the immediate")
  (sub-cc (r r2) (logior (ash hi 16) lo) 0))
(defclip xorw "10101000 r1:4 r2:4" (:asm "xorw" r1 r2) (:doc "R2 <- R2 xor R1")
  (let ((v (logxor (r r2) (r r1)))) (setr r2 v) (logic-flags v)))
(defclip xori "10101011 1011 r2:4 imm:16" (:asm "xori" imm r2) (:doc "R2 <- R2 xor IMM, sign-extended")
  (let ((v (logxor (r r2) (wrap 32 (sext 16 imm))))) (setr r2 v) (logic-flags v)))
(defclip xori32 "10101011 0011 r2:4 lo:16 hi:16" (:asm "xori" lo hi r2) (:doc "R2 <- R2 xor the immediate")
  (let ((v (logxor (r r2) (logior (ash hi 16) lo)))) (setr r2 v) (logic-flags v)))
(defclip notw "10101100 r1:4 r2:4" (:asm "notw" r1 r2) (:doc "R2 <- not R1")
  (let ((v (wrap 32 (lognot (r r1))))) (setr r2 v) (logic-flags v)))
(defclip notq "10101110 q:4 r2:4" (:asm "notq" q r2) (:doc "R2 <- not Q; the flags 0001")
  (setr r2 (wrap 32 (lognot q))) (cvzn 0 0 0 1))

;;; ---- the macro instructions, opcode B4 ([DS100] table 5, [IS85] appendix B table B-3) ---------------

(defclip savew "10110100 0000 n:4 00000000 r1:4 r2:4" (:asm "savew" n)
  (:doc "Rn..R14 stored below R15; R15 <- R15 - 4(15-n)")
  (let ((base (wrap 32 (- (r 15) (* 4 (- 15 n))))) (i n))
    (loop (when (> i 14) (return))
          (set-mem 32 (wrap 32 (+ base (* 4 (- i n)))) (r i))
          (setq i (+ i 1)))
    (setr 15 base)))
(defclip movc "10110100 00001101 00000000 r1:4 r2:4" (:asm "movc") (:doc "R0 bytes from (R1) to (R2), upward")
  (loop (when (= (r 0) 0) (return))
        (set-mem 8 (r 2) (mem 8 (r 1)))
        (setr 1 (wrap 32 (+ (r 1) 1))) (setr 2 (wrap 32 (+ (r 2) 1))) (setr 0 (wrap 32 (- (r 0) 1)))))
(defclip initc "10110100 00001110 00000000 r1:4 r2:4" (:asm "initc")
  (:doc "R0 bytes at (R1) from R2's low byte, R2 rotated right by 8 after each")
  (loop (when (= (r 0) 0) (return))
        (set-mem 8 (r 1) (logand (r 2) #xFF))
        (setr 2 (logior (ash (r 2) -8) (ash (logand (r 2) #xFF) 24)))
        (setr 1 (wrap 32 (+ (r 1) 1))) (setr 0 (wrap 32 (- (r 0) 1)))))
(defclip cmpc "10110100 00001111 00000000 r1:4 r2:4" (:asm "cmpc")
  (:doc "compare R0 bytes at (R1) and (R2) while equal; the flags 0010 at the end, else of (R2) - (R1) ([IS85] 2-20)")
  (loop (when (or (= (r 0) 0) (/= (mem 8 (r 1)) (mem 8 (r 2)))) (return))
        (setr 1 (wrap 32 (+ (r 1) 1))) (setr 2 (wrap 32 (+ (r 2) 1))) (setr 0 (wrap 32 (- (r 0) 1))))
  (if (= (r 0) 0)
      (cvzn 0 0 1 0)
      (sub-cc (wrap 32 (sext 8 (mem 8 (r 2)))) (wrap 32 (sext 8 (mem 8 (r 1)))) 0)))
(defclip restw "10110100 0001 n:4 00000000 r1:4 r2:4" (:asm "restw" n)
  (:doc "Rn..R14 loaded from (R15) upward; R15 <- R15 + 4(15-n); n > 12 is no row of table 5")
  (if (> n 12)
      (raise :illegal)
      (let ((base (r 15)) (i n))
        (loop (when (> i 14) (return))
              (setr i (mem 32 (wrap 32 (+ base (* 4 (- i n))))))
              (setq i (+ i 1)))
        (setr 15 (wrap 32 (+ base (* 4 (- 15 n))))))))
(defclip saved "10110100 00100 n:3 00000000 r1:4 r2:4" (:asm "saved" n)
  (:doc "Fn..F7 stored below R15, 8 bytes each; R15 <- R15 - 8(8-n)")
  (let ((base (wrap 32 (- (r 15) (* 8 (- 8 n))))) (i n))
    (loop (when (> i 7) (return))
          (set-mem 64 (wrap 32 (+ base (* 8 (- i n)))) (fr i))
          (setq i (+ i 1)))
    (setr 15 base)))
(defclip restd "10110100 00101 n:3 00000000 r1:4 r2:4" (:asm "restd" n)
  (:doc "Fn..F7 loaded from (R15) upward; R15 <- R15 + 8(8-n)")
  (let ((base (r 15)) (i n))
    (loop (when (> i 7) (return))
          (setf-reg i (mem 64 (wrap 32 (+ base (* 8 (- i n))))))
          (setq i (+ i 1)))
    (setr 15 (wrap 32 (+ base (* 8 (- 8 n)))))))

;; the conversions ([IS85] 2-27 to 2-35): to a word in PSW's mode, rounded
;; half away from zero ("r", core's :rna) or toward zero ("t"). The word of
;; a NaN, an infinity or a value out of range is "undefined": core's
;; saturated value here
(defmacro cnv-to-w (fmt from rm)
  `(let* ((rm ,rm) (x ,from)
          (trap (clip-fflags cpu (fflags fcvt-to-int ,fmt rm x -2147483648 2147483647) +fl-cvt+)))
     (setr r2 (wrap 32 (fcvt-to-int ,fmt rm x -2147483648 2147483647)))
     (when (= trap 1) (raise :float))))
(defmacro cnv-op (enc name doc &body body)
  `(defclip ,name ,(concatenate 'string "10110100 " enc " 00000000 r1:4 r2:4") (:asm ,(string-downcase name) r1 r2)
     (:doc ,doc) ,@body))

(cnv-op "00110000" cnvsw "R2 <- the single F1 as a word, PSW's mode" (cnv-to-w :f32 (reg->s (fr r1)) (clip-rm cpu)))
(cnv-op "00110001" cnvrsw "R2 <- the single F1, rounded half away from zero" (cnv-to-w :f32 (reg->s (fr r1)) 1))
(cnv-op "00110010" cnvtsw "R2 <- the single F1, toward zero" (cnv-to-w :f32 (reg->s (fr r1)) 2))
(cnv-op "00110011" cnvws "F2 <- the word R1 as a single (FX)"
  (let* ((rm (clip-rm cpu)) (x (sext 32 (r r1)))
         (trap (clip-fflags cpu (fflags int-to-f :f32 rm x) 16)))
    (setf-reg r2 (s->reg (int-to-f :f32 rm x)))
    (when (= trap 1) (raise :float))))
(cnv-op "00110100" cnvdw "R2 <- the double F1 as a word, PSW's mode" (cnv-to-w :f64 (fr r1) (clip-rm cpu)))
(cnv-op "00110101" cnvrdw "R2 <- the double F1, rounded half away from zero" (cnv-to-w :f64 (fr r1) 1))
(cnv-op "00110110" cnvtdw "R2 <- the double F1, toward zero" (cnv-to-w :f64 (fr r1) 2))
(cnv-op "00110111" cnvwd "F2 <- the word R1 as a double (exact)" (setf-reg r2 (int-to-f :f64 0 (sext 32 (r r1)))))
(cnv-op "00111000" cnvsd "F2 <- the single F1 as a double (FI for a signalling NaN)"
  (let* ((x (reg->s (fr r1)))
         (trap (clip-fflags cpu (fflags fcvt :f64 :f32 0 x) 1)))
    (setf-reg r2 (if (fnan-p :f32 x)
                     (logior (ash (bit-at x 31) 63) #x7FF8000000000000 (ash (ldb (byte 22 0) x) 29))
                     (fcvt :f64 :f32 0 x)))
    (when (= trap 1) (raise :float))))
(cnv-op "00111001" cnvds "F2 <- the double F1 as a single (FI FV FU FX)"
  (let* ((rm (clip-rm cpu)) (x (fr r1))
         (trap (clip-fflags cpu (fflags fcvt :f32 :f64 rm x :tiny :before) +fl-arith+)))
    (setf-reg r2 (s->reg (if (fnan-p :f64 x)
                             (logior (ash (bit-at x 63) 31) #x7FC00000 (ldb (byte 22 29) x))
                             (fcvt :f32 :f64 rm x))))
    (when (= trap 1) (raise :float))))
(cnv-op "00111010" negs "F2 <- F1 with its sign flipped: no flag, a NaN too ([IS85] 2-72)"
  (setf-reg r2 (logxor (fr r1) #x8000000000000000)))
(cnv-op "00111011" negd "F2 <- F1 with its sign flipped" (setf-reg r2 (logxor (fr r1) #x8000000000000000)))

(defmacro scalb (fmt get put)
  "F2 <- F2 * 2^R1, rounded once (FI FV FU FX)"
  `(let* ((rm (clip-rm cpu)) (x ,get) (n (sext 32 (r r1))))
     (if (or (fnan-p ,fmt x) (finf-p ,fmt x) (fzero-p ,fmt x))
         (let ((trap (clip-fflags cpu (if (fsnan-p ,fmt x) 1 0) 1)))
           (,put (if (fnan-p ,fmt x) (fquiet ,fmt x) x))
           (when (= trap 1) (raise :float)))
         (let* ((s (fsign ,fmt x)) (e (+ (funit-exp ,fmt x) n)) (m (fsig ,fmt x))
                (trap (clip-fflags cpu (fflags fround-parts ,fmt rm s e m :tiny :before) +fl-arith+)))
           (,put (fround-parts ,fmt rm s e m))
           (when (= trap 1) (raise :float))))))
(defmacro put-s (v) `(setf-reg r2 (s->reg ,v)))
(defmacro put-d (v) `(setf-reg r2 ,v))
(cnv-op "00111100" scalbs "F2 <- F2 * 2^R1, single" (scalb :f32 (reg->s (fr r2)) put-s))
(cnv-op "00111101" scalbd "F2 <- F2 * 2^R1, double" (scalb :f64 (fr r2) put-d))
(cnv-op "00111110" trapfn "the illegal operation trap when the last compare was unordered (Z and N)"
  (when (= (logand (clipper-psw cpu) 3) 3) (raise :illegal)))
(cnv-op "00111111" loadfs "refused: R1 and F2 <- the PC and the old destination of the last FP trap"
  (raise :refused))

;;; ---- the privileged macro instructions, opcode B6 -------------------------------------------------

(defclip movus "10110110 00000000 00000000 r1:4 r2:4" (:asm "movus" r1 r2)
  (:doc "the supervisor R2 <- the user R1; the flags 00**")
  (supervisor (let ((v (aref (clipper-ralt cpu) r1))) (setr r2 v) (logic-flags v))))
(defclip movsu "10110110 00000001 00000000 r1:4 r2:4" (:asm "movsu" r1 r2)
  (:doc "the user R2 <- the supervisor R1; the flags 00**")
  (supervisor (let ((v (r r1))) (setf (aref (clipper-ralt cpu) r2) v) (logic-flags v))))
(defclip saveur "10110110 00000010 00000000 r1:4 r2:4" (:asm "saveur" r1)
  (:doc "the user R0..R15 stored below R1 (R15 at R1 - 4); R1 <- R1 - 64")
  (supervisor
    (let ((base (wrap 32 (- (r r1) 64))))
      (dotimes (i 16) (set-mem 32 (wrap 32 (+ base (* 4 i))) (aref (clipper-ralt cpu) i)))
      (setr r1 base))))
(defclip restur "10110110 00000011 00000000 r1:4 r2:4" (:asm "restur" r1)
  (:doc "the user R0..R15 loaded from (R1) upward; R1 <- R1 + 64")
  (supervisor
    (let ((base (r r1)))
      (dotimes (i 16) (setf (aref (clipper-ralt cpu) i) (mem 32 (wrap 32 (+ base (* 4 i))))))
      (setr r1 (wrap 32 (+ base 64))))))
(defclip reti "10110110 00000100 00000000 r1:4 r2:4" (:asm "reti" r1)
  (:doc "PSW, SSW and PC from (R1), +4, +8 ([DS100] p.33 figure 13); R1 <- R1 + 12")
  (supervisor
    (let* ((base (r r1)) (psw (mem 32 base)) (ssw (mem 32 (wrap 32 (+ base 4)))) (pc (mem 32 (wrap 32 (+ base 8)))))
      (setr r1 (wrap 32 (+ base 12)))
      (setf (clipper-psw cpu) psw)
      (clipper-set-mode cpu (bit-at ssw 30))
      (setf (clipper-ssw cpu) ssw)
      (branch-to pc))))
(defclip wait "10110110 00000101 00000000 r1:4 r2:4" (:asm "wait") (:doc "wait for an interrupt")
  (supervisor
    (if (/= (clipper-sys-mode cpu) 0)
        (setf (clipper-halted cpu) 1)
        (raise :wait))))
;; C400 / supervisor CAMMU register transfers *(encoding unverified; [C400S])*
(defclip movs2c "10110110 00000110 00000000 r1:4 r2:4" (:asm "movs2c" r1 r2)
  (:doc "CAMMU register R2[3:0] <- supervisor R1 (privileged, [C400S] *(unverified)*)")
  (supervisor (clipper-cammu-write cpu r2 (r r1))))
(defclip movc2s "10110110 00000111 00000000 r1:4 r2:4" (:asm "movc2s" r1 r2)
  (:doc "supervisor R2 <- CAMMU register R1[3:0] (privileged, [C400S] *(unverified)*)")
  (supervisor (let ((v (clipper-cammu-read cpu r1))) (setr r2 v) (logic-flags v))))

(define-clipper-lengths)
