;;;; sys.lisp - CDC 3600 / 3800 / 3300 system mode: Monitor mode, interrupt mask/vectors, EXF executive controls, and I/O channels.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C1604RM] ch. 3 (EXF 0/1..6/7, INT, OUT, buffer channels).
;;;;   - [C3600RM] *(unverified for 3800/3300 extensions)*: Monitor/Program mode, 32-bit interrupt
;;;;     mask & vector dispatch in Bank 0, executive function subcodes for bank/bounds/
;;;;     relocation/interrupt control, and 8 bidirectional DMA I/O channels.

(in-package :isa.cdc48)

;;; ---- Interrupt & Trap Controller ([C3600RM]) -------------------------------

(defun cdc48-raise-irq (cpu bit)
  "Assert interrupt/trap BIT (0..31) in INT-PEND."
  (declare (type cdc48 cpu) (type (unsigned-byte 8) bit))
  (setf (cdc48-int-pend cpu) (logior (cdc48-int-pend cpu) (wrap 32 (ash 1 (logand bit 31)))))
  nil)

(defun cdc48-clear-irq (cpu bit)
  "Deassert interrupt/trap BIT (0..31) in INT-PEND."
  (declare (type cdc48 cpu) (type (unsigned-byte 8) bit))
  (setf (cdc48-int-pend cpu)
        (logand (cdc48-int-pend cpu) (logxor #xFFFFFFFF (wrap 32 (ash 1 (logand bit 31))))))
  nil)

(defun cdc48-sync-fault-irqs (cpu)
  "Propagate latched CPU fault flags into INT-PEND trap bits."
  (declare (type cdc48 cpu))
  (let ((f (cdc48-fault cpu))
        (p (cdc48-int-pend cpu)))
    (declare (type (unsigned-byte 8) f) (type (unsigned-byte 32) p))
    (when (/= (logand f +fault-overflow+) 0) (setq p (logior p (ash 1 +irq-overflow+))))
    (when (/= (logand f +fault-divide+) 0)   (setq p (logior p (ash 1 +irq-divide+))))
    (when (/= (logand f +fault-shift+) 0)    (setq p (logior p (ash 1 +irq-shift+))))
    (when (/= (logand f +fault-exponent+) 0) (setq p (logior p (ash 1 +irq-exponent+))))
    (when (/= (logand f +fault-bounds+) 0)   (setq p (logior p (ash 1 +irq-bounds+))))
    (setf (cdc48-int-pend cpu) p))
  nil)

(defun cdc48-deliver-irq (cpu word24-p)
  "Deliver lowest-numbered pending enabled interrupt/trap (INT-EN=1 and (INT-PEND & INT-MASK) != 0).
Saves P, OB, IB, MON in state and writes return word at vector cell (int-vec-base + 2*bit) in Bank 0;
enters Monitor mode (mon=1, ib=0, ob=0, int-en=0) and jumps to vector + 1. Returns 1 if delivered, 0 else."
  (declare (type cdc48 cpu) (type (unsigned-byte 8) word24-p))
  (when (= (cdc48-int-en cpu) 0)
    (return-from cdc48-deliver-irq (the (unsigned-byte 8) 0)))
  (let ((active (logand (cdc48-int-pend cpu) (cdc48-int-mask cpu))))
    (declare (type (unsigned-byte 32) active))
    (when (= active 0)
      (return-from cdc48-deliver-irq (the (unsigned-byte 8) 0)))
    (let ((bit 0))
      (declare (type (unsigned-byte 8) bit))
      (dotimes (i 32)
        (when (/= (logand active (wrap 32 (ash 1 i))) 0)
          (setq bit i)
          (return)))
      (let* ((vec (logand (+ (cdc48-int-vec-base cpu) (* 2 bit)) #x7FFF))
             (cur-p (cdc48-pc cpu))
             (ret-step (if (/= word24-p 0) (logand cur-p #x7FFF) (logand (ash cur-p -1) #x7FFF))))
        (declare (type (unsigned-byte 32) vec cur-p ret-step))
        (setf (cdc48-saved-p cpu) cur-p
              (cdc48-saved-ob cpu) (cdc48-ob cpu)
              (cdc48-saved-ib cpu) (cdc48-ib cpu)
              (cdc48-saved-mon cpu) (cdc48-mon cpu))
        (if (/= word24-p 0)
            (mem-write 32 (* 4 vec) (wrap 24 ret-step) :be)
            (mem-write 64 (* 8 vec)
                       (wrap 48 (logior (ash ret-step 24)
                                        (ash (cdc48-saved-ib cpu) 18)
                                        (ash (cdc48-saved-ob cpu) 15)
                                        (cdc48-saved-mon cpu)))
                       :be))
        (cdc48-clear-irq cpu bit)
        (setf (cdc48-int-en cpu) 0
              (cdc48-mon cpu) 1
              (cdc48-ib cpu) 0
              (cdc48-ob cpu) 0
              (cdc48-stop cpu) +stop-run+)
        (if (/= word24-p 0)
            (setf (cdc48-pc cpu) (logand (+ vec 1) #x7FFF)
                  (cdc48-npc cpu) (logand (+ vec 1) #x7FFF))
            (setf (cdc48-pc cpu) (ash (logand (+ vec 1) #x7FFF) 1)
                  (cdc48-npc cpu) (ash (logand (+ vec 1) #x7FFF) 1)))
        (the (unsigned-byte 8) 1)))))

(defun cdc48-return-monitor (cpu word24-p)
  "Restore saved P, IB, OB, MON from last interrupt/trap and re-enable interrupts."
  (declare (type cdc48 cpu) (type (unsigned-byte 8) word24-p) (ignore word24-p))
  (setf (cdc48-pc cpu) (cdc48-saved-p cpu)
        (cdc48-npc cpu) (cdc48-saved-p cpu)
        (cdc48-ib cpu) (cdc48-saved-ib cpu)
        (cdc48-ob cpu) (cdc48-saved-ob cpu)
        (cdc48-mon cpu) (cdc48-saved-mon cpu)
        (cdc48-int-en cpu) 1)
  nil)

;;; ---- 8-Channel I/O DMA Controller ([C3600RM] ch. 5) ------------------------

(defun cdc48-sys-chan-active (cpu ch)
  (declare (type cdc48 cpu) (type (unsigned-byte 32) ch))
  (if (< ch +cdc48-max-chans+)
      (the (unsigned-byte 32) (aref (cdc48-ch-active cpu) ch))
      (the (unsigned-byte 32) 0)))

(defun cdc48-sys-chan-start (cpu ch dir addr count)
  "Start DMA channel CH (0..7) with DIR (1=in, 2=out), starting word ADDR, and word COUNT."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) ch dir addr count))
  (if (< ch +cdc48-max-chans+)
      (progn
        (setf (aref (cdc48-ch-active cpu) ch) 1
              (aref (cdc48-ch-dir cpu) ch) (logand dir 3)
              (aref (cdc48-ch-addr cpu) ch) (logand addr #x3FFFF)
              (aref (cdc48-ch-rem cpu) ch) count)
        (the (unsigned-byte 32) 1))
      (the (unsigned-byte 32) 0)))

(defun cdc48-sys-chan-disconnect (cpu ch)
  "Disconnect DMA channel CH (0..7)."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) ch))
  (when (< ch +cdc48-max-chans+)
    (setf (aref (cdc48-ch-active cpu) ch) 0
          (aref (cdc48-ch-dir cpu) ch) +ch-idle+
          (aref (cdc48-ch-rem cpu) ch) 0))
  nil)

(defun cdc48-dev-put (cpu ch word)
  "External device puts 48-bit (or 24-bit) WORD onto channel CH input buffer."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) ch) (type (unsigned-byte 64) word))
  (when (< ch +cdc48-max-chans+)
    (setf (aref (cdc48-ch-data cpu) ch) (wrap 48 word)
          (aref (cdc48-ch-ready cpu) ch) 1))
  nil)

(defun cdc48-dev-get (cpu ch)
  "External device reads last output word from channel CH and clears ready."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) ch))
  (if (< ch +cdc48-max-chans+)
      (let ((w (aref (cdc48-ch-data cpu) ch)))
        (setf (aref (cdc48-ch-ready cpu) ch) 0)
        (the (unsigned-byte 64) w))
      (the (unsigned-byte 64) 0)))

(defun cdc48-dev-set-status (cpu ch status)
  "Set channel CH equipment status word."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) ch status))
  (when (< ch +cdc48-max-chans+)
    (setf (aref (cdc48-ch-status cpu) ch) status))
  nil)

(defun cdc48-sys-chan-step (cpu word24-p)
  "Advance all active DMA channels by one word; asserts channel IRQ bit on completion."
  (declare (type cdc48 cpu) (type (unsigned-byte 8) word24-p))
  (dotimes (ch +cdc48-max-chans+)
    (when (/= (aref (cdc48-ch-active cpu) ch) 0)
      (let ((rem (aref (cdc48-ch-rem cpu) ch))
            (dir (aref (cdc48-ch-dir cpu) ch))
            (addr (aref (cdc48-ch-addr cpu) ch)))
        (declare (type (unsigned-byte 32) rem addr) (type (unsigned-byte 8) dir))
        (cond
          ((= rem 0)
           (setf (aref (cdc48-ch-active cpu) ch) 0
                 (aref (cdc48-ch-dir cpu) ch) +ch-idle+)
           (cdc48-raise-irq cpu ch))
          ((and (= dir +ch-in+) (/= (aref (cdc48-ch-ready cpu) ch) 0))
           (if (/= word24-p 0)
               (mem-write 32 (* 4 addr) (wrap 24 (aref (cdc48-ch-data cpu) ch)) :be)
               (mem-write 64 (* 8 addr) (wrap 48 (aref (cdc48-ch-data cpu) ch)) :be))
           (setf (aref (cdc48-ch-ready cpu) ch) 0
                 (aref (cdc48-ch-addr cpu) ch) (logand (+ addr 1) #x3FFFF)
                 (aref (cdc48-ch-rem cpu) ch) (- rem 1))
           (when (= (aref (cdc48-ch-rem cpu) ch) 0)
             (setf (aref (cdc48-ch-active cpu) ch) 0
                   (aref (cdc48-ch-dir cpu) ch) +ch-idle+)
             (cdc48-raise-irq cpu ch)))
          ((and (= dir +ch-out+) (= (aref (cdc48-ch-ready cpu) ch) 0))
           (let ((w (if (/= word24-p 0)
                        (wrap 24 (mem-read 32 (* 4 addr) :be))
                        (wrap 48 (mem-read 64 (* 8 addr) :be)))))
             (setf (aref (cdc48-ch-data cpu) ch) w
                   (aref (cdc48-ch-ready cpu) ch) 1
                   (aref (cdc48-ch-addr cpu) ch) (logand (+ addr 1) #x3FFFF)
                   (aref (cdc48-ch-rem cpu) ch) (- rem 1))
             (when (= (aref (cdc48-ch-rem cpu) ch) 0)
               (setf (aref (cdc48-ch-active cpu) ch) 0
                     (aref (cdc48-ch-dir cpu) ch) +ch-idle+)
               (cdc48-raise-irq cpu ch))))))))
  nil)

;;; ---- 3600/3800/3300 Executive Function (EXF) Decode ------------------------

(defun cdc48-sys-exf (cpu bb mx word24-p)
  "System-mode EXF handler (BB=0 executive/select, BB=1..6 channel start, BB=7 sense).
Returns 1 if sense condition held (for BB=7), 0 otherwise.
Enforces Monitor mode (mon=1); unprivileged execution latches +irq-protect+ trap."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) bb mx) (type (unsigned-byte 8) word24-p))
  (when (= (cdc48-mon cpu) 0)
    ;; Program mode EXF: only monitor call #o00077 allowed to trap voluntarily; others raise protect fault
    (if (and (= bb 0) (= mx #o77))
        (cdc48-raise-irq cpu +irq-monitor+)
        (progn
          (cdc48-raise-irq cpu +irq-protect+)
          (when (or (= (cdc48-int-en cpu) 0)
                    (= (logand (cdc48-int-mask cpu) (wrap 32 (ash 1 +irq-protect+))) 0))
            (setf (cdc48-stop cpu) +stop-fault+
                  (cdc48-npc cpu) (cdc48-pc cpu)))))
    (return-from cdc48-sys-exf (the (unsigned-byte 8) 0)))
  (cond
    ((= bb 0)
     (let ((a (aref (cdc48-r cpu) 0)))
       (declare (type (unsigned-byte 64) a))
       (cond
         ((= mx #o70) (setf (cdc48-fault cpu) 0))
         ((and (>= mx #o200) (<= mx #o207)) (setf (cdc48-ib cpu) (logand mx 7)))
         ((and (>= mx #o210) (<= mx #o217)) (setf (cdc48-ob cpu) (logand mx 7)))
         ((= mx #o220) (setf (cdc48-int-en cpu) 1))
         ((= mx #o221) (setf (cdc48-int-en cpu) 0))
         ((= mx #o222) (cdc48-return-monitor cpu word24-p))
         ((= mx #o224) (setf (cdc48-protect cpu) 1))
         ((= mx #o225) (setf (cdc48-protect cpu) 0))
         ((= mx #o226)
          (cdc48-set-bounds cpu (ldb (byte 18 0) a) (ldb (byte 18 18) a) (cdc48-protect cpu)))
         ((= mx #o227) (setf (cdc48-int-mask cpu) (wrap 32 a)))
         ((= mx #o230)
          ;; Enter Program mode (mon=0) at A[14:0]
          (setf (cdc48-mon cpu) 0)
          (if (/= word24-p 0)
              (setf (cdc48-npc cpu) (logand a #x7FFF))
              (setf (cdc48-npc cpu) (ash (logand a #x7FFF) 1))))
         ((= mx #o231)
          (cdc48-set-reloc cpu (ldb (byte 18 0) a) (ldb (byte 18 18) a) (ldb (byte 1 36) a)))
         ((= mx #o232)
          ;; Load 3300 PIF entry from A: slot[15:12], present[8], wp[7], frame[6:0]
          (cdc48-pif-load cpu (ldb (byte 4 12) a) (ldb (byte 7 0) a)
                          (ldb (byte 1 8) a) (ldb (byte 1 7) a)))
         (t
          ;; Channel function code: bits 14..12 = channel (0..7)
          (let ((ch (ldb (byte 3 12) mx)))
            (setf (aref (cdc48-ch-func cpu) ch) mx)))))
     (the (unsigned-byte 8) 0))
    ((= bb 7)
     (let ((hit
            (cond
              ((and (>= mx #o110) (<= mx #o141) (= (logand mx 6) 0))
               (let* ((x (ldb (byte 3 3) mx))
                      (f (cond ((= x 1) +fault-divide+) ((= x 2) +fault-shift+)
                               ((= x 3) +fault-overflow+) (t +fault-exponent+)))
                      (set (/= (logand (cdc48-fault cpu) f) 0)))
                 (if (= (logand mx 1) 0) set (not set))))
              ((= mx #o150) (/= (logand (cdc48-fault cpu) +fault-bounds+) 0))
              ((= mx #o151) (= (logand (cdc48-fault cpu) +fault-bounds+) 0))
              ((and (< mx #o100) (>= (ldb (byte 3 3) mx) 1) (<= (ldb (byte 3 3) mx) 6) (<= (logand mx 7) 1))
               (let ((act (= (cdc48-sys-chan-active cpu (ldb (byte 3 3) mx)) 1)))
                 (if (= (logand mx 1) 0) act (not act))))
              (t (/= (aref (cdc48-ch-status cpu) (ldb (byte 3 12) mx)) 0)))))
       (the (unsigned-byte 8) (if hit 1 0))))
    (t
     (let ((pa (logior (ash (logand (cdc48-ob cpu) 7) 15) (logand mx #x7FFF))))
       (cdc48-sys-chan-start cpu bb +ch-in+ pa (aref (cdc48-b cpu) 1)))
     (the (unsigned-byte 8) 0))))

(defun cdc48-reset-sys (cpu p word24-p)
  "Reset CDC 1604/3600/3800/3300 CPU into Monitor system mode at word address P."
  (declare (type cdc48 cpu) (type (unsigned-byte 32) p) (type (unsigned-byte 8) word24-p))
  (setf (aref (cdc48-r cpu) 0) 0
        (aref (cdc48-r cpu) 1) 0)
  (dotimes (i 8) (setf (aref (cdc48-b cpu) i) 0))
  (setf (cdc48-fault cpu) 0
        (cdc48-keys cpu) 0
        (cdc48-refused cpu) 0
        (cdc48-clock cpu) 0)
  (let ((start (if (/= word24-p 0) (logand p #x7FFF) (ash (logand p #x7FFF) 1))))
    (setf (cdc48-pc cpu) start
          (cdc48-npc cpu) start
          (cdc48-ob cpu) 0
          (cdc48-ib cpu) 0
          (cdc48-protect cpu) 0
          (cdc48-bounds-lo cpu) 0
          (cdc48-bounds-hi cpu) 0
          (cdc48-reloc cpu) 0
          (cdc48-reloc-base cpu) 0
          (cdc48-reloc-limit cpu) 0
          (cdc48-stop cpu) +stop-run+
          (cdc48-exc cpu) 0
          (cdc48-sys-mode cpu) 1
          (cdc48-mon cpu) 1
          (cdc48-int-en cpu) 0
          (cdc48-int-mask cpu) 0
          (cdc48-int-pend cpu) 0
          (cdc48-int-vec-base cpu) #o20
          (cdc48-saved-p cpu) 0
          (cdc48-saved-ob cpu) 0
          (cdc48-saved-ib cpu) 0
          (cdc48-saved-mon cpu) 1))
  (dotimes (i 16) (setf (aref (cdc48-pif cpu) i) 0))
  (dotimes (ch +cdc48-max-chans+)
    (setf (aref (cdc48-ch-active cpu) ch) 0
          (aref (cdc48-ch-dir cpu) ch) +ch-idle+
          (aref (cdc48-ch-addr cpu) ch) 0
          (aref (cdc48-ch-rem cpu) ch) 0
          (aref (cdc48-ch-func cpu) ch) 0
          (aref (cdc48-ch-status cpu) ch) 0
          (aref (cdc48-ch-data cpu) ch) 0
          (aref (cdc48-ch-ready cpu) ch) 0))
  nil)
