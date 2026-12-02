;;;; ldst.lisp - AArch32 loads and stores of one register or two: the Sail's execute functions, and A32's encodings of them.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As int.lisp. The address is Rn plus or minus the offset (ADD); INDEX
;;;; picks the offset address or Rn itself (post-indexed); WBACK writes the
;;;; offset address back to Rn. Single accesses are MemU's: any alignment
;;;; (SCTLR.A = 0, ARMv8-A). LDRD and STRD are MemA's: a word that is not
;;;; aligned raises :alignment. The unprivileged forms (LDRT, STRT ...) are
;;;; the plain ones at EL0, post-indexed. A load of the pc (LoadWritePC)
;;;; from an address not word-aligned is UNPREDICTABLE. A body raises before
;;;; it writes anything (docs/norm.md, topic 3).

(in-package :isa.a32)

;; Rn plus or minus OFFSET, and the address the access uses
(defmacro with-address ((addr oa) (n offset add index) &body body)
  (let ((base (gensym "BASE")))
    `(let* ((,base (r ,n))
            (,oa (wrap 32 (if ,add (+ ,base ,offset) (- ,base ,offset))))
            (,addr (if ,index ,oa ,base)))
       ,@body)))

;; the value a load of SIZE bytes gives: zero- or sign-extended
(defmacro load-value (size addr signed)
  (let ((v `(mem ,(* 8 size) ,addr)))
    (if (and signed (< size 4)) `(wrap 32 (sext ,(* 8 size) ,v)) v)))

;;; ---- the execute functions ---------------------------------------------------------

;; LDR, LDRB, LDRH, LDRSB, LDRSH (immediate, register; [instrs32]
;; LDR_i_OpA ... LDRSH_r_Op_A) and the unprivileged forms: data, then the
;; write-back, then Rt (LoadWritePC for a word into the pc)
(defmacro load-op (size signed tt n offset add index wback)
  (let ((addr (gensym "ADDR")) (oa (gensym "OA")) (data (gensym "DATA")))
    `(with-address (,addr ,oa) (,n ,offset ,add ,index)
       (let ((,data (load-value ,size ,addr ,signed)))
         ,(if (= size 4)
              `(if (and (= ,tt 15) (/= (logand ,addr 3) 0))
                   (raise :unpredictable)
                   (progn
                     (when ,wback (set-r ,n ,oa))
                     (if (= ,tt 15) (load-write-pc ,data) (set-r ,tt ,data))))
              `(progn
                 (when ,wback (set-r ,n ,oa))
                 (set-r ,tt ,data)))))))

;; the literal forms ([instrs32] LDR_l_Op_A ...): from Align(PC, 4)
;; plus or minus the offset, with no write-back
(defmacro load-literal-op (size signed tt add imm32)
  (let ((addr (gensym "ADDR")) (data (gensym "DATA")))
    `(let* ((,addr (wrap 32 (if ,add (+ (pc-align4) ,imm32) (- (pc-align4) ,imm32))))
            (,data (load-value ,size ,addr ,signed)))
       ,(if (= size 4)
            `(if (and (= ,tt 15) (/= (logand ,addr 3) 0))
                 (raise :unpredictable)
                 (if (= ,tt 15) (load-write-pc ,data) (set-r ,tt ,data)))
            `(set-r ,tt ,data)))))

;; STR, STRB, STRH ([instrs32] STR_i_OpA ... STRH_r_Op_A) and the
;; unprivileged forms: Rt (the pc's PCStoreValue, R15) at the address,
;; then the write-back
(defmacro store-op (size tt n offset add index wback)
  (let ((addr (gensym "ADDR")) (oa (gensym "OA")))
    `(with-address (,addr ,oa) (,n ,offset ,add ,index)
       (set-mem ,(* 8 size) ,addr ,(if (= size 4) `(r ,tt) `(logand (r ,tt) ,(ones (* 8 size)))))
       (when ,wback (set-r ,n ,oa)))))

