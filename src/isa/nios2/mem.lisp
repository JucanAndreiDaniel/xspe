;;;; mem.lisp - Altera/Intel Nios II (R1 & R2/CDX) loads, stores, atomics, stack & cache ops.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.nios2)

;;; ---- Load/Store helper macros (MMU/MPU-aware, precise on fault) -----------

(defmacro n2-do-load (dst bits addr &optional sign)
  (let ((fn (intern (format nil "N2-VLOAD~D" bits) :isa.nios2))
        (v (gensym "V")))
    `(let ((,v (,fn cpu ,addr)))
       (when (= (nios2-exc cpu) 0)
         (set-r ,dst ,(if sign `(sext ,bits ,v) v))))))

(defmacro n2-do-store (bits addr val)
  (let ((fn (intern (format nil "N2-VSTORE~D" bits) :isa.nios2)))
    `(,fn cpu ,addr ,val)))

;;; ---- 32-bit R1 & R2 shared loads & stores (16-bit signed offset) -----------

(defnios2 ldb     (:doc "LDB rB, imm16(rA)")          (n2-do-load b 8  (wrap 32 (+ (gr a) (sext 16 imm16))) t))
(defnios2 ldbu    (:doc "LDBU rB, imm16(rA)")         (n2-do-load b 8  (wrap 32 (+ (gr a) (sext 16 imm16)))))
(defnios2 ldh     (:doc "LDH rB, imm16(rA)")          (n2-do-load b 16 (wrap 32 (+ (gr a) (sext 16 imm16))) t))
(defnios2 ldhu    (:doc "LDHU rB, imm16(rA)")         (n2-do-load b 16 (wrap 32 (+ (gr a) (sext 16 imm16)))))
(defnios2 ldw     (:doc "LDW rB, imm16(rA)")          (n2-do-load b 32 (wrap 32 (+ (gr a) (sext 16 imm16)))))

(defnios2 stb     (:doc "STB rB, imm16(rA)")          (n2-do-store 8  (wrap 32 (+ (gr a) (sext 16 imm16))) (gr b)))
(defnios2 sth     (:doc "STH rB, imm16(rA)")          (n2-do-store 16 (wrap 32 (+ (gr a) (sext 16 imm16))) (gr b)))
(defnios2 stw     (:doc "STW rB, imm16(rA)")          (n2-do-store 32 (wrap 32 (+ (gr a) (sext 16 imm16))) (gr b)))

;;; ---- Peripheral-bypassing (*IO) loads/stores (R1: imm16, R2: imm12) --------

(defnios2 ldbio   (:only :r1) (:doc "LDBIO rB, imm16(rA)")  (n2-do-load b 8  (wrap 32 (+ (gr a) (sext 16 imm16))) t))
(defnios2 ldbuio  (:only :r1) (:doc "LDBUIO rB, imm16(rA)") (n2-do-load b 8  (wrap 32 (+ (gr a) (sext 16 imm16)))))
(defnios2 ldhio   (:only :r1) (:doc "LDHIO rB, imm16(rA)")  (n2-do-load b 16 (wrap 32 (+ (gr a) (sext 16 imm16))) t))
(defnios2 ldhuio  (:only :r1) (:doc "LDHUIO rB, imm16(rA)") (n2-do-load b 16 (wrap 32 (+ (gr a) (sext 16 imm16)))))
(defnios2 ldwio   (:only :r1) (:doc "LDWIO rB, imm16(rA)")  (n2-do-load b 32 (wrap 32 (+ (gr a) (sext 16 imm16)))))
(defnios2 stbio   (:only :r1) (:doc "STBIO rB, imm16(rA)")  (n2-do-store 8  (wrap 32 (+ (gr a) (sext 16 imm16))) (gr b)))
(defnios2 sthio   (:only :r1) (:doc "STHIO rB, imm16(rA)")  (n2-do-store 16 (wrap 32 (+ (gr a) (sext 16 imm16))) (gr b)))
(defnios2 stwio   (:only :r1) (:doc "STWIO rB, imm16(rA)")  (n2-do-store 32 (wrap 32 (+ (gr a) (sext 16 imm16))) (gr b)))

(defnios2 ldbio   (:only :r2) (:doc "LDBIO rB, imm12(rA)")  (n2-do-load b 8  (wrap 32 (+ (gr a) (sext 12 imm12))) t))
(defnios2 ldbuio  (:only :r2) (:doc "LDBUIO rB, imm12(rA)") (n2-do-load b 8  (wrap 32 (+ (gr a) (sext 12 imm12)))))
(defnios2 ldhio   (:only :r2) (:doc "LDHIO rB, imm12(rA)")  (n2-do-load b 16 (wrap 32 (+ (gr a) (sext 12 imm12))) t))
(defnios2 ldhuio  (:only :r2) (:doc "LDHUIO rB, imm12(rA)") (n2-do-load b 16 (wrap 32 (+ (gr a) (sext 12 imm12)))))
(defnios2 ldwio   (:only :r2) (:doc "LDWIO rB, imm12(rA)")  (n2-do-load b 32 (wrap 32 (+ (gr a) (sext 12 imm12)))))
(defnios2 stbio   (:only :r2) (:doc "STBIO rB, imm12(rA)")  (n2-do-store 8  (wrap 32 (+ (gr a) (sext 12 imm12))) (gr b)))
(defnios2 sthio   (:only :r2) (:doc "STHIO rB, imm12(rA)")  (n2-do-store 16 (wrap 32 (+ (gr a) (sext 12 imm12))) (gr b)))
(defnios2 stwio   (:only :r2) (:doc "STWIO rB, imm12(rA)")  (n2-do-store 32 (wrap 32 (+ (gr a) (sext 12 imm12))) (gr b)))

;;; ---- Cache maintenance & memory barrier hints ------------------------------

(defnios2 flushd  (:only :r1) (:doc "FLUSHD imm16(rA)")  nil)
(defnios2 flushda (:only :r1) (:doc "FLUSHDA imm16(rA)") nil)
(defnios2 initd   (:only :r1) (:doc "INITD imm16(rA) (privileged)")   (n2-priv-check nil))
(defnios2 initda  (:only :r1) (:doc "INITDA imm16(rA) (privileged)")  (n2-priv-check nil))
(defnios2 flushd  (:only :r2) (:doc "FLUSHD imm12(rA)")  nil)
(defnios2 flushda (:only :r2) (:doc "FLUSHDA imm12(rA)") nil)
(defnios2 initd   (:only :r2) (:doc "INITD imm12(rA) (privileged)")   (n2-priv-check nil))
(defnios2 initda  (:only :r2) (:doc "INITDA imm12(rA) (privileged)")  (n2-priv-check nil))
(defnios2 flushi  (:doc "FLUSHI rA")                     nil)
(defnios2 initi   (:doc "INITI rA (privileged)")         (n2-priv-check nil))
(defnios2 flushp  (:doc "FLUSHP")                        nil)
(defnios2 sync    (:doc "SYNC")                          nil)

;;; ---- R2 Load-Linked / Store-Conditional (LDEX/STEX/LDSEX/STSEX) ------------

(defnios2 ldex    (:only :r2) (:doc "LDEX rC, (rA)")
  (let* ((ea (gr a))
         (v (n2-vload32 cpu ea)))
    (when (= (nios2-exc cpu) 0)
      (setf (nios2-ll-valid cpu) 1 (nios2-ll-addr cpu) ea)
      (set-r c v))))

(defnios2 ldsex   (:only :r2) (:doc "LDSEX rC, (rA)")
  (let* ((ea (gr a))
         (v (n2-vload32 cpu ea)))
    (when (= (nios2-exc cpu) 0)
      (setf (nios2-ll-valid cpu) 1 (nios2-ll-addr cpu) ea)
      (set-r c v))))

(defnios2 stex    (:only :r2) (:doc "STEX rC, rB, (rA)")
  (let ((ea (gr a)))
    (if (and (= (nios2-ll-valid cpu) 1) (= (nios2-ll-addr cpu) ea))
        (progn (n2-vstore32 cpu ea (gr b))
               (when (= (nios2-exc cpu) 0)
                 (setf (nios2-ll-valid cpu) 0)
                 (set-r c 1)))
        (progn (setf (nios2-ll-valid cpu) 0)
               (set-r c 0)))))

(defnios2 stsex   (:only :r2) (:doc "STSEX rC, rB, (rA)")
  (let ((ea (gr a)))
    (if (and (= (nios2-ll-valid cpu) 1) (= (nios2-ll-addr cpu) ea))
        (progn (n2-vstore32 cpu ea (gr b))
               (when (= (nios2-exc cpu) 0)
                 (setf (nios2-ll-valid cpu) 0)
                 (set-r c 1)))
        (progn (setf (nios2-ll-valid cpu) 0)
               (set-r c 0)))))

;;; ---- R2 Load/Store Multiple (LDWM / STWM) ----------------------------------

(defun n2-ldwm-reg (rs bit)
  "Map bit 0..11 of regmask with register set RS (0: r2..r13, 1: r14..r23,fp,ra) -> GPR."
  (declare (type (unsigned-byte 1) rs) (type (unsigned-byte 4) bit))
  (if (= rs 0)
      (+ 2 bit)
      (case bit (10 28) (11 31) (t (+ 14 bit)))))

(defnios2 ldwm    (:only :r2) (:doc "LDWM {reglist}, (rA)[--/++][,writeback][,ret]")
  (let ((ea (gr a)))
    (if (= id 1)
        (dotimes (k 12)
          (when (and (= (nios2-exc cpu) 0) (= (bit-at regmask k) 1))
            (let ((v (n2-vload32 cpu ea)))
              (when (= (nios2-exc cpu) 0)
                (set-r (n2-ldwm-reg rs k) v)
                (setq ea (wrap 32 (+ ea 4)))))))
        (loop for k from 11 downto 0 do
          (when (and (= (nios2-exc cpu) 0) (= (bit-at regmask k) 1))
            (setq ea (wrap 32 (- ea 4)))
            (let ((v (n2-vload32 cpu ea)))
              (when (= (nios2-exc cpu) 0)
                (set-r (n2-ldwm-reg rs k) v))))))
    (when (= (nios2-exc cpu) 0)
      (when (= wb 1) (set-r a ea))
      (when (= pc 1) (branch-to (gr 31))))))

(defnios2 stwm    (:only :r2) (:doc "STWM {reglist}, (rA)[--/++][,writeback]")
  (let ((ea (gr a)))
    (if (= id 1)
        (dotimes (k 12)
          (when (and (= (nios2-exc cpu) 0) (= (bit-at regmask k) 1))
            (n2-vstore32 cpu ea (gr (n2-ldwm-reg rs k)))
            (setq ea (wrap 32 (+ ea 4)))))
        (loop for k from 11 downto 0 do
          (when (and (= (nios2-exc cpu) 0) (= (bit-at regmask k) 1))
            (setq ea (wrap 32 (- ea 4)))
            (n2-vstore32 cpu ea (gr (n2-ldwm-reg rs k))))))
    (when (and (= (nios2-exc cpu) 0) (= wb 1))
      (set-r a ea))))

;;; ---- 16-bit R2 CDX loads, stores & stack ops -------------------------------

(defnios2 ldbu.n  (:only :r2) (:doc "LDBU.N rB3, imm4(rA3)")
  (n2-do-load (n2-reg3 b3) 8  (wrap 32 (+ (gr (n2-reg3 a3)) imm4))))
(defnios2 ldhu.n  (:only :r2) (:doc "LDHU.N rB3, 2*imm4(rA3)")
  (n2-do-load (n2-reg3 b3) 16 (wrap 32 (+ (gr (n2-reg3 a3)) (ash imm4 1)))))
(defnios2 ldw.n   (:only :r2) (:doc "LDW.N rB3, 4*imm4(rA3)")
  (n2-do-load (n2-reg3 b3) 32 (wrap 32 (+ (gr (n2-reg3 a3)) (ash imm4 2)))))
(defnios2 ldwsp.n (:only :r2) (:doc "LDWSP.N rB, 4*imm5(sp)")
  (n2-do-load b 32 (wrap 32 (+ (gr 27) (ash imm5 2)))))

(defnios2 stb.n   (:only :r2) (:doc "STB.N rB3, imm4(rA3)")
  (n2-do-store 8  (wrap 32 (+ (gr (n2-reg3 a3)) imm4)) (gr (n2-reg3 b3))))
(defnios2 sth.n   (:only :r2) (:doc "STH.N rB3, 2*imm4(rA3)")
  (n2-do-store 16 (wrap 32 (+ (gr (n2-reg3 a3)) (ash imm4 1))) (gr (n2-reg3 b3))))
(defnios2 stw.n   (:only :r2) (:doc "STW.N rB3, 4*imm4(rA3)")
  (n2-do-store 32 (wrap 32 (+ (gr (n2-reg3 a3)) (ash imm4 2))) (gr (n2-reg3 b3))))
(defnios2 stwsp.n (:only :r2) (:doc "STWSP.N rB, 4*imm5(sp)")
  (n2-do-store 32 (wrap 32 (+ (gr 27) (ash imm5 2))) (gr b)))
(defnios2 stbz.n  (:only :r2) (:doc "STBZ.N zero, imm6(rA3)")
  (n2-do-store 8  (wrap 32 (+ (gr (n2-reg3 a3)) imm6)) 0))
(defnios2 stwz.n  (:only :r2) (:doc "STWZ.N zero, 4*imm6(rA3)")
  (n2-do-store 32 (wrap 32 (+ (gr (n2-reg3 a3)) (ash imm6 2))) 0))

(defnios2 spaddi.n (:only :r2) (:doc "SPADDI.N rA3, sp, 4*imm7")
  (set-r (n2-reg3 a3) (+ (gr 27) (ash imm7 2))))
(defnios2 spinci.n (:only :r2) (:doc "SPINCI.N 4*imm7")
  (set-r 27 (+ (gr 27) (ash imm7 2))))
(defnios2 spdeci.n (:only :r2) (:doc "SPDECI.N 4*imm7")
  (set-r 27 (- (gr 27) (ash imm7 2))))

(defnios2 push.n  (:only :r2) (:doc "PUSH.N {ra[,fp][,r16..rN]}, 4*imm4")
  (let ((sp (gr 27)))
    (setq sp (wrap 32 (- sp 4))) (n2-vstore32 cpu sp (gr 31))
    (when (and (= (nios2-exc cpu) 0) (= fp 1))
      (setq sp (wrap 32 (- sp 4))) (n2-vstore32 cpu sp (gr 28)))
    (when (and (= (nios2-exc cpu) 0) (= cs 1))
      (loop for k from regrange downto 0 do
        (when (= (nios2-exc cpu) 0)
          (setq sp (wrap 32 (- sp 4)))
          (n2-vstore32 cpu sp (gr (+ 16 k))))))
    (when (= (nios2-exc cpu) 0)
      (set-r 27 (- sp (ash imm4 2))))))

(defnios2 pop.n   (:only :r2) (:doc "POP.N {ra[,fp][,r16..rN]}, 4*imm4")
  (let ((sp (wrap 32 (+ (gr 27) (ash imm4 2)))))
    (when (= cs 1)
      (loop for k from 0 to regrange do
        (when (= (nios2-exc cpu) 0)
          (let ((v (n2-vload32 cpu sp)))
            (when (= (nios2-exc cpu) 0)
              (set-r (+ 16 k) v)
              (setq sp (wrap 32 (+ sp 4))))))))
    (when (and (= (nios2-exc cpu) 0) (= fp 1))
      (let ((v (n2-vload32 cpu sp)))
        (when (= (nios2-exc cpu) 0)
          (set-r 28 v)
          (setq sp (wrap 32 (+ sp 4))))))
    (when (= (nios2-exc cpu) 0)
      (let ((ra (n2-vload32 cpu sp)))
        (when (= (nios2-exc cpu) 0)
          (set-r 31 ra)
          (setq sp (wrap 32 (+ sp 4)))
          (set-r 27 sp)
          (branch-to (gr 31)))))))
