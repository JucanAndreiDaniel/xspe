;;;; ldm.lisp - AArch32 loads and stores of several registers: the Sail's execute functions, and A32's encodings of them.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As int.lisp. The registers of the list go to (or come from) ascending
;;;; words from the start address, the lowest register at the lowest
;;;; address: Rn (IA), Rn + 4 (IB), Rn - 4n + 4 (DA), Rn - 4n (DB), n the
;;;; count. The Sail's loop over the list is unrolled when the body expands.
;;;; MemS: a start address not word-aligned raises :alignment (Arm ARM
;;;; G2.4.2, the multiple transfers), before anything is written. A load of
;;;; the pc is LoadWritePC; a write-back to a register the list loads is
;;;; UNKNOWN, (undefined 32); a store of the base after the list's lowest
;;;; register with write-back stores an UNKNOWN value.

(in-package :isa.a32)

(defmacro list-start (base count mode)
  (ecase mode
    (:ia base)
    (:ib `(wrap 32 (+ ,base 4)))
    (:da `(wrap 32 (+ (- ,base (* 4 ,count)) 4)))
    (:db `(wrap 32 (- ,base (* 4 ,count))))))
(defmacro list-wback (base count mode)
  (if (member mode '(:ia :ib)) `(wrap 32 (+ ,base (* 4 ,count))) `(wrap 32 (- ,base (* 4 ,count)))))

;;; ---- the execute functions ---------------------------------------------------------

;; LDM, LDMIB, LDMDA, LDMDB ([instrs32] LDM_Op_A ...): R0-R14 of the list,
;; then the pc; the write-back of Rn + or - 4n
(defmacro ldm-op (n registers wback mode)
  (let ((base (gensym "BASE")) (count (gensym "COUNT")) (addr (gensym "ADDR")) (list (gensym "LIST")))
    `(let* ((,list ,registers) (,base (r ,n)) (,count (popcnt 16 ,list)) (,addr (list-start ,base ,count ,mode)))
       (if (/= (logand ,addr 3) 0)
           (raise :alignment)
           (progn
             ,@(loop for i below 15
                     collect `(when (= (bit-at ,list ,i) 1)
                                (set-r ,i (mem 32 ,addr))
                                (setq ,addr (wrap 32 (+ ,addr 4)))))
             (when ,wback
               (set-r ,n (if (= (bit-at ,list ,n) 0) (list-wback ,base ,count ,mode) (undefined 32))))
             (when (= (bit-at ,list 15) 1) (load-write-pc (mem 32 ,addr))))))))

;; STM, STMIB, STMDA, STMDB ([instrs32] STM_Op_A ...): R0-R14 of the list,
;; then the pc (PCStoreValue); the write-back of Rn + or - 4n
(defmacro stm-op (n registers wback mode)
  (let ((base (gensym "BASE")) (count (gensym "COUNT")) (addr (gensym "ADDR")) (list (gensym "LIST")))
    `(let* ((,list ,registers) (,base (r ,n)) (,count (popcnt 16 ,list)) (,addr (list-start ,base ,count ,mode)))
       (if (/= (logand ,addr 3) 0)
           (raise :alignment)
           (progn
             ,@(loop for i below 15
                     collect `(when (= (bit-at ,list ,i) 1)
                                (set-mem 32 ,addr (if (and (= ,i ,n) ,wback (/= ,i (ctz 16 ,list)))
                                                      (undefined 32)
                                                      (r ,i)))
                                (setq ,addr (wrap 32 (+ ,addr 4)))))
             (when (= (bit-at ,list 15) 1) (set-mem 32 ,addr (r 15)))
             (when ,wback (set-r ,n (list-wback ,base ,count ,mode))))))))

;;; ---- A32 ------------------------------------------------------------------------------
;; Rn 15 and an empty list are UNPREDICTABLE, and so is a load with
;; write-back to a register of the list
(defmacro ldm-a32 (mode)
  `(if (or (= rn 15) (= register-list 0) (and (= w 1) (= (bit-at register-list rn) 1)))
       (raise :unpredictable)
       (ldm-op rn register-list (= w 1) ,mode)))
(defmacro stm-a32 (mode)
  `(if (or (= rn 15) (= register-list 0))
       (raise :unpredictable)
       (stm-op rn register-list (= w 1) ,mode)))
(defa32 ldm-a1 (ldm-a32 :ia))
(defa32 ldmib-a1 (ldm-a32 :ib))
(defa32 ldmda-a1 (ldm-a32 :da))
(defa32 ldmdb-a1 (ldm-a32 :db))
(defa32 stm-a1 (stm-a32 :ia))
(defa32 stmib-a1 (stm-a32 :ib))
(defa32 stmda-a1 (stm-a32 :da))
(defa32 stmdb-a1 (stm-a32 :db))
