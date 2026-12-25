;;;; sys.lisp - CDC Cyber 200 / Model 205 system mode: Monitor/Job Invisible Exchange, Data Flag traps, 16 I/O channels, and interval timer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; References:
;;;;   - [C205HR] ch. 4 (Invisible Exchange Package, Monitor/Job mode switch,
;;;;     Data Flag branch/trap conditions, Real-Time/Interval Clock) and ch. 5
;;;;     (16 high-speed I/O station channels).
;;;;   - Invisible Exchange Package word layout normalized for xspe *(unverified
;;;;     against VSOS hardware invisible-exchange-package word indices)*:
;;;;       Word   0:     P (48-bit bit address; R0 always reads 0)
;;;;       Words  1..255: R1..R255
;;;;       Word 256:     df (64-bit Data Flag)
;;;;       Word 257:     ptb (Page Table Base)
;;;;       Word 258:     ptl[31:0] | page-shift[39:32] | asid[55:40] | mon[56] | mmu-en[57] | int-en[58]
;;;;       Word 259:     faddr (Fault Bit Address)
;;;;       Word 260:     space-lo
;;;;       Word 261:     space-hi
;;;;       Word 262:     int-mask
;;;;       Word 263:     exc-code[15:0] | exc[23:16]

(in-package :isa.cy200)

;;; ---- Monitor / Job Invisible Exchange ([C205HR] ch. 4) ---------------------

(defun cy200-pkg-rd (base idx)
  (declare (type (unsigned-byte 32) base idx))
  (the (unsigned-byte 64) (with-isa (cy200) (mem 64 (wrap 32 (+ base (* idx 8)))))))

(defun cy200-pkg-wr (base idx val)
  (declare (type (unsigned-byte 32) base idx) (type (unsigned-byte 64) val))
  (with-isa (cy200) (set-mem 64 (wrap 32 (+ base (* idx 8))) (wrap 64 val)))
  nil)

