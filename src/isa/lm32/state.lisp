;;;; state.lisp - LatticeMico32 architected state, CSR indices, control flow and memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [LM32PRM]: 32 32-bit GPRs (r0 hardwired 0, r26=gp, r27=fp, r28=sp, r29=ra,
;;;; r30=ea, r31=ba), 32 Control & Status Registers (IE, IM, IP, ICC, DCC, CC, CFG,
;;;; EBA, DC, DEBA, CFG2, JTX, JRX, BP0..3, WP0..3), 32-bit big-endian memory,
;;;; zero branch delay slots.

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
  (icc-count 0 :type (unsigned-byte 32))
  (dcc-count 0 :type (unsigned-byte 32))
  (exc-entered 0 :type (unsigned-byte 8))
  (exc 0 :type (unsigned-byte 8))
  (user-op 0 :type (unsigned-byte 16)))

;;; ---- CSR indices ([LM32PRM] Table 4) --------------------------------------

(defconstant +csr-ie+   #x00)
(defconstant +csr-im+   #x01)
(defconstant +csr-ip+   #x02)
(defconstant +csr-icc+  #x03)
(defconstant +csr-dcc+  #x04)
(defconstant +csr-cc+   #x05)
(defconstant +csr-cfg+  #x06)
(defconstant +csr-eba+  #x07)
(defconstant +csr-dc+   #x08)
(defconstant +csr-deba+ #x09)
(defconstant +csr-cfg2+ #x0A)
(defconstant +csr-jtx+  #x0E)
(defconstant +csr-jrx+  #x0F)
(defconstant +csr-bp0+  #x10)
(defconstant +csr-bp1+  #x11)
(defconstant +csr-bp2+  #x12)
(defconstant +csr-bp3+  #x13)
(defconstant +csr-wp0+  #x18)
(defconstant +csr-wp1+  #x19)
(defconstant +csr-wp2+  #x1A)
(defconstant +csr-wp3+  #x1B)

;;; ---- Pending exception codes (lm32-exc) -----------------------------------

(defconstant +exc-none+        0)
(defconstant +exc-illegal+     1)
(defconstant +exc-break+       2)
(defconstant +exc-scall+       3)
(defconstant +exc-divide-zero+ 4)
(defconstant +exc-bus-error+   5)
(defconstant +exc-user+        6)
(defconstant +exc-ibus-error+  7)
(defconstant +exc-watchpoint+  8)
(defconstant +exc-irq+         9)
(defconstant +exc-hw-break+    10)
(defconstant +exc-step+        11)

(defexceptions lm32 :place (lm32-exc cpu)
  :kinds ((:illegal +exc-illegal+)
          (:break +exc-break+)
          (:scall +exc-scall+)
          (:divide-zero +exc-divide-zero+)
          (:bus-error +exc-bus-error+)
          (:user +exc-user+)
          (:ibus-error +exc-ibus-error+)
          (:watchpoint +exc-watchpoint+)
          (:irq +exc-irq+)
          (:hw-break +exc-hw-break+)
          (:step +exc-step+)))

(defregs lm32
  (gpr :count 32 :width 32 :zero 0 :role :gpr :slot lm32-r)
  (csr :count 32 :width 32 :slot lm32-csr))

(defcontrol lm32 :pc (lm32-pc cpu) :npc (lm32-npc cpu)
  :delay 0 :addr-width 32 :insn-bytes 4 :rel-base :pc)

(defmem lm32 :order :be :addr-width 32)

(defmacro lm32-load (n a) `(with-isa (lm32) (mem ,n ,a)))
(defmacro lm32-store (n a v) `(with-isa (lm32) (set-mem ,n ,a ,v)))
