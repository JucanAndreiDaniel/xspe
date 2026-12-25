;;;; sem.lisp - the CDC 1700's instructions: every model's semantics from [C1700RM] section 3.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The manual's words are quoted where a case is not plain. Arithmetic is
;;;; one's complement on the subtractive adder (state.lisp's OC-ADD); the
;;;; OVERFLOW indicator is set by a sum past 16 bits and kept until SOV.

(in-package :isa.cdc16)

;;; ---- privileged instructions (3-14, 3-15) ------------------------------------------
;;;
;;; EIN, IIN, SPB, CPB, EXI, and an interregister instruction into M: "legal
;;; only if the PROGRAM PROTECT switch is off or if the instructions
;;; themselves are protected ... If an instruction is illegal, it becomes a
;;; selective stop" and sets the program protect fault.

(defmacro selective-stop ()
  `(when (/= (logand (cdc16-keys cpu) +key-stop+) 0) (setf (cdc16-stop cpu) +stop-sls+)))

(defmacro privileged (&body body)
  `(if (unprotected-p)
       (progn (setf (cdc16-pfault cpu) 1) (selective-stop))
       (progn ,@body)))

;;; ---- data transmission (3-9) --------------------------------------------------------

(defc16 lda (set-ar (operand)))
(defc16 ldq (set-qr (operand)))
(defc16 sta (set-word (effective-address) (ar)))
(defc16 stq (set-word (effective-address) (qr)))
;; SPA: "Clear A if the number of "1" bits in A is odd. Set A equal to 0001
;; if the number of "1" bits in A is even. The contents of A are not altered
;; if the write into storage is aborted"
(defc16 spa
  (let ((ea (effective-address)))
    (if (and (unprotected-p) (= (prot-bit ea) 1))
        (setf (cdc16-pfault cpu) 1)
        (progn (set-word-raw ea (ar))
               (set-ar (if (= (logand (popcnt 16 (ar)) 1) 1) 0 1))))))

;;; ---- arithmetic (3-9, 3-10, 3-19) ----------------------------------------------------

