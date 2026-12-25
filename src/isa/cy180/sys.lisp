;;;; sys.lisp - CDC Cyber 180 system mode: Job/Monitor Process State Exchange, trap/interrupt vectors, ring checks, and interval timer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C180VS] ch. 2 (Ring protection 1..15, Monitor vs Job state), ch. 4
;;;;     (Process State Exchange / Exchange Package, Trap/Condition dispatch,
;;;;     Dual-State 170/180 transition, Real-Time/Interval Clock).
;;;;   - Exact Exchange Package word offsets are normalized for xspe *(unverified
;;;;     against NOS/VE internal hardware exchange-package layout)*:
;;;;       Words  0..15: X0..X15
;;;;       Words 16..31: A0..A15
;;;;       Word  32:     P (48-bit PVA)
;;;;       Word  33:     pm[7:0] | mon[8] | mmu-en[9] | int-en[10] | asid[31:16] | pmask[63:32]
;;;;       Word  34:     tcond[31:0] | key[47:32] | exc-code[63:48]
;;;;       Word  35:     stba (Segment Table Base)
;;;;       Word  36:     stlen[31:0] | page-shift[39:32] | ptlen[63:40]
;;;;       Word  37:     ptba (Page Table Base)
;;;;       Word  38:     tpva
;;;;       Word  39:     fault-pva

(in-package :isa.cy180)

;;; ---- Job / Monitor Process State Exchange ([C180VS] ch. 4) -----------------

(defun cy180-pkg-rd (base idx)
  (declare (type (unsigned-byte 32) base idx))
  (the (unsigned-byte 64) (with-isa (cy180) (mem 64 (wrap 32 (+ base (* idx 8)))))))

(defun cy180-pkg-wr (base idx val)
  (declare (type (unsigned-byte 32) base idx) (type (unsigned-byte 64) val))
  (with-isa (cy180) (set-mem 64 (wrap 32 (+ base (* idx 8))) (wrap 64 val)))
  nil)

