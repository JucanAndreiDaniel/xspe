;;;; state.lisp - TI MSP430 / MSP430X architected state, addressing modes, constant generators,
;;;;              SR flags, extension-word latch and memory helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.msp430)

(defisa msp430 :width 16 :endian :little :state msp430
  :doc "TI MSP430 (16-bit) and MSP430X (20-bit)")

(defstruct (msp430 (:conc-name msp430-))
  ;; 16 20-bit registers: R0=PC, R1=SP, R2=SR/CG1, R3=CG2, R4..R15=GPRs
  (r (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  ;; Pending MSP430X extension word state (latched by ext-word, consumed by next insn)
  (ext-active 0 :type (unsigned-byte 8))
  (ext-al 1 :type (unsigned-byte 8))
  (ext-srxt 0 :type (unsigned-byte 8))
  (ext-dsxt 0 :type (unsigned-byte 8))
  ;; Control flow & exceptions
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 8)))

;; SR (R2) status bits
(defconstant +sr-c+      #x0001)
(defconstant +sr-z+      #x0002)
(defconstant +sr-n+      #x0004)
(defconstant +sr-gie+    #x0008)
(defconstant +sr-cpuoff+ #x0010)
(defconstant +sr-v+      #x0100)

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)
(defconstant +exc-halted+ 2)

(defexceptions msp430 :place (msp430-exc cpu)
  :kinds ((:illegal +exc-illegal+) (:halted +exc-halted+)))

(defregs msp430
  (gpr :count 16 :width 32 :role :gpr :slot msp430-r))

(defcontrol msp430 :pc (msp430-pc cpu) :npc (msp430-npc cpu)
  :addr-width 32 :insn-bytes :variable :rel-base :pc
  :carried ((msp430-ext-active cpu)))

(defmem msp430 :order :le :addr-width 32)

(defmacro msp430-load (n a) `(with-isa (msp430) (mem ,n ,a)))
(defmacro msp430-store (n a v) `(with-isa (msp430) (set-mem ,n ,a ,v)))

;;; ---- 16-bit (msp430) vs 20-bit (msp430x) masking ---------------------------

(defmacro msp430x-p () `(with-isa (msp430) (model-has :msp430x)))

(defun msp430-addr-mask (a)
  (declare (type (unsigned-byte 32) a))
  (if (msp430x-p) (logand a #xFFFFF) (logand a #xFFFF)))

(defun msp430-rget (cpu reg)
  (declare (type msp430 cpu) (type (unsigned-byte 8) reg))
  (cond ((= reg 0) (msp430-addr-mask (msp430-npc cpu)))
        ((= reg 3) 0)
        (t (msp430-addr-mask (aref (msp430-r cpu) (logand reg 15))))))

(defun msp430-rset (cpu reg val)
  "Write VAL to register REG (0..15); R0 updates NPC (even-aligned), R1 is even-aligned, R3 ignored."
  (declare (type msp430 cpu) (type (unsigned-byte 8) reg) (type (unsigned-byte 32) val))
  (let ((r (logand reg 15))
        (v (msp430-addr-mask val)))
    (cond
      ((= r 0)
       (let ((ev (logand v #xFFFFE)))
         (setf (aref (msp430-r cpu) 0) ev
               (msp430-npc cpu) ev)))
      ((= r 1)
       (setf (aref (msp430-r cpu) 1) (logand v #xFFFFE)))
      ((= r 2)
       (setf (aref (msp430-r cpu) 2) (logand v #x01FF)))
      ((= r 3) nil)
      (t (setf (aref (msp430-r cpu) r) v))))
  nil)

(defun msp430-sr (cpu)
  (declare (type msp430 cpu))
  (aref (msp430-r cpu) 2))

(defun msp430-set-flags (cpu v n z c)
  "Set SR V(8), N(2), Z(1), C(0) bits while preserving GIE/LPM control bits."
  (declare (type msp430 cpu) (type (unsigned-byte 8) v n z c))
  (let ((keep (logand (aref (msp430-r cpu) 2) #x00F8)))
    (setf (aref (msp430-r cpu) 2)
          (logior keep
                  (if (/= v 0) +sr-v+ 0)
                  (if (/= n 0) +sr-n+ 0)
                  (if (/= z 0) +sr-z+ 0)
                  (if (/= c 0) +sr-c+ 0))))
  nil)

(defun msp430-fetch-word (cpu)
  "Fetch 16-bit immediate/index word at current NPC and advance NPC (and R0) by 2."
  (declare (type msp430 cpu))
  (let* ((a (msp430-addr-mask (msp430-npc cpu)))
         (w (msp430-load 16 a))
         (next (msp430-addr-mask (+ a 2))))
    (setf (msp430-npc cpu) next
          (aref (msp430-r cpu) 0) next)
    w))

;;; ---- Operand width & memory access (8 / 16 / 20 bits) ----------------------

(defun msp430-op-bits (cpu bw)
  "Determine operand width in bits (8, 16, or 20) from BW and active extension word A/L."
  (declare (type msp430 cpu) (type (unsigned-byte 8) bw))
  (if (and (msp430x-p) (/= (msp430-ext-active cpu) 0))
      (if (= (msp430-ext-al cpu) 0)
          (if (= bw 0) 20 20)
          (if (= bw 0) 16 8))
      (if (= bw 0) 16 8)))

(defun msp430-width-mask (bits)
  (declare (type (unsigned-byte 8) bits))
  (case bits (8 #xFF) (16 #xFFFF) (t #xFFFFF)))

(defun msp430-mem-read (bits addr)
  (declare (type (unsigned-byte 8) bits) (type (unsigned-byte 32) addr))
  (let ((a (msp430-addr-mask addr)))
    (case bits
      (8  (msp430-load 8 a))
      (16 (msp430-load 16 (logand a #xFFFFE)))
      (t  (logand (msp430-load 32 (logand a #xFFFFE)) #xFFFFF)))))

(defun msp430-mem-write (bits addr val)
  (declare (type (unsigned-byte 8) bits) (type (unsigned-byte 32) addr val))
  (let ((a (msp430-addr-mask addr)))
    (case bits
      (8  (msp430-store 8 a (logand val #xFF)))
      (16 (msp430-store 16 (logand a #xFFFFE) (logand val #xFFFF)))
      (t  (msp430-store 32 (logand a #xFFFFE) (logand val #xFFFFF)))))
  nil)

(defun msp430-push (cpu bits val)
  "Push 16-bit (2 bytes) or 20-bit (4 bytes) value onto SP."
  (declare (type msp430 cpu) (type (unsigned-byte 8) bits) (type (unsigned-byte 32) val))
  (let* ((dec (if (= bits 20) 4 2))
         (sp (msp430-addr-mask (wrap 32 (- (aref (msp430-r cpu) 1) dec)))))
    (setf (aref (msp430-r cpu) 1) (logand sp #xFFFFE))
    (if (= bits 20)
        (msp430-mem-write 20 sp val)
        (msp430-mem-write 16 sp (logand val #xFFFF))))
  nil)

(defun msp430-pop (cpu bits)
  "Pop 16-bit (2 bytes) or 20-bit (4 bytes) value from SP."
  (declare (type msp430 cpu) (type (unsigned-byte 8) bits))
  (let* ((sp (msp430-addr-mask (aref (msp430-r cpu) 1)))
         (v (if (= bits 20) (msp430-mem-read 20 sp) (msp430-mem-read 16 sp)))
         (inc (if (= bits 20) 4 2)))
    (setf (aref (msp430-r cpu) 1) (logand (msp430-addr-mask (+ sp inc)) #xFFFFE))
    v))

;;; ---- Source & destination effective addressing -----------------------------

(defun msp430-idx-addr (cpu reg ext4)
  "Compute indexed/symbolic/absolute address for REG with fetched 16-bit displacement and 4-bit EXT4."
  (declare (type msp430 cpu) (type (unsigned-byte 8) reg ext4))
  (let* ((pc-of-disp (msp430-addr-mask (msp430-npc cpu)))
         (disp16 (msp430-fetch-word cpu))
         (ext-on (and (msp430x-p) (/= (msp430-ext-active cpu) 0)))
         (full (if ext-on
                   (logior (ash ext4 16) disp16)
                   (if (logbitp 15 disp16) (logior #xF0000 disp16) disp16))))
    (cond
      ((= reg 2) (msp430-addr-mask (logior (ash ext4 16) disp16))) ; &abs
      ((= reg 0) (msp430-addr-mask (+ pc-of-disp full)))            ; sym(PC)
      (t (let ((base (msp430-rget cpu reg)))
           (if (and (not ext-on) (< base #x10000))
               (logand (+ base disp16) #xFFFF)
               (msp430-addr-mask (+ base full))))))))

(defun msp430-read-src (cpu rs as bits)
  "Evaluate MSP430/MSP430X source operand (constant generators, reg, indexed, indirect, postinc)."
  (declare (type msp430 cpu) (type (unsigned-byte 8) rs as bits))
  (let ((mask (msp430-width-mask bits))
        (srxt (if (/= (msp430-ext-active cpu) 0) (msp430-ext-srxt cpu) 0)))
    (cond
      ;; Constant generator R3 (CG2)
      ((= rs 3)
       (case as (0 0) (1 1) (2 2) (t mask)))
      ;; Constant generator R2 (CG1) for As=2 (#4) and As=3 (#8)
      ((and (= rs 2) (= as 2)) 4)
      ((and (= rs 2) (= as 3)) 8)
      ;; Immediate #N (R0 with As=3 -> @PC+)
      ((and (= rs 0) (= as 3))
       (let ((imm (msp430-fetch-word cpu)))
         (logand (logior (ash srxt 16) imm) mask)))
      ;; As=0: Register direct
      ((= as 0)
       (logand (msp430-rget cpu rs) mask))
      ;; As=1: Indexed / Symbolic / Absolute
      ((= as 1)
       (msp430-mem-read bits (msp430-idx-addr cpu rs srxt)))
      ;; As=2: Indirect @Rn
      ((= as 2)
       (msp430-mem-read bits (msp430-rget cpu rs)))
      ;; As=3: Indirect autoincrement @Rn+
      (t
       (let* ((addr (msp430-rget cpu rs))
              (val (msp430-mem-read bits addr))
              (step (cond ((= bits 20) 4)
                          ((and (= bits 8) (/= rs 1)) 1)
                          (t 2))))
         (msp430-rset cpu rs (+ addr step))
         val)))))

(defun msp430-repeat-count (cpu reg-only-p)
  "Return MSP430X repeat count (1..16) when extension word is active on a register-mode insn."
  (declare (type msp430 cpu) (type (unsigned-byte 8) reg-only-p))
  (if (and (msp430x-p) (/= (msp430-ext-active cpu) 0) (/= reg-only-p 0))
      (if (/= (logand (msp430-ext-srxt cpu) 1) 0)
          (+ (logand (msp430-rget cpu (msp430-ext-dsxt cpu)) 15) 1)
          (+ (logand (msp430-ext-dsxt cpu) 15) 1))
      1))

(defun msp430-zc-p (cpu reg-only-p)
  "Return 1 if MSP430X extension word ZC bit is set on a register-mode instruction."
  (declare (type msp430 cpu) (type (unsigned-byte 8) reg-only-p))
  (if (and (msp430x-p) (/= (msp430-ext-active cpu) 0) (/= reg-only-p 0)
           (/= (logand (msp430-ext-srxt cpu) 2) 0))
      1 0))
