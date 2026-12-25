;;;; sem18.lisp - the Cyber 18's enhanced instructions, from [CY18HR] tables 4-8 to 4-12 (the 32K mode).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after sem.lisp: the basic set's instructions are defined first,
;;;; so an enhanced code equal in its fixed bits to EIN decodes as EIN
;;;; (core/isa.lisp's "the first defined among equals"), as the manual's
;;;; cautions say. Registers Ra and Rb: state.lisp's REG-N.

(in-package :isa.cdc16)

;;; ---- enhanced addressing ([CY18HR] table 4-8) --------------------------------------
;;;
;;; "there is no multilevel indirect addressing for enhanced storage
;;; reference instructions". With delta not 0 the instruction is two words:
;;; absolute delta (not sign extended), indirect (delta), relative P + 1 +
;;; delta (sign extended), relative indirect (P + 1 + delta). With delta 0,
;;; three: P + 2 (the third word is the operand), (P + 2), P + 2 + (P + 2),
;;; (P + 2 + (P + 2)). Indexing by Ra on the one's complement adder.

(defmacro enh-base ()
  `(if (/= d 0)
       (if (= r 0)
           (if (= i 0) d (word d))
           (let ((a (oc-add 16 (wrap 15 (+ (insn-pc) 1)) (sx16 d)))) (if (= i 0) a (word a))))
       (if (= r 0)
           (if (= i 0) (wrap 15 (+ (insn-pc) 2)) w)
           (let ((a (oc-add 16 (wrap 15 (+ (insn-pc) 2)) w))) (if (= i 0) a (word a))))))

(defmacro enh-ea ()
  `(let ((b (enh-base))) (if (= ra 0) b (oc-add 16 b (reg-n ra)))))

;; "the sum of the effective address and bits 1 to 15 of register Rb";
;; bit 0 of Rb: 0 the left character (bits 15-8), 1 the right
(defmacro char-address () `(oc-add 16 (enh-ea) (ash (reg-n rb) -1)))
(defmacro char-shift () `(if (= (logand (reg-n rb) 1) 0) 8 0))

;; the next instruction after a skip of one location (a compare's, a field
;; skip's: "assumes that a one-word instruction follows it")
(defmacro skip-one () `(jump (+ (cdc16-npc cpu) 1)))

(defmacro add-reg (k x)
  (let ((v (gensym "V")) (o (gensym "O")) (s (gensym "S")))
    `(let* ((,v ,x) (,o (reg-n ,k)) (,s (oc-add 16 ,o ,v)))
       (when (add-overflow-p ,o ,v ,s) (overflow))
       (set-reg-n ,k ,s))))

;;; ---- enhanced storage reference (table 4-9) ----------------------------------------

;; SJE: P = EA. With r, i and Ra 0 too it is EIN (the manual's caution)
(defc16 sje
  (if (and (= r 0) (= i 0) (= ra 0))
      (privileged (setf (cdc16-ienp cpu) 2))
      (jump (enh-ea))))
;; SJr: "Load register r with the address of the last word of this
;; instruction (i.e., P + 1 for delta not 0; P + 2 for delta = 0). The
;; contents of P are then replaced with the effective address"
(defc16 sjr
  (let ((ea (enh-ea)))
    (set-reg-n rb (wrap 15 (+ (insn-pc) (if (= d 0) 2 1))))
    (jump ea)))
(defc16 arr (add-reg rb (word (enh-ea))))
(defc16 sbr (add-reg rb (logxor (word (enh-ea)) #xFFFF)))
(defc16 anr (set-reg-n rb (logand (reg-n rb) (word (enh-ea)))))
(defc16 orr (set-reg-n rb (logior (reg-n rb) (word (enh-ea)))))
;; AMr, OMr: the result to storage, "The original contents of the storage
;; location ... replace the contents of the A register"
(defc16 amr
  (let* ((ea (enh-ea)) (v (word ea)))
    (set-word ea (logand v (reg-n rb)))
    (set-ar v)))
(defc16 omr
  (let* ((ea (enh-ea)) (v (word ea)))
    (set-word ea (logior v (reg-n rb)))
    (set-ar v)))
(defc16 lrr (set-reg-n rb (word (enh-ea))))
(defc16 srr (set-word (enh-ea) (reg-n rb)))
;; LCA: "Bits A08 through A15 are cleared to zero"; SCA: the other
;; character is kept
(defc16 lca (set-ar (ldb (byte 8 (char-shift)) (word (char-address)))))
(defc16 sca
  (let* ((ca (char-address)) (sh (char-shift)) (v (word ca)))
    (set-word ca (logior (logand v (logxor #xFFFF (ash #xFF sh))) (ash (logand (ar) #xFF) sh)))))
(defc16 cre (when (= (reg-n rb) (word (enh-ea))) (skip-one)))
(defc16 cce (when (= (logand (ar) #xFF) (ldb (byte 8 (char-shift)) (word (char-address)))) (skip-one)))

;;; ---- field reference (table 4-10) --------------------------------------------------
;;;
;;; "A field starts at the bit specified by FLDSTR and includes the
;;; contiguous FLDLTH bits to the right of that bit." A field past bit 0
;;; (FLDSTR - FLDLTH-1 < 0) is reserved: no effect here *(unverified)*.

(defmacro with-field ((ea lo mask) &body body)
  `(when (>= fs fl)
     (let* ((,ea (enh-ea)) (,lo (- fs fl)) (,mask (ash (- (ash 1 (+ fl 1)) 1) ,lo)))
       (declare (ignorable ,ea))
       ,@body)))

(defc16 sfz (with-field (ea lo mask) (when (= (logand (word ea) mask) 0) (skip-one))))
(defc16 sfn (with-field (ea lo mask) (when (/= (logand (word ea) mask) 0) (skip-one))))
(defc16 lfa (with-field (ea lo mask) (set-ar (ash (logand (word ea) mask) (- lo)))))
(defc16 sfa
  (with-field (ea lo mask)
    (set-word ea (logior (logand (word ea) (logxor #xFFFF mask)) (logand (ash (ar) lo) mask)))))
(defc16 clf (with-field (ea lo mask) (set-word ea (logand (word ea) (logxor #xFFFF mask)))))
(defc16 sef (with-field (ea lo mask) (set-word ea (logior (word ea) mask))))

;;; ---- enhanced skips (table 4-11) ---------------------------------------------------
;;;
;;; Z: "a positive 0 (all bits are 0)", N: not, P: bit 15 0, M: bit 15 1.

(defmacro defeskips (&rest rows)
  `(progn
     ,@(loop for (r . names) in rows
             append (loop for name in names
                          for c in '(:z :n :p :m)
                          collect `(defc16 ,name
                                     (let ((v (reg xreg ,(- r 1))))
                                       (skip-if ,(ecase c
                                                   (:z '(= v 0)) (:n '(/= v 0))
                                                   (:p '(= (bit-at v 15) 0)) (:m '(= (bit-at v 15) 1))))))))))

(defeskips (4 s4z s4n s4p s4m) (1 s1z s1n s1p s1m) (2 s2z s2n s2p s2m) (3 s3z s3n s3p s3m))

;;; ---- decrement and repeat, transfer --------------------------------------------------
;;;
;;; DrP: "Decrement the contents of register r by one. Operation on overflow
;;; is the same as for the ADD instruction. Repeat (go backwards) SK
;;; locations if the contents of register r are positive (bit 15 is 0)".

(defc16 drp
  (add-reg ra #xFFFE)
  (when (= (bit-at (reg-n ra) 15) 0) (jump (- (+ (insn-pc) #x8000) sk))))
(defc16 xfr (set-reg-n rb (reg-n ra)))

;;; ---- miscellaneous (table 4-12): every one privileged ----------------------------------

;; LRG, SRG (figures 4-1, 4-2): the word at P + 1 is the address of X, X
;; the address T of a 10-word table: T + 1 to T + 9 hold R1-R4, Q, A, I,
;; M and the overflow indicator (bit 0). SRG adds 10 to X first and stores;
;; LRG loads and then takes 10 from X *(unverified: the figures' "INCREMENT
;; BY 10" and "DECREMENT BY 10", the order and the overflow's bit read so)*.
(defmacro reg-table (dir tb)
  `(progn
     ,@(loop for k from 1 to 7
             collect (if (eq dir :load)
                         `(set-reg-n ,k (word (+ ,tb ,k)))
                         `(set-word (+ ,tb ,k) (reg-n ,k))))
     ,(if (eq dir :load) `(set-mr (word (+ ,tb 8))) `(set-word (+ ,tb 8) (mr)))
     ,(if (eq dir :load)
          `(setf (cdc16-ovf cpu) (logand (word (+ ,tb 9)) 1))
          `(set-word (+ ,tb 9) (cdc16-ovf cpu)))))

(defc16 lrg
  (privileged
    (let* ((x (word (+ (insn-pc) 1))) (tb (word x)))
      (reg-table :load tb)
      (set-word x (- (+ tb #x10000) 10)))))

(defc16 srg
  (privileged
    (let* ((x (word (+ (insn-pc) 1))) (tb (wrap 16 (+ (word x) 10))))
      (set-word x tb)
      (reg-table :store tb))))

;; no micro memory that can be written ("no operation is executed"), no
;; breakpoint interrupt
(defc16 lmm (privileged nil))
(defc16 cbp (privileged nil))
;; the ports, M05 devices, micro interrupts, micro sequences: active when
;; sys-mode = 1 (sys.lisp), refused in standalone user-mode (sys-mode = 0)
(defc16 sio (privileged (if (/= (cdc16-sys-mode cpu) 0) (cdc16-sys-sio cpu) (refuse +refused-micro+))))
(defc16 sps (privileged (if (/= (cdc16-sys-mode cpu) 0) (cdc16-sys-sps cpu) (refuse +refused-micro+))))
(defc16 dmi (privileged (if (/= (cdc16-sys-mode cpu) 0) (cdc16-sys-dmi cpu) (refuse +refused-micro+))))
(defc16 ems (privileged (if (/= (cdc16-sys-mode cpu) 0) (cdc16-sys-ems cpu) (refuse +refused-micro+))))

;; GPE, GPO: "Set or clear bit 7 of the A register so that bits 0 to 7 have
;; an even [odd] parity"
(defc16 gpe (privileged (set-ar (logior (logand (ar) #xFF7F) (ash (logand (popcnt 7 (ar)) 1) 7)))))
(defc16 gpo (privileged (set-ar (logior (logand (ar) #xFF7F) (ash (- 1 (logand (popcnt 7 (ar)) 1)) 7)))))

;; ASC: "Shift the A register left (end-around) until bits 14 and 15 of the
;; A register are different ... register 1 contains the number of spaces
;; ... If the A register is +-0 ... register 1 contains -0"
(defc16 asc
  (privileged
    (if (or (= (ar) 0) (= (ar) #xFFFF))
        (set-reg xreg 0 #xFFFF)
        (let ((n 0))
          (loop
            (when (/= (bit-at (ar) 14) (bit-at (ar) 15)) (return))
            (set-ar (rotl 16 (ar) 1))
            (setq n (+ n 1)))
          (set-reg xreg 0 n)))))

;; the page modes and registers are kept; addressing stays the 32K mode's
(defc16 apm (privileged (setf (cdc16-pmode cpu) 0)))
(defc16 pm0 (privileged (setf (cdc16-pmode cpu) 1)))
(defc16 pm1 (privileged (setf (cdc16-pmode cpu) 2)))
(defc16 lub (privileged (setf (cdc16-lub cpu) (reg-n ra))))
(defc16 llb (privileged (setf (cdc16-llb cpu) (reg-n ra))))
;; WPR: "Write the contents of register R, bits 0 through 8, into the page
;; register specified by bits 10 through 15 of register R"; RPR reads it to A
(defc16 wpr
  (privileged (let ((v (reg-n ra))) (setf (aref (cdc16-page cpu) (ash v -10)) (logand v #x1FF)))))
(defc16 rpr
  (privileged (set-ar (aref (cdc16-page cpu) (ash (reg-n ra) -10)))))
;; ECC: returns ECC status register in sys-mode, 0 otherwise
(defc16 ecc (privileged (set-ar (if (/= (cdc16-sys-mode cpu) 0) (cdc16-ecc-stat cpu) 0))))