(defun cy180-exchange (cpu pkg-phys toggle-mon)
  "Perform full 40-word (320-byte) Process State Exchange at physical address PKG-PHYS.
Swaps X0..X15, A0..A15, P, PM/MON/MMU/ASID/PMASK, TCOND/KEY/EXC-CODE, STBA/STLEN/PTBA,
TPVA, and FAULT-PVA. Flushes TLB on ASID or STBA change. Returns 1."
  (declare (type cy180 cpu) (type (unsigned-byte 64) pkg-phys) (type (unsigned-byte 8) toggle-mon))
  (let* ((base (wrap 32 pkg-phys))
         (xs (cy180-x cpu))
         (as (cy180-a cpu))
         (old-asid (cy180-asid cpu))
         (old-stba (cy180-stba cpu))
         (in-p (cy180-pkg-rd base 32))
         (in-st (cy180-pkg-rd base 33))
         (in-tc (cy180-pkg-rd base 34))
         (in-stba (cy180-pkg-rd base 35))
         (in-sl (cy180-pkg-rd base 36))
         (in-ptba (cy180-pkg-rd base 37))
         (in-tpva (cy180-pkg-rd base 38))
         (in-fpva (cy180-pkg-rd base 39))
         (out-st (logior (cy180-pm cpu)
                         (ash (logand (cy180-mon cpu) 1) 8)
                         (ash (logand (cy180-mmu-en cpu) 1) 9)
                         (ash (logand (cy180-int-en cpu) 1) 10)
                         (ash (cy180-asid cpu) 16)
                         (ash (cy180-pmask cpu) 32)))
         (out-tc (logior (cy180-tcond cpu)
                         (ash (cy180-key cpu) 32)
                         (ash (cy180-exc-code cpu) 48)))
         (out-sl (logior (cy180-stlen cpu)
                         (ash (cy180-page-shift cpu) 32)
                         (ash (logand (cy180-ptlen cpu) #xFFFFFF) 40))))
    (declare (type (unsigned-byte 32) base)
             (type (unsigned-byte 16) old-asid)
             (type (unsigned-byte 64) old-stba in-p in-st in-tc in-stba in-sl in-ptba in-tpva in-fpva
                   out-st out-tc out-sl))
    ;; Swap X0..X15 and A0..A15
    (dotimes (i 16)
      (let ((nx (cy180-pkg-rd base i))
            (na (cy180-pkg-rd base (+ 16 i))))
        (cy180-pkg-wr base i (aref xs i))
        (cy180-pkg-wr base (+ 16 i) (wrap 48 (aref as i)))
        (setf (aref xs i) nx
              (aref as i) (wrap 48 na))))
    ;; Save outgoing control words
    (cy180-pkg-wr base 32 (wrap 48 (cy180-p cpu)))
    (cy180-pkg-wr base 33 out-st)
    (cy180-pkg-wr base 34 out-tc)
    (cy180-pkg-wr base 35 (cy180-stba cpu))
    (cy180-pkg-wr base 36 out-sl)
    (cy180-pkg-wr base 37 (cy180-ptba cpu))
    (cy180-pkg-wr base 38 (wrap 48 (cy180-tpva cpu)))
    (cy180-pkg-wr base 39 (wrap 48 (cy180-fault-pva cpu)))
    ;; Load incoming control words
    (let ((new-p (logand (wrap 48 in-p) #xFFFFFFFFFFFE))
          (new-sh (bit-field in-sl 32 8)))
      (setf (cy180-p cpu) new-p
            (cy180-np cpu) new-p
            (cy180-pm cpu) (wrap 8 in-st)
            (cy180-mon cpu) (if (/= toggle-mon 0)
                                (- 1 (logand (cy180-mon cpu) 1))
                                (bit-at in-st 8))
            (cy180-mmu-en cpu) (bit-at in-st 9)
            (cy180-int-en cpu) (bit-at in-st 10)
            (cy180-asid cpu) (bit-field in-st 16 16)
            (cy180-pmask cpu) (bit-field in-st 32 32)
            (cy180-tcond cpu) (wrap 32 in-tc)
            (cy180-key cpu) (bit-field in-tc 32 16)
            (cy180-exc-code cpu) (bit-field in-tc 48 16)
            (cy180-stba cpu) in-stba
            (cy180-stlen cpu) (wrap 32 in-sl)
            (cy180-page-shift cpu) (if (and (>= new-sh 11) (<= new-sh 16)) new-sh 13)
            (cy180-ptlen cpu) (bit-field in-sl 40 24)
            (cy180-ptba cpu) in-ptba
            (cy180-tpva cpu) (wrap 48 in-tpva)
            (cy180-fault-pva cpu) (wrap 48 in-fpva)
            (cy180-exc cpu) +exc-none+))
    (when (or (/= (cy180-asid cpu) old-asid) (/= (cy180-stba cpu) old-stba))
      (cy180-tlb-flush cpu))
    (the (unsigned-byte 8) 1)))

;;; ---- Trap, Fault & Interrupt Vector Delivery -------------------------------

(defun cy180-raise-irq (cpu line)
  "Assert external/timer interrupt LINE (0..31) into INT-PEND."
  (declare (type cy180 cpu) (type (unsigned-byte 8) line))
  (setf (cy180-int-pend cpu) (logior (cy180-int-pend cpu) (wrap 32 (ash 1 (logand line 31)))))
  nil)

(defun cy180-clear-irq (cpu line)
  "Clear interrupt LINE (0..31) from INT-PEND."
  (declare (type cy180 cpu) (type (unsigned-byte 8) line))
  (setf (cy180-int-pend cpu)
        (logand (cy180-int-pend cpu) (logxor #xFFFFFFFF (wrap 32 (ash 1 (logand line 31))))))
  nil)

(defun cy180-tick-clock (cpu ticks)
  "Advance 64-bit real-time clock by TICKS; asserts IRQ line 0 if timer-cmp != 0 and reached."
  (declare (type cy180 cpu) (type (unsigned-byte 32) ticks))
  (let ((c (wrap 64 (+ (cy180-clock cpu) ticks)))
        (cmp (cy180-timer-cmp cpu)))
    (declare (type (unsigned-byte 64) c cmp))
    (setf (cy180-clock cpu) c)
    (when (and (/= cmp 0) (>= c cmp))
      (cy180-raise-irq cpu 0)))
  nil)

(defun cy180-deliver-exception (cpu)
  "Deliver pending CY180-EXC in system mode.
- :exchange swaps via mon-xpva (when Job->Monitor) or tpva/job-xpva (when Monitor->Job).
- Other faults/traps/IRQs latch condition in tcond, and either exchange into mon-xpva
  (if Job mode with mon-xpva != 0) or vector via trap-base + exc*8 into Monitor mode.
Returns 1 if delivered, 0 if no exception or halt."
  (declare (type cy180 cpu))
  (let ((exc (cy180-exc cpu)))
    (declare (type (unsigned-byte 8) exc))
    (when (or (= exc +exc-none+) (= exc +exc-halt+))
      (return-from cy180-deliver-exception (the (unsigned-byte 8) 0)))
    (when (= exc +exc-exchange+)
      (let ((pkg (if (= (cy180-mon cpu) 0)
                     (if (/= (cy180-mon-xpva cpu) 0) (cy180-mon-xpva cpu) (cy180-tpva cpu))
                     (if (/= (cy180-tpva cpu) 0) (cy180-tpva cpu) (cy180-job-xpva cpu)))))
        (declare (type (unsigned-byte 64) pkg))
        (setf (cy180-p cpu) (cy180-np cpu))
        (return-from cy180-deliver-exception (cy180-exchange cpu pkg 1))))
    ;; Record exception bit in tcond
    (setf (cy180-tcond cpu) (logior (cy180-tcond cpu) (wrap 32 (ash 1 (logand exc 31)))))
    (cond
      ((and (= (cy180-mon cpu) 0) (/= (cy180-mon-xpva cpu) 0))
       (setf (cy180-exc-code cpu) (if (= (cy180-exc-code cpu) 0) exc (cy180-exc-code cpu)))
       (cy180-exchange cpu (cy180-mon-xpva cpu) 1))
      ((/= (cy180-trap-base cpu) 0)
       (let* ((vaddr (wrap 32 (+ (cy180-trap-base cpu) (* exc 8))))
              (handler (logand (wrap 48 (with-isa (cy180) (mem 64 vaddr))) #xFFFFFFFFFFFE)))
         (declare (type (unsigned-byte 32) vaddr) (type (unsigned-byte 64) handler))
         (setf (cy180-tpva cpu) (if (= exc +exc-trap+) (cy180-np cpu) (cy180-p cpu))
               (cy180-mon cpu) 1
               (cy180-int-en cpu) 0
               (cy180-p cpu) handler
               (cy180-np cpu) handler
               (cy180-exc cpu) +exc-none+)
         (the (unsigned-byte 8) 1)))
      (t (the (unsigned-byte 8) 0)))))

(defun cy180-check-interrupts (cpu)
  "Poll INT-EN and (INT-PEND & INT-MASK); deliver highest-priority IRQ if pending -> 1, else 0."
  (declare (type cy180 cpu))
  (when (= (cy180-int-en cpu) 0)
    (return-from cy180-check-interrupts (the (unsigned-byte 8) 0)))
  (let ((active (logand (cy180-int-pend cpu) (cy180-int-mask cpu))))
    (declare (type (unsigned-byte 32) active))
    (when (= active 0)
      (return-from cy180-check-interrupts (the (unsigned-byte 8) 0)))
    (let ((line 0))
      (declare (type (unsigned-byte 8) line))
      (dotimes (i 32)
        (when (/= (logand active (wrap 32 (ash 1 i))) 0)
          (setq line i)
          (return)))
      (cy180-clear-irq cpu line)
      (setf (cy180-exc-code cpu) line
            (cy180-exc cpu) +exc-irq+)
      (cy180-deliver-exception cpu))))

(defun cy180-reset-sys (cpu start-pva)
  "Reset Cyber 180 CPU into Monitor system mode at 48-bit START-PVA (Ring 1)."
  (declare (type cy180 cpu) (type (unsigned-byte 64) start-pva))
  (dotimes (i 16)
    (setf (aref (cy180-x cpu) i) 0
          (aref (cy180-a cpu) i) 0))
  (let ((p (logand (wrap 48 start-pva) #xFFFFFFFFFFFE)))
    (setf (cy180-p cpu) p
          (cy180-np cpu) p
          (cy180-mon cpu) 1
          (cy180-pm cpu) 0
          (cy180-pmask cpu) 0
          (cy180-tcond cpu) 0
          (cy180-asid cpu) 0
          (cy180-tpva cpu) 0
          (cy180-exc cpu) +exc-none+
          (cy180-exc-code cpu) 0
          (cy180-state170 cpu) 0
          (cy180-sys-mode cpu) 1
          (cy180-mmu-en cpu) 0
          (cy180-stba cpu) 0
          (cy180-stlen cpu) 0
          (cy180-ptba cpu) 0
          (cy180-ptlen cpu) 0
          (cy180-page-shift cpu) 13
          (cy180-key cpu) 0
          (cy180-mon-xpva cpu) 0
          (cy180-job-xpva cpu) 0
          (cy180-trap-base cpu) 0
          (cy180-int-en cpu) 0
          (cy180-int-mask cpu) 0
          (cy180-int-pend cpu) 0
          (cy180-fault-pva cpu) 0
          (cy180-clock cpu) 0
          (cy180-timer-cmp cpu) 0))
  (cy180-tlb-flush cpu)
  nil)