(defmacro add-to (get set x)
  (let ((v (gensym "X")) (s (gensym "S")))
    `(let* ((,v ,x) (,s (oc-add 16 ,get ,v)))
       (when (add-overflow-p ,get ,v ,s) (overflow))
       (,set ,s))))

(defc16 add (add-to (ar) set-ar (operand)))
(defc16 sub (add-to (ar) set-ar (logxor (operand) #xFFFF)))
(defc16 adq (add-to (qr) set-qr (operand)))
;; RAO: "Add one to the contents of the storage location ... The contents of
;; A are not altered"
(defc16 rao
  (let* ((ea (effective-address)) (v (word ea)) (s (oc-add 16 v 1)))
    (when (add-overflow-p v 1 s) (overflow))
    (set-word ea s)))

;; magnitude of a 16-bit one's complement word
(defmacro mag16 (v) `(if (neg16-p ,v) (logxor ,v #xFFFF) ,v))

;; MUI: "The 32-bit product replaces the contents of Q and A, the most
;; significant bits of the product in the Q register". The magnitudes
;; multiplied, the product complemented when the signs differ (3-19:
;; "Multiply and divide are done with positive numbers only"), so
;; (+0) x (-N) is -0
(defc16 mui
  (let* ((x (operand)) (neg (logxor (bit-at x 15) (bit-at (ar) 15)))
         (p (* (the (unsigned-byte 32) (mag16 (ar))) (mag16 x)))
         (r (if (= neg 1) (logxor p #xFFFFFFFF) p)))
    (declare (type (unsigned-byte 32) p r))
    (set-qr (ldb (byte 16 16) r))
    (set-ar (ldb (byte 16 0) r))))

;; DVI: the 32-bit dividend in QA (Q upper), the quotient to A, the
;; remainder to Q; "The OVERFLOW indicator is set if the magnitude of the
;; quotient is greater than the capacity of the A register", the registers
;; then kept *(unverified)*, and so for a zero divisor. The remainder takes
;; the divisor's sign, as the manual's cases (3-20) have it: (+0) / (-N) =
;; -0, R = -0; (-0) / (+N) = -0, R = +0; (+aN) / (-N) = -a, R = -0
;; *(unverified for a remainder not 0)*.
(defc16 dvi
  (let* ((x (operand))
         (dv (logior (ash (the (unsigned-byte 32) (qr)) 16) (ar)))
         (dneg (bit-at (qr) 15))
         (dm (if (= dneg 1) (logxor dv #xFFFFFFFF) dv))
         (xm (mag16 x)))
    (declare (type (unsigned-byte 32) dv dm xm))
    (if (or (= xm 0) (> (floor dm xm) #x7FFF))
        (overflow)
        (let* ((qt (floor dm xm)) (rm (- dm (* qt xm)))
               (qneg (logxor dneg (bit-at x 15))))
          (declare (type (unsigned-byte 32) qt rm))
          (set-ar (if (= qneg 1) (logxor qt #xFFFF) qt))
          (set-qr (if (= (bit-at x 15) 1) (logxor rm #xFFFF) rm))))))

;;; ---- logical (3-10, 3-11) ------------------------------------------------------------

(defc16 and (set-ar (logand (ar) (operand))))
(defc16 eor (set-ar (logxor (ar) (operand))))

;;; ---- jumps (3-11, 3-12) --------------------------------------------------------------
;;;
;;; RTJ: "The address stored in the effective address is P + 1 or P + 2,
;;; depending on the addressing mode of RTJ. The contents of P are then
;;; replaced with the effective address plus one." A jump from unprotected
;;; to protected storage is a fault (3-11's note): not kept here
;;; *(unverified)*.

(defc16 jmp (jump (effective-address)))
(defc16 rtj
  (let ((ea (effective-address)))
    (set-word ea (if (= d 0) (wrap 15 (+ (insn-pc) 2)) (wrap 15 (+ (insn-pc) 1))))
    (jump (+ ea 1))))

;;; ---- register reference (3-13, 3-14) -------------------------------------------------

;; SLS: "Stops the computer if this instruction is executed when the
;; SELECTIVE STOP switch is on ... On restart, the computer executes P + 1"
(defc16 sls (selective-stop))
(defc16 nop nil)

;; INP, OUT: Q the equipment's address; a Reply goes on at P + 1, a Reject
;; at P + 1 + delta, an internal Reject at P + delta (delta 8 bits, signed)
(defmacro io-exit (v)
  `(cond ((= ,v +io-reject+) (jump (oc-add 16 (wrap 15 (+ (insn-pc) 1)) (sx16 d))))
         ((= ,v +io-internal+) (jump (oc-add 16 (insn-pc) (sx16 d))))
         (t nil)))
(defc16 inp
  (let ((v (if (/= (cdc16-sys-mode cpu) 0)
               (cdc16-sys-io-in cpu (qr))
               (cdc16-io-in cpu (qr)))))
    (if (> v #xFFFF) (io-exit v) (set-ar v))))
(defc16 out
  (let ((v (if (/= (cdc16-sys-mode cpu) 0)
               (cdc16-sys-io-out cpu (qr) (ar))
               (cdc16-io-out cpu (qr) (ar)))))
    (io-exit v)))

(defc16 ina (add-to (ar) set-ar (sx16 d)))
(defc16 inq (add-to (qr) set-qr (sx16 d)))
(defc16 ena (set-ar (sx16 d)))
(defc16 enq (set-qr (sx16 d)))

;; EIN: "Activates the interrupt system after one instruction following EIN
;; has been executed" (IENP counts down at each step's end, exec.lisp)
(defc16 ein (privileged (setf (cdc16-ienp cpu) 2)))
(defc16 iin (privileged (setf (cdc16-ien cpu) 0 (cdc16-ienp cpu) 0)))
(defc16 spb (privileged (set-prot-bit (qr) 1)))
(defc16 cpb (privileged (set-prot-bit (qr) 0)))
;; EXI: "reads the address containing the return address, resets the
;; OVERFLOW indicator according to bit 15, activates the interrupt system,
;; and jumps to the return address"; delta is the low 8 bits of the state's
;; return address (table 4-1: 0100 + delta)
(defc16 exi
  (privileged
    (let ((v (word (+ #x100 d))))
      (setf (cdc16-ovf cpu) (bit-at v 15) (cdc16-ien cpu) 1 (cdc16-ienp cpu) 0)
      (jump v))))

;;; ---- interregister (3-15 to 3-17, table 3-3) -----------------------------------------
;;;
;;; Operand 1 is A (bit 5) or FFFF; operand 2 FFFF, M, Q or Q OR M (bits 4,
;;; 3). LP XR: 0 0 the arithmetic sum (the OVERFLOW indicator as ADD's,
;;; whatever the destinations), 0 1 the exclusive OR, 1 0 the logical
;;; product, 1 1 its complement. The destinations (bits 2-0) A, Q, M are
;;; one instruction per set; one into M is privileged.

(defmacro ireg-result ()
  `(let* ((o1 (if (= oa 1) (ar) #xFFFF))
          (o2 (if (= oq 1) (if (= om 1) (logior (qr) (mr)) (qr)) (if (= om 1) (mr) #xFFFF))))
     (if (= lp 0)
         (if (= xr 0)
             (let ((s (oc-add 16 o1 o2)))
               (when (add-overflow-p o1 o2 s) (overflow))
               s)
             (logxor o1 o2))
         (if (= xr 0) (logand o1 o2) (logxor (logand o1 o2) #xFFFF)))))

(defmacro defireg (name to-a to-q to-m)
  (let ((body `(let ((v (ireg-result)))
                 ,@(and to-a '((set-ar v))) ,@(and to-q '((set-qr v))) ,@(and to-m '((set-mr v))))))
    `(defc16 ,name ,(if to-m `(privileged ,body) body))))

(defireg irn nil nil nil)
(defireg irm nil nil t)
(defireg irq nil t nil)
(defireg irqm nil t t)
(defireg ira t nil nil)
(defireg iram t nil t)
(defireg iraq t t nil)
(defireg iraqm t t t)

;;; ---- shifts (3-17) ---------------------------------------------------------------------
;;;
;;; "Right shifts are end-off with sign extension in the upper bits. Left
;;; shifts are end-around. The maximum long-right or long-left shift is 31
;;; places." QA is Q upper, A lower.

(defmacro qa () `(logior (ash (the (unsigned-byte 32) (qr)) 16) (ar)))
(defmacro set-qa (v)
  (let ((x (gensym "V")))
    `(let ((,x ,v)) (set-qr (ldb (byte 16 16) ,x)) (set-ar (ldb (byte 16 0) ,x)))))

(defc16 ars (set-ar (wrap 16 (ash (sext 16 (ar)) (- k)))))
(defc16 qrs (set-qr (wrap 16 (ash (sext 16 (qr)) (- k)))))
(defc16 lrs (set-qa (wrap 32 (ash (sext 32 (qa)) (- k)))))
(defc16 als (set-ar (rotl 16 (ar) (mod k 16))))
(defc16 qls (set-qr (rotl 16 (qr) (mod k 16))))
(defc16 lls (set-qa (rotl 32 (qa) k)))

;;; ---- skips (3-18, 3-19) ------------------------------------------------------------------
;;;
;;; "When the Skip condition is met, the skip count plus one is added to P
;;; to obtain the address of the next instruction". SOV clears the
;;; OVERFLOW indicator ("remains set until a Skip On Overflow instruction is
;;; executed"), SPF the program protect fault ("cleared when it is sensed by
;;; the SPF instruction"); SNO and SNF leave them *(unverified)*. No parity
;;; error is modelled: SPE never skips, SNP always.

(defmacro skip-if (c) `(when ,c (jump (+ (insn-pc) 1 sk))))

(defc16 saz (skip-if (= (ar) 0)))
(defc16 san (skip-if (/= (ar) 0)))
(defc16 sap (skip-if (= (bit-at (ar) 15) 0)))
(defc16 sam (skip-if (= (bit-at (ar) 15) 1)))
(defc16 sqz (skip-if (= (qr) 0)))
(defc16 sqn (skip-if (/= (qr) 0)))
(defc16 sqp (skip-if (= (bit-at (qr) 15) 0)))
(defc16 sqm (skip-if (= (bit-at (qr) 15) 1)))
(defc16 sws (skip-if (/= (logand (cdc16-keys cpu) +key-skip+) 0)))
(defc16 swn (skip-if (= (logand (cdc16-keys cpu) +key-skip+) 0)))
(defc16 sov (let ((o (cdc16-ovf cpu))) (setf (cdc16-ovf cpu) 0) (skip-if (= o 1))))
(defc16 sno (skip-if (= (cdc16-ovf cpu) 0)))
(defc16 spe (skip-if nil))
(defc16 snp (skip-if t))
(defc16 spf (let ((f (cdc16-pfault cpu))) (setf (cdc16-pfault cpu) 0) (skip-if (= f 1))))
(defc16 snf (skip-if (= (cdc16-pfault cpu) 0)))