(defun cy200-exchange (cpu pkg-byte-addr toggle-mon)
  "Perform 264-word (2112-byte) Invisible Exchange at physical byte address PKG-BYTE-ADDR.
Swaps P, R1..R255, DF, PTB, PTL/page-shift/ASID/MON/MMU/INT-EN, FADDR, space bounds,
INT-MASK, and EXC-CODE. Flushes APT on ASID or PTB change. Returns 1."
  (declare (type cy200 cpu) (type (unsigned-byte 64) pkg-byte-addr) (type (unsigned-byte 8) toggle-mon))
  (let* ((base (wrap 32 pkg-byte-addr))
         (regs (cy200-r cpu))
         (old-asid (cy200-asid cpu))
         (old-ptb (cy200-ptb cpu))
         (in-p (cy200-pkg-rd base 0))
         (in-df (cy200-pkg-rd base 256))
         (in-ptb (cy200-pkg-rd base 257))
         (in-ctl (cy200-pkg-rd base 258))
         (in-fa (cy200-pkg-rd base 259))
         (in-lo (cy200-pkg-rd base 260))
         (in-hi (cy200-pkg-rd base 261))
         (in-im (cy200-pkg-rd base 262))
         (in-ec (cy200-pkg-rd base 263))
         (out-ctl (logior (cy200-ptl cpu)
                          (ash (cy200-page-shift cpu) 32)
                          (ash (cy200-asid cpu) 40)
                          (ash (logand (cy200-mon cpu) 1) 56)
                          (ash (logand (cy200-mmu-en cpu) 1) 57)
                          (ash (logand (cy200-int-en cpu) 1) 58)))
         (out-ec (logior (cy200-exc-code cpu)
                         (ash (cy200-exc cpu) 16))))
    (declare (type (unsigned-byte 32) base)
             (type (unsigned-byte 16) old-asid)
             (type (unsigned-byte 64) old-ptb in-p in-df in-ptb in-ctl in-fa in-lo in-hi in-im in-ec
                   out-ctl out-ec))
    ;; Save outgoing P at word 0, swap R1..R255
    (cy200-pkg-wr base 0 (logand (wrap 48 (cy200-p cpu)) #xFFFFFFFFFFE0))
    (let ((i 1))
      (declare (type (unsigned-byte 16) i))
      (loop
        (when (>= i 256) (return))
        (let ((nv (cy200-pkg-rd base i)))
          (cy200-pkg-wr base i (aref regs i))
          (setf (aref regs i) nv))
        (setq i (+ i 1))))
    (setf (aref regs 0) 0)
    ;; Save outgoing control words
    (cy200-pkg-wr base 256 (cy200-df cpu))
    (cy200-pkg-wr base 257 (cy200-ptb cpu))
    (cy200-pkg-wr base 258 out-ctl)
    (cy200-pkg-wr base 259 (cy200-faddr cpu))
    (cy200-pkg-wr base 260 (cy200-space-lo cpu))
    (cy200-pkg-wr base 261 (cy200-space-hi cpu))
    (cy200-pkg-wr base 262 (cy200-int-mask cpu))
    (cy200-pkg-wr base 263 out-ec)
    ;; Load incoming control words
    (let ((new-p (logand (wrap 48 in-p) #xFFFFFFFFFFE0))
          (new-sh (bit-field in-ctl 32 8)))
      (setf (cy200-p cpu) new-p
            (cy200-np cpu) new-p
            (cy200-df cpu) in-df
            (cy200-ptb cpu) in-ptb
            (cy200-ptl cpu) (wrap 32 in-ctl)
            (cy200-page-shift cpu) (if (and (>= new-sh 12) (<= new-sh 16)) new-sh 12)
            (cy200-asid cpu) (bit-field in-ctl 40 16)
            (cy200-mon cpu) (if (/= toggle-mon 0)
                                (- 1 (logand (cy200-mon cpu) 1))
                                (bit-at in-ctl 56))
            (cy200-mmu-en cpu) (bit-at in-ctl 57)
            (cy200-int-en cpu) (bit-at in-ctl 58)
            (cy200-faddr cpu) in-fa
            (cy200-space-lo cpu) in-lo
            (cy200-space-hi cpu) in-hi
            (cy200-int-mask cpu) in-im
            (cy200-exc-code cpu) (wrap 16 in-ec)
            (cy200-exc cpu) +exc-none+))
    (when (or (/= (cy200-asid cpu) old-asid) (/= (cy200-ptb cpu) old-ptb))
      (cy200-apt-flush cpu))
    (the (unsigned-byte 8) 1)))

;;; ---- Data Flag, Traps & Interrupt Delivery ---------------------------------

(defun cy200-raise-irq (cpu line)
  "Assert external/channel/timer interrupt LINE (0..63) into INT-PEND."
  (declare (type cy200 cpu) (type (unsigned-byte 8) line))
  (setf (cy200-int-pend cpu) (logior (cy200-int-pend cpu) (wrap 64 (ash 1 (logand line 63)))))
  nil)

(defun cy200-clear-irq (cpu line)
  "Clear interrupt LINE (0..63) in INT-PEND."
  (declare (type cy200 cpu) (type (unsigned-byte 8) line))
  (setf (cy200-int-pend cpu)
        (logand (cy200-int-pend cpu) (logxor #xFFFFFFFFFFFFFFFF (wrap 64 (ash 1 (logand line 63))))))
  nil)

(defun cy200-tick-clock (cpu ticks)
  "Advance 64-bit Cyber 205 real-time clock by TICKS; asserts IRQ bit 16 on timer-cmp match."
  (declare (type cy200 cpu) (type (unsigned-byte 32) ticks))
  (let ((c (wrap 64 (+ (cy200-clock cpu) ticks)))
        (cmp (cy200-timer-cmp cpu)))
    (declare (type (unsigned-byte 64) c cmp))
    (setf (cy200-clock cpu) c)
    (when (and (/= cmp 0) (>= c cmp))
      (cy200-raise-irq cpu 16)))
  nil)

(defun cy200-deliver-exception (cpu)
  "Deliver pending CY200-EXC in system mode.
- :exchange swaps via mon-pkg (Job->Monitor) or faddr>>3 / job-pkg (Monitor->Job).
- Faults/traps/IRQs set corresponding Data Flag bit and enter Monitor via mon-pkg
  (or fallback trap-base vector table). Returns 1 if delivered, 0 on none/halt."
  (declare (type cy200 cpu))
  (let ((exc (cy200-exc cpu)))
    (declare (type (unsigned-byte 8) exc))
    (when (or (= exc +exc-none+) (= exc +exc-halt+))
      (return-from cy200-deliver-exception (the (unsigned-byte 8) 0)))
    (when (= exc +exc-exchange+)
      (let ((pkg (if (= (cy200-mon cpu) 0)
                     (if (/= (cy200-mon-pkg cpu) 0) (cy200-mon-pkg cpu) (ash (cy200-faddr cpu) -3))
                     (if (/= (cy200-faddr cpu) 0) (ash (cy200-faddr cpu) -3) (cy200-job-pkg cpu)))))
        (declare (type (unsigned-byte 64) pkg))
        (setf (cy200-p cpu) (cy200-np cpu))
        (return-from cy200-deliver-exception (cy200-exchange cpu pkg 1))))
    ;; Latch exception bit in Data Flag (DF)
    (setf (cy200-df cpu) (logior (cy200-df cpu) (wrap 64 (ash 1 (logand exc 63)))))
    (cond
      ((and (= (cy200-mon cpu) 0) (/= (cy200-mon-pkg cpu) 0))
       (setf (cy200-exc-code cpu) (if (= (cy200-exc-code cpu) 0) exc (cy200-exc-code cpu)))
       (cy200-exchange cpu (cy200-mon-pkg cpu) 1))
      ((/= (cy200-trap-base cpu) 0)
       (let* ((vbyte (wrap 32 (+ (ash (cy200-trap-base cpu) -3) (* exc 8))))
              (handler (logand (wrap 48 (with-isa (cy200) (mem 64 vbyte))) #xFFFFFFFFFFE0)))
         (declare (type (unsigned-byte 32) vbyte) (type (unsigned-byte 64) handler))
         (setf (cy200-faddr cpu) (cy200-p cpu)
               (cy200-mon cpu) 1
               (cy200-int-en cpu) 0
               (cy200-p cpu) handler
               (cy200-np cpu) handler
               (cy200-exc cpu) +exc-none+)
         (the (unsigned-byte 8) 1)))
      (t (the (unsigned-byte 8) 0)))))

(defun cy200-check-interrupts (cpu)
  "Poll INT-EN and (INT-PEND & INT-MASK); deliver lowest-numbered IRQ -> 1, else 0."
  (declare (type cy200 cpu))
  (when (= (cy200-int-en cpu) 0)
    (return-from cy200-check-interrupts (the (unsigned-byte 8) 0)))
  (let ((active (logand (cy200-int-pend cpu) (cy200-int-mask cpu))))
    (declare (type (unsigned-byte 64) active))
    (when (= active 0)
      (return-from cy200-check-interrupts (the (unsigned-byte 8) 0)))
    (let ((line 0))
      (declare (type (unsigned-byte 8) line))
      (dotimes (i 64)
        (when (/= (logand active (wrap 64 (ash 1 i))) 0)
          (setq line i)
          (return)))
      (cy200-clear-irq cpu line)
      (setf (cy200-exc-code cpu) line
            (cy200-exc cpu) +exc-irq+)
      (cy200-deliver-exception cpu))))

;;; ---- 16 High-Speed I/O Station Channels ([C205HR] ch. 5) -------------------

(defun cy200-chan-start (cpu ch dir phys-byte-addr byte-count)
  "Start Cyber 205 I/O channel CH (0..15) with DIR (1=in, 2=out), PHYS-BYTE-ADDR, and BYTE-COUNT (multiple of 8)."
  (declare (type cy200 cpu) (type (unsigned-byte 8) ch dir)
           (type (unsigned-byte 64) phys-byte-addr) (type (unsigned-byte 32) byte-count))
  (let ((c (logand ch 15)))
    (setf (aref (cy200-ch-active cpu) c) 1
          (aref (cy200-ch-dir cpu) c) (logand dir 3)
          (aref (cy200-ch-addr cpu) c) (logand phys-byte-addr #xFFFFFFFFFFF8)
          (aref (cy200-ch-rem cpu) c) (logand byte-count #xFFFFFFF8)
          (aref (cy200-ch-status cpu) c) 1))
  nil)

(defun cy200-chan-disconnect (cpu ch)
  "Disconnect I/O channel CH (0..15)."
  (declare (type cy200 cpu) (type (unsigned-byte 8) ch))
  (let ((c (logand ch 15)))
    (setf (aref (cy200-ch-active cpu) c) 0
          (aref (cy200-ch-dir cpu) c) +cy200-ch-idle+
          (aref (cy200-ch-rem cpu) c) 0
          (aref (cy200-ch-status cpu) c) 0))
  nil)

(defun cy200-dev-put (cpu ch word64)
  "External station puts 64-bit WORD64 onto channel CH (0..15) input buffer."
  (declare (type cy200 cpu) (type (unsigned-byte 8) ch) (type (unsigned-byte 64) word64))
  (let ((c (logand ch 15)))
    (setf (aref (cy200-ch-data cpu) c) word64
          (aref (cy200-ch-ready cpu) c) 1))
  nil)

(defun cy200-dev-get (cpu ch)
  "External station consumes 64-bit output word from channel CH (0..15) and clears ready."
  (declare (type cy200 cpu) (type (unsigned-byte 8) ch))
  (let* ((c (logand ch 15))
         (w (aref (cy200-ch-data cpu) c)))
    (setf (aref (cy200-ch-ready cpu) c) 0)
    (the (unsigned-byte 64) w)))

(defun cy200-chan-step (cpu)
  "Advance active Cyber 205 I/O channels by one 64-bit word; asserts channel IRQ bit (0..15) on completion."
  (declare (type cy200 cpu))
  (dotimes (ch +cy200-max-chans+)
    (when (/= (aref (cy200-ch-active cpu) ch) 0)
      (let ((rem (aref (cy200-ch-rem cpu) ch))
            (dir (aref (cy200-ch-dir cpu) ch))
            (addr (aref (cy200-ch-addr cpu) ch)))
        (declare (type (unsigned-byte 32) rem) (type (unsigned-byte 8) dir) (type (unsigned-byte 64) addr))
        (cond
          ((= rem 0)
           (setf (aref (cy200-ch-active cpu) ch) 0
                 (aref (cy200-ch-dir cpu) ch) +cy200-ch-idle+
                 (aref (cy200-ch-status cpu) ch) 2)
           (cy200-raise-irq cpu ch))
          ((and (= dir +cy200-ch-in+) (/= (aref (cy200-ch-ready cpu) ch) 0))
           (with-isa (cy200) (set-mem 64 (wrap 32 addr) (aref (cy200-ch-data cpu) ch)))
           (setf (aref (cy200-ch-ready cpu) ch) 0
                 (aref (cy200-ch-addr cpu) ch) (wrap 48 (+ addr 8))
                 (aref (cy200-ch-rem cpu) ch) (if (>= rem 8) (- rem 8) 0))
           (when (= (aref (cy200-ch-rem cpu) ch) 0)
             (setf (aref (cy200-ch-active cpu) ch) 0
                   (aref (cy200-ch-dir cpu) ch) +cy200-ch-idle+
                   (aref (cy200-ch-status cpu) ch) 2)
             (cy200-raise-irq cpu ch)))
          ((and (= dir +cy200-ch-out+) (= (aref (cy200-ch-ready cpu) ch) 0))
           (let ((w (with-isa (cy200) (mem 64 (wrap 32 addr)))))
             (setf (aref (cy200-ch-data cpu) ch) w
                   (aref (cy200-ch-ready cpu) ch) 1
                   (aref (cy200-ch-addr cpu) ch) (wrap 48 (+ addr 8))
                   (aref (cy200-ch-rem cpu) ch) (if (>= rem 8) (- rem 8) 0))
             (when (= (aref (cy200-ch-rem cpu) ch) 0)
               (setf (aref (cy200-ch-active cpu) ch) 0
                     (aref (cy200-ch-dir cpu) ch) +cy200-ch-idle+
                     (aref (cy200-ch-status cpu) ch) 2)
               (cy200-raise-irq cpu ch))))))))
  nil)

;;; ---- System-Mode Reset -----------------------------------------------------

(defun cy200-reset-sys (cpu start-bit-addr)
  "Reset Cyber 200 / Model 205 CPU into Monitor system mode at START-BIT-ADDR."
  (declare (type cy200 cpu) (type (unsigned-byte 64) start-bit-addr))
  (dotimes (i 256)
    (setf (aref (cy200-r cpu) i) 0))
  (let ((p (logand (wrap 48 start-bit-addr) #xFFFFFFFFFFE0)))
    (setf (cy200-p cpu) p
          (cy200-np cpu) p
          (cy200-mon cpu) 1
          (cy200-df cpu) 0
          (cy200-ptb cpu) 0
          (cy200-ptl cpu) 0
          (cy200-page-shift cpu) 12
          (cy200-space-lo cpu) 0
          (cy200-space-hi cpu) 0
          (cy200-vec-max-len cpu) 65535
          (cy200-asid cpu) 0
          (cy200-mon-pkg cpu) 0
          (cy200-job-pkg cpu) 0
          (cy200-trap-base cpu) 0
          (cy200-int-en cpu) 0
          (cy200-int-mask cpu) 0
          (cy200-int-pend cpu) 0
          (cy200-clock cpu) 0
          (cy200-timer-cmp cpu) 0
          (cy200-faddr cpu) 0
          (cy200-exc cpu) +exc-none+
          (cy200-exc-code cpu) 0
          (cy200-sys-mode cpu) 1
          (cy200-mmu-en cpu) 0))
  (cy200-apt-flush cpu)
  (dotimes (ch +cy200-max-chans+)
    (setf (aref (cy200-ch-active cpu) ch) 0
          (aref (cy200-ch-dir cpu) ch) +cy200-ch-idle+
          (aref (cy200-ch-addr cpu) ch) 0
          (aref (cy200-ch-rem cpu) ch) 0
          (aref (cy200-ch-status cpu) ch) 0
          (aref (cy200-ch-data cpu) ch) 0
          (aref (cy200-ch-ready cpu) ch) 0))
  nil)