;; LDRD ([instrs32] LDRD_i_Op_A, LDRD_r_Op_A): Rt from the address, Rt2
;; from the next word, then the write-back; MemA: word-aligned. A32's Rt2
;; is Rt + 1, T32's a field
(defmacro loadd-op (tt t2 n offset add index wback)
  (let ((addr (gensym "ADDR")) (oa (gensym "OA")))
    `(with-address (,addr ,oa) (,n ,offset ,add ,index)
       (if (/= (logand ,addr 3) 0)
           (raise :alignment)
           (let ((lo (mem 32 ,addr)) (hi (mem 32 (wrap 32 (+ ,addr 4)))))
             (set-r ,tt lo)
             (set-r ,t2 hi)
             (when ,wback (set-r ,n ,oa)))))))
(defmacro loadd-literal-op (tt t2 add imm32)
  (let ((addr (gensym "ADDR")))
    `(let ((,addr (wrap 32 (if ,add (+ (pc-align4) ,imm32) (- (pc-align4) ,imm32)))))
       (if (/= (logand ,addr 3) 0)
           (raise :alignment)
           (let ((lo (mem 32 ,addr)) (hi (mem 32 (wrap 32 (+ ,addr 4)))))
             (set-r ,tt lo)
             (set-r ,t2 hi))))))

