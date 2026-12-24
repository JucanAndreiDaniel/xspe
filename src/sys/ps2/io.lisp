;;;; io.lisp - the EE's registers at #x10000000: INTC, timers, GIF, VIF and DMAC registers, FIFOs, SIF, the debug console.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [EEUM] "Register Map", ps2tek [PS2TEK] "EE Registers". The registers
;;;; are words in *IO* (the 64 KiB from #x10000000), read and written as
;;;; stored except where a device gives them meaning:
;;;;
;;;;   #x10000000 + #x800 n  timer n: COUNT +0, MODE +#x10, COMP +#x20, HOLD +#x30
;;;;   #x10003000            GIF: CTRL, MODE, STAT (+#x20) ...
;;;;   #x10003800 / 3C00     VIF0 / VIF1 registers (vif.lisp)
;;;;   #x10004000 / 5000     VIF0 / VIF1 FIFO, #x10006000 the GIF FIFO (PATH3):
;;;;                         128-bit writes
;;;;   #x10008000 ...        DMA channels (dmac.lisp), #x1000E000 the DMAC's
;;;;                         D_CTRL D_STAT D_PCR D_SQWC D_RBSR D_RBOR D_STADR
;;;;   #x1000F000 I_STAT     INTC: write 1 clears; #x1000F010 I_MASK: write 1 toggles
;;;;   #x1000F180            KPUTCHAR: a character to the debug console
;;;;   #x1000F200 ...        SIF: MSCOM SMCOM MSFLG SMFLG CTRL
;;;;   #x1000F520 D_ENABLER, #x1000F590 D_ENABLEW (its write side)
;;;;
;;;; INTC [EEUM] "INTC": the lines 0 GS, 1 SBUS, 2 VBLANK start, 3 VBLANK
;;;; end, 4 VIF0, 5 VIF1, 6 VU0, 7 VU1, 8 IPU, 9-12 timers 0-3, 13 SFIFO,
;;;; 14 VU0 watchdog; the EE's INT0 (Cause.IP2) is I_STAT & I_MASK /= 0.
;;;;
;;;; Timers [EEUM] "Timer": COUNT counts BUSCLK (the EE's clock / 2), /16,
;;;; /256 or H-blanks (MODE.CLKS) while MODE.CUE; COMP with MODE.CMPE
;;;; interrupts (EQUF) and with ZRET clears the count; the overflow past
;;;; #xFFFF with OVFE interrupts (OVFF); writing 1 to EQUF/OVFF clears
;;;; them. The count is computed from the cycle it was last set at, so a
;;;; timer costs nothing between its events; its ticks fall on the EE clock's
;;;; multiples of its rate, whatever the cycle a write came at (PCSX2's
;;;; Counters.cpp keeps that phase, rcntWmode's startCycle), so a write
;;;; drops no part of a tick. Gates (GATE/GATS/GATM) are not modelled.
;;;;
;;;; The EE's clock in the middle of a run of instructions is EE-NOW: the
;;;; run's start (*EE-CYCLES*) and +EE-CPI+ cycles for each instruction
;;;; retired since, so a timer read twice in a row moves as the instructions
;;;; between take. COP0's Count and the performance counters are brought up
;;;; to it when a move reads or writes them (R5900-COUNTERS-SYNC): Count
;;;; counts every CPU cycle [EEUM] 4.x, a counter PCR0/PCR1 the cycles while
;;;; PCCR.CTE is set and its field enables the mode the core is in, for the
;;;; event "processor cycle" (event 1, [PS2AUTOTESTS] cpu/ee_cop0/performance);
;;;; its other events are not modelled.

(in-package :sys.ps2)

(declaim (type (simple-array (unsigned-byte 32) (16384)) *io*)
         (type (unsigned-byte 64) *ee-cycles*)
         (type gsm *gsm*))
(defparameter *io* (make-array 16384 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ee-cycles* 0)            ; the virtual clock: EE cycles since the reset, at the run's start
(defconstant +ee-cpi+ 2)                ; the cycles each instruction counts (run.lisp)
(declaim (type (unsigned-byte 64) *ee-retired-mark* *cop0-synced*))
(defparameter *ee-retired-mark* 0)      ; the EE's instructions retired when *EE-CYCLES* was last moved on
(defparameter *cop0-synced* 0)          ; the clock Count and the performance counters were brought up to
(defvar *gsm* (make-gsm))

(defconstant +ee-hz+ 294912000)
;; the video mode's timing, which SetGsCrt sets (VIDEO-MODE-SET, run.lisp): a line, the EE timers' HBLNK clock and
;; SetAlarm's unit; NTSC's until the program sets a mode
(defconstant +hsync-ntsc+ 18743)        ; an NTSC line: 294.912 MHz / 15734.26 Hz
(defconstant +hsync-pal+ 18874)         ; a PAL line: 294.912 MHz / 15625 Hz (625 lines, 25 frames a second)
(declaim (type (unsigned-byte 32) *hsync-cycles*))
(defparameter *hsync-cycles* +hsync-ntsc+)

(defmacro io-reg (p) `(aref *io* (ldb (byte 14 2) ,p)))

;; SMFLAG once the IOP is up: SIF_STAT_SIFINIT, which the IOP's sifman sets, CMDINIT, which its sifcmd sets
;; and the EE's sceSifInitCmd waits for, and BOOTEND ([PS2SDK] sifman.c, sifcmd.c; [PLAY]'s reset value has the
;; last two). The EE's writes that clear them before an IOP reset are not kept: the IOP here is up again at once.
(defconstant +sif-smflg+ #x70000)

;;; ---- the registers ---------------------------------------------------------------------------

;; timer n's set of 800h bytes from 10000000h; an access ignores the low four bits of the address
(defdevice eetimer :size #x2000)
(defdevreg eetimer count (#x000 :count 4 :stride #x800) :access :ro :moves t
  :read (logand (tm-count (wrap 8 i)) #xFFFF) :write ((tm-rebase (wrap 8 i) v)))
(defdevreg eetimer mode (#x010 :count 4 :stride #x800) :var *tm-mode* :access :ro   ; stored by the write below
  :write ((tm-mode-written (wrap 8 i) v)))
(defdevreg eetimer comp (#x020 :count 4 :stride #x800) :var *tm-comp* :keep #xFFFF)
(defdevreg eetimer hold (#x030 :count 4 :stride #x800) :var *tm-hold* :keep #xFFFF)
(define-device-access eetimer :read tm-reg-read :write tm-reg-write)

;; the rest of the 64 KiB from 10000000h: a word is kept in *IO* as written where no register is
(defdevice ee :size #x10000 :rest (io-reg off) :rest-write ((setf (io-reg off) v)))
(defdevreg ee gif-stat #x3020 :access :ro :read (gif-stat))
(defdevreg ee intc-stat #xF000 :var *intc-stat* :fields ((lines 0 32 :w1c))
  :read (progn (when (intc-waiting-p) (setq *intc-due* *ee-cycles*))   ; the read saw the line: INT0 follows it
               *intc-stat*)
  :read-acts t)
(defdevreg ee intc-mask #xF010 :var *intc-mask* :access :ro     ; a 1 written turns a line's bit over
  :write ((setq *intc-mask* (logand (logxor old v) #x7FFF))))
(defdevreg ee kputchar #xF180 :access :wo :keep 0 :write ((kputchar (ldb (byte 8 0) v))))
(defdevreg ee sif-smflg #xF230 :access :ro :read +sif-smflg+)   ; what is written is kept, and read by nobody
(defdevreg ee sif-smflg-written #xF230 :access :wo :place (io-reg #x1000F230))
(defdevreg ee d-enabler #xF520 :access :ro :read (io-reg #x1000F590))
(defdevreg ee d-enabler-written #xF520 :access :wo :place (io-reg #x1000F520))
(defdevreg ee d-enablew #xF590 :place (io-reg #x1000F590) :write ((dmac-kick-all)))
(define-device-access ee :read ee-reg-read :write ee-reg-write)

;; the registers are words: any other address is plain memory
(defun ee-read (p)
  (declare (type u32 p))
  (if (= (logand p 3) 0) (ee-reg-read (logand p #xFFFF)) (io-reg p)))

(defun ee-write (p v)
  (declare (type u32 p v))
  (if (= (logand p 3) 0) (ee-reg-write (logand p #xFFFF) v) (setf (io-reg p) v))
  nil)


;; INTC's interrupt (INT0) and a program polling I_STAT. A program may poll I_STAT for a line whose handler
;; is installed and enabled (libgraph's sceGsSyncV without a callback waits so for VBLANK start, interrupts
;; on), and the kernel's handler clears the line's bit. On the console the loop spends its time in the
;; uncached read of I_STAT: the line rises while the read is on the bus, the read returns it set, and the
;; core takes the interrupt once the load is done, so the handler runs and the loop then sees the bit. Here
;; time moves between instructions, so the core takes INT0 after the first instruction that reads I_STAT
;; with the line set and enabled, or +INTC-LATENCY+ cycles after the line rose, whichever comes first (the
;; EE single-steps meanwhile, run.lisp): a polling loop of up to 32 instructions sees every rise. PCSX2's
;; R5900.cpp too takes INT0 later, 4 cycles after, at the end of the running block. The DMAC's INT1 is
;; taken at once.
(defconstant +intc-latency+ 64)
(declaim (type (unsigned-byte 64) *intc-due*))
(defparameter *intc-due* 0)             ; the cycle from which INT0 is taken (kern.lisp's KERN-INTERRUPTS)

(defun intc-waiting-p ()
  "is an enabled INTC line set whose interrupt is not due yet"
  (and (/= (logand *intc-stat* *intc-mask*) 0) (> *intc-due* *ee-cycles*)))

(defun intc-raise (line)
  "INTC line LINE is asserted: its I_STAT bit; when it rises, INT0 waits (+INTC-LATENCY+)"
  (declare (type (unsigned-byte 8) line))
  (unless (logbitp line *intc-stat*)
    (setq *intc-due* (+ *ee-cycles* +intc-latency+)))
  (setq *intc-stat* (logior *intc-stat* (ash 1 line)))
  nil)

;; the EE's clock now: in the middle of a run, the run's start and the instructions retired since
(defun ee-now ()
  (wrap 64 (+ *ee-cycles* (* (- (mips-retired *ee*) *ee-retired-mark*) +ee-cpi+))))

;; COP0's Count and its performance counters up to the clock (isa.mips's stub, called by the moves that read or
;; write them): Count by the cycles since; PCR0 and PCR1 too, while PCCR.CTE and the counter's field holds event 1
;; (processor cycle) and the bit of the core's mode (EXL 1, K 2, S 3, U 4; counter 1's field 10 bits above)
(defun isa.mips::r5900-counters-sync (cpu)
  (declare (type mips cpu))
  (let* ((now (ee-now)) (d (wrap 64 (- now *cop0-synced*))) (c (mips-cop0 cpu)) (pccr (aref c 25)))
    (declare (type (unsigned-byte 64) now d) (type (unsigned-byte 32) pccr))
    (setq *cop0-synced* now)
    (setf (aref c 9) (wrap 32 (+ (aref c 9) d)))
    (when (logbitp 31 pccr)
      (let* ((s (aref c 12))
             (mode (if (/= (logand s 6) 0) 1 (case (ldb (byte 2 3) s) (0 2) (1 3) (t 4)))))
        (declare (type (unsigned-byte 32) s mode))
        (dotimes (k 2)
          (let ((field (ash pccr (- (* 10 k)))))
            (declare (type (unsigned-byte 32) field))
            (when (and (logbitp mode field) (= (ldb (byte 5 5) field) 1))
              (setf (aref (mips-cop0x cpu) (+ 8 k)) (wrap 32 (+ (aref (mips-cop0x cpu) (+ 8 k)) d)))))))))
  nil)

;;; ---- timers -------------------------------------------------------------------------------

(declaim (type (simple-array (unsigned-byte 64) (4)) *tm-base-cycle*)
         (type (simple-array (unsigned-byte 32) (4)) *tm-base-count*))
(defparameter *tm-base-cycle* (make-array 4 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *tm-base-count* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))

(defun tm-div (n)
  "EE cycles per count of timer N"
  (declare (type (unsigned-byte 8) n))
  (case (logand (aref *tm-mode* n) 3) (0 2) (1 32) (2 512) (t *hsync-cycles*)))

(defun tm-count (n)
  "timer N's count now (unwrapped: past #xFFFF until its event is handled): its ticks since it was set, each at a
   multiple of its rate on the EE's clock"
  (declare (type (unsigned-byte 8) n))
  (if (logbitp 7 (aref *tm-mode* n))
      (let ((div (tm-div n)))
        (+ (aref *tm-base-count* n) (- (floor (ee-now) div) (floor (aref *tm-base-cycle* n) div))))
      (aref *tm-base-count* n)))

(defun tm-rebase (n count)
  (declare (type (unsigned-byte 8) n) (type (unsigned-byte 32) count))
  (setf (aref *tm-base-count* n) (logand count #xFFFF) (aref *tm-base-cycle* n) (ee-now))
  nil)

(defun tm-next-event (n)
  "the cycle of timer N's next compare or overflow event, or #xFFFFFFFFFFFFFFFF"
  (declare (type (unsigned-byte 8) n))
  (let ((mode (aref *tm-mode* n)) (best #xFFFFFFFFFFFFFFFF))
    (declare (type (unsigned-byte 64) best))
    (when (logbitp 7 mode)
      ;; the tick that brings the count to K is the (K - base)th multiple of the rate past the one before BC
      (let* ((c (tm-count n)) (div (tm-div n)) (base (aref *tm-base-count* n))
             (tick0 (floor (aref *tm-base-cycle* n) div)))
        (when (and (logbitp 8 mode) (< c (aref *tm-comp* n)))
          (setq best (min best (* div (+ tick0 (- (aref *tm-comp* n) base))))))
        (when (logbitp 9 mode)
          (setq best (min best (* div (+ tick0 (- #x10000 base))))))))
    best))

(defun timers-update ()
  "the timer events due by now: flags, interrupts, ZRET and wrap"
  (dotimes (n 4)
    (let ((mode (aref *tm-mode* n)))
      (when (logbitp 7 mode)
        (let ((c (tm-count n)) (comp (aref *tm-comp* n)))
          (when (and (logbitp 8 mode) (>= c comp)
                     (< (aref *tm-base-count* n) comp))
            (setf (aref *tm-mode* n) (logior (aref *tm-mode* n) #x400))
            (intc-raise (+ 9 n))
            (when (logbitp 6 mode)              ; ZRET: the count restarts at each COMP (PCSX2's counter -= target)
              (tm-rebase n (mod (- c comp) (max 1 comp)))
              (setq c (tm-count n))))
          (when (> c #xFFFF)
            (when (logbitp 9 mode)
              (setf (aref *tm-mode* n) (logior (aref *tm-mode* n) #x800))
              (intc-raise (+ 9 n)))
            (tm-rebase n (logand c #xFFFF)))))))
  nil)

(defun timers-next-event ()
  (min (tm-next-event 0) (tm-next-event 1) (tm-next-event 2) (tm-next-event 3)))

(defun tm-mode-written (n v)
  "timer N's MODE written: the count goes on from here; EQUF and OVFF (bits 10 and 11) are cleared by a 1"
  (declare (type (unsigned-byte 8) n) (type (unsigned-byte 32) v))
  (tm-rebase n (logand (tm-count n) #xFFFF))
  (setf (aref *tm-mode* n) (logand (logior (logand v #x3FF) (logand (aref *tm-mode* n) #xC00))
                                   (lognot (logand v #xC00))))
  nil)

;;; ---- the debug console ----------------------------------------------------------------------

(defconstant +kputchar-max+ 4096)      ; a line kept whole up to 4 KiB before splitting
(declaim (type (unsigned-byte 32) *kputchar-n* *kputchar-buf*))
(defparameter *kputchar-n* 0)          ; characters of the line so far
(defparameter *kputchar-buf* 0)        ; the line, in staging

(defun kputchar (c)
  "a character of the debug console: the line is said when it ends, or when the buffer is full
   before the next printable character is kept"
  (declare (type (unsigned-byte 8) c))
  (when (= *kputchar-buf* 0) (setq *kputchar-buf* (stage-alloc +kputchar-max+)))
  (cond ((= c 10)
         (say 1 "tty: " (text *kputchar-buf* *kputchar-n*))
         (setq *kputchar-n* 0))
        ((and (>= c 32) (< c 127))
         (when (>= *kputchar-n* +kputchar-max+)
           (say 1 "tty: " (text *kputchar-buf* *kputchar-n*))
           (setq *kputchar-n* 0))
         (mem-write 8 (+ *kputchar-buf* *kputchar-n*) c)
         (setq *kputchar-n* (+ *kputchar-n* 1))))
  nil)
