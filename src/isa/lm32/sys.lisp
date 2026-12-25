;;;; sys.lisp - LatticeMico32 CSR table, JTAG UART, hardware breakpoints & watchpoints.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [LM32PRM] chapter 2 (Control and Status Registers & Debug):
;;;;   IE (0x00), IM (0x01), IP (0x02, W1C), ICC (0x03, WO), DCC (0x04, WO),
;;;;   CC (0x05, RO), CFG (0x06, RO), EBA (0x07, 256B-aligned), DC (0x08, WO),
;;;;   DEBA (0x09, 256B-aligned), CFG2 (0x0A, RO), JTX (0x0E), JRX (0x0F),
;;;;   BP0..3 (0x10..0x13, WO), WP0..3 (0x18..0x1B, WO).

(in-package :isa.lm32)

;;; ---- CFG & CFG2 read-only configuration words -----------------------------

(defun lm32-cfg-word ()
  "Build CFG CSR (index 6) reflecting active model hardware features ([LM32PRM] Table 4):
   M[0], D[1], S[2], U[3], X[4], CC[5], IC[6], DC[7], G[8], H[9], J[11],
   INT=32[17:12], BP=4[21:18], WP=4[25:22], REV=3[31:26]."
  (with-isa (lm32)
    (logior (ash 3 26)                                ; REV = 3
            (ash 4 22)                                ; WP = 4 watchpoints
            (ash 4 18)                                ; BP = 4 breakpoints
            (ash 32 12)                               ; INT = 32 interrupts
            #x0BE0                                    ; J(11), H(9), G(8), DC(7), IC(6), CC(5)
            (if (model-has :mul)     #x01 0)          ; M
            (if (model-has :div)     #x02 0)          ; D
            (if (model-has :barrel)  #x04 0)          ; S
            (if (model-has :user)    #x08 0)          ; U
            (if (model-has :signext) #x10 0))))       ; X

(defun lm32-cfg2-word ()
  "Build CFG2 extended configuration CSR (index 10)."
  0)

;;; ---- Declarative CSR table macro (RCSR / WCSR) ----------------------------

(defmacro def-lm32-csr-table (&body entries)
  "Generate LM32-CSR-READ and LM32-CSR-WRITE from a declarative CSR table.
   Each entry is (idx-const &key read write mask ro wo)."
  `(progn
     (defun lm32-csr-read (cpu idx)
       "Read LatticeMico32 CSR IDX (0..31) ([LM32PRM] RCSR)."
       (declare (type lm32 cpu) (type (unsigned-byte 8) idx))
       (let ((i (logand idx 31))
             (csr (lm32-csr cpu)))
         (declare (type (unsigned-byte 8) i))
         (cond
           ,@(loop for e in entries
                   for pl = (rest e)
                   for rf = (getf pl :read)
                   for wo = (getf pl :wo)
                   when (or rf wo)
                     collect `((= i ,(first e)) ,(if wo 0 rf)))
           (t (aref csr i)))))
     (defun lm32-csr-write (cpu idx val)
       "Write VAL to LatticeMico32 CSR IDX (0..31) ([LM32PRM] WCSR)."
       (declare (type lm32 cpu) (type (unsigned-byte 8) idx) (type (unsigned-byte 32) val))
       (let ((i (logand idx 31))
             (v (wrap 32 val))
             (csr (lm32-csr cpu)))
         (declare (type (unsigned-byte 8) i) (type (unsigned-byte 32) v))
         (cond
           ,@(loop for e in entries
                   for pl = (rest e)
                   for wf = (getf pl :write)
                   for m = (getf pl :mask)
                   for ro = (getf pl :ro)
                   collect `((= i ,(first e))
                             ,(cond
                                (ro nil)
                                (wf wf)
                                (m `(setf (aref csr i) (logand v ,m)))
                                (t `(setf (aref csr i) v)))))
           (t (setf (aref csr i) v))))
       nil)))

(def-lm32-csr-table
  (+csr-ie+   :mask #x00000007)
  (+csr-im+)
  (+csr-ip+   :write (setf (aref csr +csr-ip+) (logandc2 (aref csr +csr-ip+) v)))
  (+csr-icc+  :wo t :write (setf (lm32-icc-count cpu) (wrap 32 (+ (lm32-icc-count cpu) 1))))
  (+csr-dcc+  :wo t :write (setf (lm32-dcc-count cpu) (wrap 32 (+ (lm32-dcc-count cpu) 1))))
  (+csr-cc+   :ro t)
  (+csr-cfg+  :read (lm32-cfg-word) :ro t)
  (+csr-eba+  :mask #xFFFFFF00)
  (+csr-dc+   :wo t :mask #x000003FF)
  (+csr-deba+ :mask #xFFFFFF00)
  (+csr-cfg2+ :read (lm32-cfg2-word) :ro t)
  (+csr-jtx+  :write (setf (aref csr +csr-jtx+) (logior #x100 (logand v #xFF))))
  (+csr-jrx+  :read (let ((w (aref csr +csr-jrx+)))
                      (setf (aref csr +csr-jrx+) (logand w #xFF))
                      w)
              :ro t)
  (+csr-bp0+  :wo t :mask #xFFFFFFFD)
  (+csr-bp1+  :wo t :mask #xFFFFFFFD)
  (+csr-bp2+  :wo t :mask #xFFFFFFFD)
  (+csr-bp3+  :wo t :mask #xFFFFFFFD)
  (+csr-wp0+  :wo t)
  (+csr-wp1+  :wo t)
  (+csr-wp2+  :wo t)
  (+csr-wp3+  :wo t))

;;; ---- JTAG UART host-side helpers ------------------------------------------

(defun lm32-jrx-push (cpu byte)
  "Deliver BYTE from host debugger into JRX CSR (sets VALID bit 8)."
  (declare (type lm32 cpu) (type (unsigned-byte 8) byte))
  (setf (aref (lm32-csr cpu) +csr-jrx+) (logior #x100 byte))
  nil)

(defun lm32-jtx-pop (cpu)
  "Read pending JTX word (#x100|byte if full, else 0) and clear FULL bit 8."
  (declare (type lm32 cpu))
  (let* ((csr (lm32-csr cpu))
         (w (aref csr +csr-jtx+)))
    (declare (type (unsigned-byte 32) w))
    (setf (aref csr +csr-jtx+) (logand w #xFF))
    w))

;;; ---- Hardware breakpoints (BP0..3) and watchpoints (WP0..3) ---------------

(defun lm32-bp-match-p (cpu pc)
  "Return 1 if PC matches any enabled hardware breakpoint BP0..3 (bit 0 = E), else 0."
  (declare (type lm32 cpu) (type (unsigned-byte 32) pc))
  (let ((csr (lm32-csr cpu))
        (hit 0))
    (declare (type (unsigned-byte 8) hit))
    (dotimes (k 4)
      (let ((bp (aref csr (+ +csr-bp0+ k))))
        (declare (type (unsigned-byte 32) bp))
        (when (and (/= (logand bp 1) 0) (= (logand bp #xFFFFFFFC) pc))
          (setq hit 1))))
    hit))

(defun lm32-wp-match-p (cpu addr is-write)
  "Return 1 if data address ADDR matches any enabled watchpoint WP0..3 per DC.C0..C3."
  (declare (type lm32 cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) is-write))
  (let* ((csr (lm32-csr cpu))
         (dc (aref csr +csr-dc+))
         (want (if (/= is-write 0) 2 1))
         (hit 0))
    (declare (type (unsigned-byte 32) dc) (type (unsigned-byte 8) want hit))
    (when (/= (logand dc #x3FC) 0)
      (dotimes (k 4)
        (let ((mode (logand (ash dc (- (+ 2 (ash k 1)))) 3)))
          (declare (type (unsigned-byte 8) mode))
          (when (and (/= (logand mode want) 0)
                     (= (aref csr (+ +csr-wp0+ k)) addr))
            (setq hit 1)))))
    hit))