;; STRD ([instrs32] STRD_i_Op_A, STRD_r_Op_A)
(defmacro stored-op (tt t2 n offset add index wback)
  (let ((addr (gensym "ADDR")) (oa (gensym "OA")))
    `(with-address (,addr ,oa) (,n ,offset ,add ,index)
       (if (/= (logand ,addr 3) 0)
           (raise :alignment)
           (progn
             (set-mem 32 ,addr (r ,tt))
             (set-mem 32 (wrap 32 (+ ,addr 4)) (r ,t2))
             (when ,wback (set-r ,n ,oa)))))))

;;; ---- A32's operands --------------------------------------------------------------------
;; P U W: index, add, write-back (P 0 or W 1)
(defmacro p-index () '(= p 1))
(defmacro u-add () '(= u 1))
(defmacro pw-wback () '(or (= p 0) (= w 1)))
(defmacro imm8hl () '(logior (ash imm4h 4) imm4l))
;; Rm shifted by DecodeImmShift (the offset of the register forms)
(defmacro offset-shifted () '(shift-value (r rm) (imm-shift-type stype imm5) (imm-shift-amount stype imm5) (reg-field cpsr c)))

(defmacro unpredictable-if (test &body body) `(if ,test (raise :unpredictable) (progn ,@body)))

;;; ---- A32: LDR, LDRB, STR, STRB (immediate, literal, register) --------------------------
;; P 0 with W 1 is the unprivileged form's (LDRT ...), taken first; Rn 1111
;; is the literal form's, taken first, where P 0 W 1 would be LDRT with Rn
;; 15: UNPREDICTABLE, as any write-back of a literal form
(defa32 ldr-i-a1 (unpredictable-if (and (pw-wback) (= rn rt))
                   (load-op 4 nil rt rn imm12 (u-add) (p-index) (pw-wback))))
(defa32 ldr-l-a1 (unpredictable-if (pw-wback) (load-literal-op 4 nil rt (u-add) imm12)))
(defa32 ldr-r-a1 (unpredictable-if (or (= rm 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                   (load-op 4 nil rt rn (offset-shifted) (u-add) (p-index) (pw-wback))))
(defa32 ldrb-i-a1 (unpredictable-if (or (= rt 15) (and (pw-wback) (= rn rt)))
                    (load-op 1 nil rt rn imm12 (u-add) (p-index) (pw-wback))))
(defa32 ldrb-l-a1 (unpredictable-if (or (= rt 15) (pw-wback)) (load-literal-op 1 nil rt (u-add) imm12)))
(defa32 ldrb-r-a1 (unpredictable-if (or (= rt 15) (= rm 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                    (load-op 1 nil rt rn (offset-shifted) (u-add) (p-index) (pw-wback))))
(defa32 str-i-a1 (unpredictable-if (and (pw-wback) (or (= rn 15) (= rn rt)))
                   (store-op 4 rt rn imm12 (u-add) (p-index) (pw-wback))))
(defa32 str-r-a1 (unpredictable-if (or (= rm 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                   (store-op 4 rt rn (offset-shifted) (u-add) (p-index) (pw-wback))))
(defa32 strb-i-a1 (unpredictable-if (or (= rt 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                    (store-op 1 rt rn imm12 (u-add) (p-index) (pw-wback))))
(defa32 strb-r-a1 (unpredictable-if (or (= rt 15) (= rm 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                    (store-op 1 rt rn (offset-shifted) (u-add) (p-index) (pw-wback))))

;;; ---- A32: LDRH, LDRSB, LDRSH, STRH (immediate, literal, register) -----------------------
;; the register forms' offset is Rm, unshifted
(defa32 ldrh-i-a1 (unpredictable-if (or (= rt 15) (and (pw-wback) (= rn rt)))
                    (load-op 2 nil rt rn (imm8hl) (u-add) (p-index) (pw-wback))))
(defa32 ldrh-l-a1 (unpredictable-if (or (= rt 15) (pw-wback)) (load-literal-op 2 nil rt (u-add) (imm8hl))))
(defa32 ldrh-r-a1 (unpredictable-if (or (= rt 15) (= rm 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                    (load-op 2 nil rt rn (r rm) (u-add) (p-index) (pw-wback))))
(defa32 ldrsb-i-a1 (unpredictable-if (or (= rt 15) (and (pw-wback) (= rn rt)))
                     (load-op 1 t rt rn (imm8hl) (u-add) (p-index) (pw-wback))))
(defa32 ldrsb-l-a1 (unpredictable-if (or (= rt 15) (pw-wback)) (load-literal-op 1 t rt (u-add) (imm8hl))))
(defa32 ldrsb-r-a1 (unpredictable-if (or (= rt 15) (= rm 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                     (load-op 1 t rt rn (r rm) (u-add) (p-index) (pw-wback))))
(defa32 ldrsh-i-a1 (unpredictable-if (or (= rt 15) (and (pw-wback) (= rn rt)))
                     (load-op 2 t rt rn (imm8hl) (u-add) (p-index) (pw-wback))))
(defa32 ldrsh-l-a1 (unpredictable-if (or (= rt 15) (pw-wback)) (load-literal-op 2 t rt (u-add) (imm8hl))))
(defa32 ldrsh-r-a1 (unpredictable-if (or (= rt 15) (= rm 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                     (load-op 2 t rt rn (r rm) (u-add) (p-index) (pw-wback))))
(defa32 strh-i-a1 (unpredictable-if (or (= rt 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                    (store-op 2 rt rn (imm8hl) (u-add) (p-index) (pw-wback))))
(defa32 strh-r-a1 (unpredictable-if (or (= rt 15) (= rm 15) (and (pw-wback) (or (= rn 15) (= rn rt))))
                    (store-op 2 rt rn (r rm) (u-add) (p-index) (pw-wback))))

;;; ---- A32: LDRD, STRD (immediate, literal, register) -------------------------------------
;; Rt odd, Rt2 (Rt + 1) the pc, P 0 with W 1, and a write-back to Rt or Rt2 are UNPREDICTABLE
(defa32 ldrd-i-a1 (unpredictable-if (or (= (logand rt 1) 1) (and (= p 0) (= w 1)) (= rt 14)
                                        (and (pw-wback) (or (= rn rt) (= rn (+ rt 1)))))
                    (loadd-op rt (+ rt 1) rn (imm8hl) (u-add) (p-index) (pw-wback))))
(defa32 ldrd-l-a1 (unpredictable-if (or (= (logand rt 1) 1) (= rt 14)) (loadd-literal-op rt (+ rt 1) (u-add) (imm8hl))))
(defa32 ldrd-r-a1 (unpredictable-if (or (= (logand rt 1) 1) (and (= p 0) (= w 1)) (= rt 14) (= rm 15) (= rm rt)
                                        (= rm (+ rt 1)) (and (pw-wback) (or (= rn 15) (= rn rt) (= rn (+ rt 1)))))
                    (loadd-op rt (+ rt 1) rn (r rm) (u-add) (p-index) (pw-wback))))
(defa32 strd-i-a1 (unpredictable-if (or (= (logand rt 1) 1) (and (= p 0) (= w 1)) (= rt 14)
                                        (and (pw-wback) (or (= rn 15) (= rn rt) (= rn (+ rt 1)))))
                    (stored-op rt (+ rt 1) rn (imm8hl) (u-add) (p-index) (pw-wback))))
(defa32 strd-r-a1 (unpredictable-if (or (= (logand rt 1) 1) (and (= p 0) (= w 1)) (= rt 14) (= rm 15)
                                        (and (pw-wback) (or (= rn 15) (= rn rt) (= rn (+ rt 1)))))
                    (stored-op rt (+ rt 1) rn (r rm) (u-add) (p-index) (pw-wback))))

;;; ---- A32: the unprivileged forms (LDRT ... STRHT), post-indexed ------------------------
;; Rn 15 and Rn = Rt are UNPREDICTABLE, and Rt 15 but for STRT's; A2's Rm 15 too
(defmacro unpriv (form &key (rt15 t) reg)
  `(unpredictable-if (or ,@(when rt15 '((= rt 15))) (= rn 15) (= rn rt) ,@(when reg '((= rm 15)))) ,form))
(defa32 ldrt-a1 (unpriv (load-op 4 nil rt rn imm12 (u-add) nil t)))
(defa32 ldrt-a2 (unpriv (load-op 4 nil rt rn (offset-shifted) (u-add) nil t) :reg t))
(defa32 ldrbt-a1 (unpriv (load-op 1 nil rt rn imm12 (u-add) nil t)))
(defa32 ldrbt-a2 (unpriv (load-op 1 nil rt rn (offset-shifted) (u-add) nil t) :reg t))
(defa32 ldrht-a1 (unpriv (load-op 2 nil rt rn (imm8hl) (u-add) nil t)))
(defa32 ldrht-a2 (unpriv (load-op 2 nil rt rn (r rm) (u-add) nil t) :reg t))
(defa32 ldrsbt-a1 (unpriv (load-op 1 t rt rn (imm8hl) (u-add) nil t)))
(defa32 ldrsbt-a2 (unpriv (load-op 1 t rt rn (r rm) (u-add) nil t) :reg t))
(defa32 ldrsht-a1 (unpriv (load-op 2 t rt rn (imm8hl) (u-add) nil t)))
(defa32 ldrsht-a2 (unpriv (load-op 2 t rt rn (r rm) (u-add) nil t) :reg t))
(defa32 strt-a1 (unpriv (store-op 4 rt rn imm12 (u-add) nil t) :rt15 nil))
(defa32 strt-a2 (unpriv (store-op 4 rt rn (offset-shifted) (u-add) nil t) :rt15 nil :reg t))
(defa32 strbt-a1 (unpriv (store-op 1 rt rn imm12 (u-add) nil t)))
(defa32 strbt-a2 (unpriv (store-op 1 rt rn (offset-shifted) (u-add) nil t) :reg t))
(defa32 strht-a1 (unpriv (store-op 2 rt rn (imm8hl) (u-add) nil t)))
(defa32 strht-a2 (unpriv (store-op 2 rt rn (r rm) (u-add) nil t) :reg t))
