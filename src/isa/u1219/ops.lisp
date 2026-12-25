;;;; ops.lisp - the UNIVAC 1219's table of codes, shapes and times, DEFU12 (an instruction for each model), the one's complement adder and the operand addresses.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The table is typed from [PX3943] Table 1.2-2 and the detail of Tables
;;;; 1.2-3 to 1.2-15, and checked against [U1219-SE] instruction.rs
;;;; (parse, encode, microseconds): README.md lists each difference.
;;;;
;;;;   (u12f NAME F SHAPE TIME)   format I: f (6 bits), then y or u (12)
;;;;   (u12m NAME M SHAPE TIME)   format II: f = 050, m (6 bits), k (6)
;;;;
;;;; SHAPE: :y (u used as an address), :u (u used as a constant); :k (k
;;;; read), :none (k ignored: "ignore k"), :pair (two codes, m and m + 1,
;;;; one instruction, k ignored: WTFI, RIL, EXL, SIL, SXL). TIME, in
;;;; microseconds: a number, :shift (2 for k = 0, else 4 + 2 (k / 4): the
;;;; footnote of Table 1.2-11, "2 microseconds for every 4 shifts after
;;;; shifting has been initiated", read as [U1219-SE] reads it) or :sf
;;;; (4, and 2 for each 4 shifts that SF makes, sem.lisp).
;;;;
;;;; The codes that the table does not name are the fault interrupt
;;;; (exec.lisp): 00, 01, 77, 50:00 and 50:77 ([PX3943] Table 1.2-15), and
;;;; the codes "Not Used" ([PX5010] 50:64 to 50:71), here 50:04 to 50:10,
;;;; 50:64 to 50:71 and 50:74 to 50:76 too.

(in-package :isa.u1219)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *u1219-ops* nil "((name encoding time shape) ...), the last defined first")

  (defun u12-encoding (f m shape)
    (let ((head (format nil "~6,'0B" f)))
      (ecase shape
        (:y (concatenate 'string head " y:12"))
        (:u (concatenate 'string head " u:12"))
        (:k (format nil "~A ~6,'0B k:6" head m))
        (:none (format nil "~A ~6,'0B ------" head m))
        (:pair (format nil "~A ~5,'0B- ------" head (ash m -1))))))

  (defun u1219-encodings () (reverse *u1219-ops*))
  (defun u1219-entry (name) (find name *u1219-ops* :key #'first :test #'string-equal))
  (defun u1219-encoding (name) (second (u1219-entry name)))
  (defun u1219-time-of (name) (third (u1219-entry name)))
  (defun u1219-shape (name) (fourth (u1219-entry name))))

(defmacro u12f (name f shape time)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (push (list ',name ,(u12-encoding f 0 shape) ',time ',shape) *u1219-ops*)
     ',name))

(defmacro u12m (name m shape time)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (push (list ',name ,(u12-encoding #o50 m shape) ',time ',shape) *u1219-ops*)
     ',name))

;;; ---- format I: 02 to 76 ----------------------------------------------------------------

(u12f cmal #o02 :y 4) (u12f cmalb #o03 :y 4) (u12f slsu #o04 :y 4) (u12f slsub #o05 :y 4)
(u12f cmsk #o06 :y 4) (u12f cmskb #o07 :y 4)
(u12f entau #o10 :y 4) (u12f entaub #o11 :y 4) (u12f ental #o12 :y 4) (u12f entalb #o13 :y 4)
(u12f addal #o14 :y 4) (u12f addalb #o15 :y 4) (u12f subal #o16 :y 4) (u12f subalb #o17 :y 4)
(u12f adda #o20 :y 6) (u12f addab #o21 :y 6) (u12f suba #o22 :y 6) (u12f subab #o23 :y 6)
(u12f mulal #o24 :y 14) (u12f mulalb #o25 :y 14) (u12f diva #o26 :y 14) (u12f divab #o27 :y 14)
(u12f irjp #o30 :y 6) (u12f irjpb #o31 :y 6) (u12f entb #o32 :y 4) (u12f entbb #o33 :y 4)
(u12f jp #o34 :y 2) (u12f jpb #o35 :y 2) (u12f entbk #o36 :u 2) (u12f entbkb #o37 :u 2)
(u12f cl #o40 :y 4) (u12f clb #o41 :y 4) (u12f strb #o42 :y 4) (u12f strbb #o43 :y 4)
(u12f stral #o44 :y 4) (u12f stralb #o45 :y 4) (u12f strau #o46 :y 4) (u12f straub #o47 :y 4)
(u12f slset #o51 :y 4) (u12f slcl #o52 :y 4) (u12f slcp #o53 :y 4)
(u12f ijpei #o54 :y 4) (u12f ijp #o55 :y 4) (u12f bsk #o56 :y 4) (u12f isk #o57 :y 6)
(u12f jpauz #o60 :y 2) (u12f jpalz #o61 :y 2) (u12f jpaunz #o62 :y 2) (u12f jpalnz #o63 :y 2)
(u12f jpaup #o64 :y 2) (u12f jpalp #o65 :y 2) (u12f jpaung #o66 :y 2) (u12f jpalng #o67 :y 2)
;; ADDALK: Table 1.2-2 prints 4, its own entry in Table 1.2-9 and [PX5010] 71 give 2 (README.md)
(u12f entalk #o70 :u 2) (u12f addalk #o71 :u 2)
(u12f stricr #o72 :y 4) (u12f bjp #o73 :y 2) (u12f stradr #o74 :y 4) (u12f strsr #o75 :y 4)
(u12f rjp #o76 :y 4)

;;; ---- format II: 50 m -------------------------------------------------------------------

(u12m sin #o01 :k 2) (u12m sout #o02 :k 2) (u12m sexf #o03 :k 2)
(u12m in #o11 :k 6) (u12m out #o12 :k 6) (u12m exf #o13 :k 6) (u12m rtc #o14 :none 2)
(u12m instp #o15 :k 2) (u12m outstp #o16 :k 2) (u12m exfstp #o17 :k 2)
(u12m srsm #o20 :k 2) (u12m skpiin #o21 :k 2) (u12m skpoin #o22 :k 2) (u12m skpfin #o23 :k 2)
(u12m wtfi #o24 :pair 2) (u12m outov #o26 :k 2) (u12m exfov #o27 :k 2)
(u12m ril #o30 :pair 2) (u12m exl #o32 :pair 2) (u12m sil #o34 :pair 2) (u12m sxl #o36 :pair 2)
(u12m rshau #o41 :k :shift) (u12m rshal #o42 :k :shift) (u12m rsha #o43 :k :shift) (u12m sf #o44 :k :sf)
(u12m lshau #o45 :k :shift) (u12m lshal #o46 :k :shift) (u12m lsha #o47 :k :shift)
(u12m skp #o50 :k 2) (u12m skpnbo #o51 :none 2) (u12m skpov #o52 :none 2) (u12m skpnov #o53 :none 2)
(u12m skpodd #o54 :none 2) (u12m skpevn #o55 :none 2) (u12m stop #o56 :k 2) (u12m skpnr #o57 :k 2)
(u12m rnd #o60 :none 2) (u12m cpal #o61 :none 2) (u12m cpau #o62 :none 2) (u12m cpa #o63 :none 2)
(u12m enticr #o72 :k 2) (u12m entsr #o73 :k 2)

;;; ---- DEFU12 --------------------------------------------------------------------------

;; (defu12 NAME body...): NAME's semantics for each model, a DEFINSN of the model's ISA, BODY in a block U12-SEM
;; (a refusal leaves it: DEFEXCEPTIONS's :exit)
(defmacro defu12 (name &body body)
  (let ((e (u1219-entry name)))
    (unless e (error "DEFU12 ~S: no such code in ops.lisp" name))
    `(progn
       ,@(loop for m in (u1219-models)
               collect `(definsn ,(u1219-model-isa m) ,name ,(second e)
                          (block u12-sem ,@body 0)))
       ',name)))

;;; ---- one's complement -----------------------------------------------------------------
;;;
;;; The adder is subtractive ([PX5010] "Arithmetic": "a subtractive type
;;; ADDER"): a - b with the end-around borrow, and a + b as a - not b. So
;;; (-0) + (-0) and (-0) - (+0) give -0 and no other sum does ([PX3943]
;;; Table 1.2-9, 14 and 16: "(AL)f are all ones if (AL)i and (y) are all
;;; ones"). The overflow of a + b: two operands of one sign and a result
;;; of the other ([PX3943] does not define it *(unverified: the usual rule
;;; of a one's complement adder)*).

;; A - B in N bits: the end-around borrow
(defmacro oc-sub (n a b)
  (let ((x (gensym "A")) (y (gensym "B")))
    `(let ((,x ,a) (,y ,b))
       (wrap ,n (- ,x ,y (b2i (< ,x ,y)))))))

;; A + B in N bits: A minus the complement of B
(defmacro oc-add (n a b) `(oc-sub ,n ,a (logxor ,b (ones ,n))))

(defmacro oc-neg (n x) `(logxor ,x (ones ,n)))

;; X's sign bit
(defmacro oc-sign (n x) `(bit-at ,x ,(1- n)))

;; X's algebraic value, an integer: -0 and +0 are 0
(defmacro oc-val (n x)
  (let ((v (gensym "X")))
    `(let ((,v ,x)) (+ (sext ,n ,v) (oc-sign ,n ,v)))))

;; |X|
(defmacro oc-mag (n x)
  (let ((v (gensym "X")))
    `(let ((,v ,x)) (if (= (oc-sign ,n ,v) 1) (oc-neg ,n ,v) ,v))))

;; 1 when X + Y = R overflowed: X and Y of one sign, R of the other
(defmacro oc-ovf (n x y r)
  `(b2i (and (= (oc-sign ,n ,x) (oc-sign ,n ,y)) (/= (oc-sign ,n ,r) (oc-sign ,n ,x)))))

;; xY: the 12-bit constant u with its sign extended to 18 bits ([PX3943] Table 1.2-1)
(defmacro xu (u) `(wrap 18 (sext 12 ,u)))

;;; ---- memory and the operand addresses ---------------------------------------------------
;;;
;;; [PX3943] 1.2-4b, 1.2-4c and Table 1.2-1: an address is 16 bits. u_P is
;;; P's bits 15-12 and u; u_SR is SR4, SR2-0 and u when SR3 is set (the SR
;;; active), else u_P. An instruction whose y is "up or uSR" takes u_SR;
;;; one whose y is "up", u_P. y + B: the address modified by B through the
;;; adder ([PX5010] "Arithmetic": "used by Control for any address or
;;; operand modification"), its low 16 bits *(unverified: the manual's one
;;; example, 03560 + 010000 = 13560, has B positive)*.

;; word A of this computer: its memory starts at word MBASE of core's memory (state.lisp).
;; In system mode (sys-mode != 0), accesses route through memory protection & NDRO checks (sys.lisp).
(defmacro mword (a)
  (let ((addr (gensym "A")) (res (gensym "V")))
    `(let ((,addr ,a))
       (if (= (u1219-sys-mode cpu) 0)
           (wrap 18 (mem 32 (* 4 (+ (u1219-mbase cpu) (wrap 16 ,addr)))))
           (let ((,res (u1219-sys-read cpu (wrap 16 ,addr))))
             (when (/= (logand (u1219-intp cpu) +int-prot+) 0)
               (return-from u12-sem 0))
             ,res)))))
(defmacro set-mword (a v)
  (let ((addr (gensym "A")) (val (gensym "V")))
    `(let ((,addr ,a) (,val ,v))
       (if (= (u1219-sys-mode cpu) 0)
           (set-mem 32 (* 4 (+ (u1219-mbase cpu) (wrap 16 ,addr))) (wrap 18 ,val))
           (progn
             (u1219-sys-write cpu (wrap 16 ,addr) (wrap 18 ,val))
             (when (/= (logand (u1219-intp cpu) +int-prot+) 0)
               (return-from u12-sem 0)))))))

(defmacro y-p (y) `(logior (logand (insn-pc) #o170000) ,y))
(defmacro y-sr (y)
  `(let ((s (reg sr)))
     (if (= (bit-at s 3) 1)
         (logior (ash (logior (logand s 7) (ash (bit-at s 4) 3)) 12) ,y)
         (y-p ,y))))

;; B: the index register that the ICR names, at address ICR (010 for 0)
(defmacro b-addr () `(if (= (reg icr) 0) 8 (reg icr)))
(defmacro breg () `(mword (b-addr)))
(defmacro set-b (v) `(set-mword (b-addr) ,v))

(defmacro plus-b (a) `(wrap 16 (oc-add 18 ,a (breg))))

;; the operand's address: y (u_SR or u_P), and y + B for the B forms
(defmacro ya () `(y-sr y))
(defmacro yab () `(plus-b (y-sr y)))
;; the same with y = u_P
(defmacro yp () `(y-p y))
(defmacro ypb () `(plus-b (y-p y)))

;; the 36-bit word (Y + 1, Y): the upper half at Y + 1 ([PX3943] Table 1.2-1). Y must be even (Table 1.2-9,
;; 20); for an odd Y this model reads Y and Y + 1, as [U1219-SE] would without its check *(model-choice)*
(defmacro dword (a)
  (let ((x (gensym "Y")))
    `(let ((,x ,a)) (logior (ash (mword (wrap 16 (+ ,x 1))) 18) (mword ,x)))))

;;; ---- the designators -----------------------------------------------------------------------

(defmacro des (f) `(reg-field des ,f))
(defmacro set-des (f v) `(set-reg-field des ,f ,v))
;; the overflow designator is set by an overflow and cleared only by SKPOV and SKPNOV (Table 1.2-9, the note *)
(defmacro note-ovf (v) `(set-des ov (logior (des ov) ,v)))

;;; ---- control -------------------------------------------------------------------------------

;; P + 1 as the step left it: the address after the instruction, or, for an instruction that an interrupt runs
;; from its entrance register, the P of the program ([PX3943] 1.1f: "the interrupt condition does not initiate
;; the (P) + 1 sequence"); a skip goes one past it
(defmacro next-p () `(link-address))
(defmacro skip () `(branch-to (+ (next-p) 1)))
(defmacro jump (a) `(branch-to ,a))
(defmacro refuse (why) `(raise :refused :address insn :unit ,why))
