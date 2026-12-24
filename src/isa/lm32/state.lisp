;;;; state.lisp - LatticeMico32 architected state, CSRs, control flow and memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 32 32-bit GPRs (r0 hardwired 0, r26=gp, r27=fp, r28=sp, r29=ra, r30=ea, r31=ba),
;;;; 32 Control & Status Registers (IE, IM, IP, ICC, DCC, CC, CFG, EBA, DC, DEBA, CFG2,
;;;; JTX, JRX, BP0..3, WP0..3), 32-bit big-endian memory, zero branch delay slots.

(in-package :isa.lm32)

(defisa lm32 :width 32 :endian :big :state lm32
  :doc "LatticeMico32 32-bit big-endian RISC")

(defstruct (lm32 (:conc-name lm32-))
  (r (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (csr (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 8))
  (user-op 0 :type (unsigned-byte 16)))

;; CSR indices (LatticeMico32 Processor Reference Manual)
(defconstant +csr-ie+   0)
(defconstant +csr-im+   1)
(defconstant +csr-ip+   2)
(defconstant +csr-icc+  3)
(defconstant +csr-dcc+  4)
(defconstant +csr-cc+   5)
(defconstant +csr-cfg+  6)
(defconstant +csr-eba+  7)
(defconstant +csr-dc+   8)
(defconstant +csr-deba+ 9)
(defconstant +csr-cfg2+ 10)

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)
(defconstant +exc-break+ 2)
(defconstant +exc-scall+ 3)
(defconstant +exc-divide-zero+ 4)
(defconstant +exc-bus-error+ 5)
(defconstant +exc-user+ 6)

(defexceptions lm32 :place (lm32-exc cpu)
  :kinds ((:illegal +exc-illegal+)
          (:break +exc-break+)
          (:scall +exc-scall+)
          (:divide-zero +exc-divide-zero+)
          (:bus-error +exc-bus-error+)
          (:user +exc-user+)))

(defregs lm32
  (gpr :count 32 :width 32 :zero 0 :role :gpr :slot lm32-r)
  (csr :count 32 :width 32 :slot lm32-csr))

(defcontrol lm32 :pc (lm32-pc cpu) :npc (lm32-npc cpu)
  :delay 0 :addr-width 32 :insn-bytes 4 :rel-base :pc)

(defmem lm32 :order :be :addr-width 32)

(defmacro lm32-load (n a) `(with-isa (lm32) (mem ,n ,a)))
(defmacro lm32-store (n a v) `(with-isa (lm32) (set-mem ,n ,a ,v)))

;;; ---- CSR accessors ---------------------------------------------------------

(defun lm32-cfg-word ()
  "Build CFG CSR (index 6) reflecting active model hardware features: M(0), D(1), S(2), U(3), X(4), REV=3."
  (with-isa (lm32)
    (logior (ash 3 26)                                ; REV = 3
            (ash 32 18)                               ; INT = 32 interrupts
            (if (model-has :mul)     #x01 0)          ; M
            (if (model-has :div)     #x02 0)          ; D
            (if (model-has :barrel)  #x04 0)          ; S
            (if (model-has :user)    #x08 0)          ; U
            (if (model-has :signext) #x10 0))))       ; X

(defun lm32-csr-read (cpu idx)
  (declare (type lm32 cpu) (type (unsigned-byte 8) idx))
  (let ((i (logand idx 31)))
    (if (= i +csr-cfg+)
        (lm32-cfg-word)
        (aref (lm32-csr cpu) i))))
