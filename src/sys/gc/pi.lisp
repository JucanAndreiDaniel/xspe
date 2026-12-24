;;;; pi.lisp - the processor interface: the interrupt cause and mask, the CPU's FIFO registers, the console's revision.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [DOLPHIN] Source/Core/Core/HW/ProcessorInterface.cpp and .h. The
;;;; registers at 0C003000h, 32 bits each:
;;;;
;;;;   00 INTSR   the interrupt causes: 0 GP error, 1 the reset switch, 2 DI,
;;;;              3 SI, 4 EXI, 5 AI, 6 DSP, 7 MI, 8 VI, 9 PE token, 10 PE
;;;;              finish, 11 CP, 12 debug, 13 HSP; bit 16 the reset switch's
;;;;              state (1: not pressed, never masked). A write clears the
;;;;              causes it has set (a device's own stay as the device holds
;;;;              them: PI-SET).
;;;;   04 INTMR   the mask
;;;;   0C, 10, 14 the CPU's FIFO base, end and write pointer (32-byte
;;;;              aligned): the graphics FIFO's, which GX takes at once (gx.lisp)
;;;;   18 FIFO reset, 1C and 20 the error cause and address, 24 the reset
;;;;              code, 28 an unknown register (#x1FF), 2C the Flipper's
;;;;              revision (#x246500B1, rev C), 30 the bus strength
;;;;
;;;; The external interrupt reaches the CPU while INTSR & INTMR is not 0
;;;; (loop.lisp, PI-PENDING-P). After the IPL the causes are the reset
;;;; switch's state and VI's ([DOLPHIN] Init).

(in-package :sys.gc)

(defconstant +int-di+ #x4)
(defconstant +int-si+ #x8)
(defconstant +int-exi+ #x10)
(defconstant +int-ai+ #x20)
(defconstant +int-dsp+ #x40)
(defconstant +int-mi+ #x80)
(defconstant +int-vi+ #x100)
(defconstant +int-pe-token+ #x200)
(defconstant +int-pe-finish+ #x400)
(defconstant +int-cp+ #x800)
(defconstant +int-acr+ #x4000)          ; Hollywood ACR/IPC interrupt line (src/sys/wii)
(defconstant +rsw-up+ #x10000)        ; the reset switch's state: not pressed

;; the FIFO's addresses: 32-byte aligned, and as far as the console's memory goes
(defmacro pi-fifo-mask () `(if (= +gc-wii+ 1) #x1FFFFFE0 #x03FFFFE0))

;; (no offset wraps: an offset with no register, and one inside a word, is counted)
(defdevice pi :size #x100000000 :aligned t :order :be :lanes t
  :rest (progn (io-unknown +dev-pi+ off 32 0 0) 0)
  :rest-write ((io-unknown +dev-pi+ off 32 1 v)))
;; after a write the devices whose causes it named raise them again if they still hold them
(defdevreg pi intsr       #x00 :var *pi-cause* :fields ((causes 0 32 :w1c))
  :write ((setq *pi-cause* (logior *pi-cause* +rsw-up+))
          (when (/= (logand written +int-di+) 0) (di-update-irq))
          (when (/= (logand written +int-si+) 0) (si-update-interrupts))
          (when (/= (logand written +int-exi+) 0) (exi-update-interrupts))
          (when (/= (logand written +int-ai+) 0) (ai-update-interrupts))
          (when (/= (logand written +int-dsp+) 0) (dsp-update-interrupts))
          (when (/= (logand written +int-mi+) 0) (mi-update-irq))
          (when (/= (logand written +int-vi+) 0) (vi-update-interrupts))
          (when (/= (logand written (logior +int-pe-token+ +int-pe-finish+)) 0) (pe-lines))
          (when (/= (logand written +int-cp+) 0) (cp-lines))
          (when (/= (logand written #x4000) 0) (hw-update-irqs))))
(defdevreg pi intmr       #x04 :var *pi-mask*)
(defdevreg pi fifo-base   #x0C :var *pi-fifo-base* :access :ro :write ((setq *pi-fifo-base* (logand v (pi-fifo-mask)))))
(defdevreg pi fifo-end    #x10 :var *pi-fifo-end* :access :ro :write ((setq *pi-fifo-end* (logand v (pi-fifo-mask)))))
(defdevreg pi fifo-wptr   #x14 :var *pi-fifo-wptr* :access :ro
  :write ((setq *pi-fifo-wptr* (logand v (pi-fifo-mask))) (gx-wgp-reset)))
(defdevreg pi fifo-reset  #x18 :access :wo :keep 0 :write ((when (= (logand written 1) 1) (gx-fifo-reset))))
(defdevreg pi error-cause #x1C :var *pi-error-cause* :keep #x7)
(defdevreg pi error-addr  #x20 :access :ro :read 0 :write ((io-unknown +dev-pi+ #x20 32 1 v)))
(defdevreg pi reset-code  #x24 :var *pi-reset-code*)
(defdevreg pi unknown     #x28 :var *pi-unknown* :reset #x1FF)
(defdevreg pi revision    #x2C :access :ro :read #x246500B1)
(defdevreg pi bus-strength #x30 :var *pi-bus-strength* :reset #x02492492)
(define-device-access pi :read pi-read32 :write pi-write-masked :parts (pi-part-read pi-part-write))
(defun pi-write32 (off v) (declare (type u32 off v)) (pi-write-masked off v #xFFFFFFFF))

(defun pi-reset ()
  (pi-registers-reset)
  (setq *pi-cause* (logior +rsw-up+ +int-vi+)) ; as the IPL leaves them
  (gx-wgp-reset)
  nil)

(defun pi-set (bits on)
  "a device's interrupt line(s) BITS raised (ON 1) or lowered"
  (declare (type u32 bits) (type u8 on))
  (setq *pi-cause* (if (= on 1) (logior *pi-cause* bits) (logandc2 *pi-cause* bits)))
  nil)

(defmacro pi-pending-p () `(/= (logand *pi-cause* *pi-mask* #xFFFF) 0))
