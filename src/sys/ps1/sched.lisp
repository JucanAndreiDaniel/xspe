;;;; sched.lisp - the PS1's clock: CPU cycles, device events, video timing, interrupts, the run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Time is counted in CPU cycles (33.8688 MHz, [PSXSPX] "Hardware
;;;; Numbers"), in *NOW*; every instruction counts *CPI* of them (a
;;;; constant: caches, wait states and the multiplier's and GTE's latency
;;;; are not modelled). Each device that does something at a time of its
;;;; own (the video beam, the timers, the CD-ROM drive, DMA completions,
;;;; the serial port, the SPU's output) keeps one event slot: the cycle of
;;;; its next event, or none. *NEXT-EVENT* is the earliest; the run loop
;;;; checks it after each instruction and runs every event due. Reads and
;;;; writes of a device first bring it up to *NOW* (the timers count
;;;; between events, computed when read). Everything happens in that one
;;;; order: a run is the same for the same disc and input (the machine has
;;;; no other clock), which is what --deterministic means here.
;;;;
;;;; Video timing ([PSXSPX] "GPU Timings"): a scanline is 3413 GPU clocks
;;;; in NTSC and 3406 in PAL, 2560 of them visible (then hblank), at
;;;; 53.693175 MHz and 53.203425 MHz; a frame is 263 or 314 lines; vblank
;;;; starts at line 240 (as [XPS1EMU] has it) and raises IRQ0. GPU clocks
;;;; become CPU cycles by the exact ratio of the two clocks.
;;;;
;;;; The interrupt controller ([PSXSPX] "Interrupts"): I_STAT (1F801070h,
;;;; bits set by the devices, acknowledged by writing 0) and I_MASK
;;;; (1F801074h); their AND drives the CPU's Cause.IP2 (bit 10).

(in-package :sys.ps1)

;;; ---- the machine ---------------------------------------------------------------------------

(declaim (type mips *cpu*) (type gpu *gpu*))
(defvar *cpu* (make-mips))
(defvar *gpu* (make-gpu))

(declaim (type u64 *now* *next-event* *insns* *vblanks* *frames* *frame-limit* *insn-limit*)
         (type u32 *cpi*) (type u8 *ps1-stop*))
(defparameter *now* 0)
(defparameter *next-event* 0)
(defparameter *cpi* 2)                 ; cycles per instruction
(defparameter *insns* 0)
(defparameter *vblanks* 0)
(defparameter *frames* 0)              ; frames shown (one per vblank with the display on)
(defparameter *frame-limit* 0)         ; 0: none
(defparameter *insn-limit* 0)          ; 0: none
(defparameter *ps1-stop* 0)            ; 1: the run ends (a limit; 2 the program halted; 3 a fault)

;;; ---- RAM (the core's flat memory at the physical address, bus.lisp) --------------------------------------------------------------------------------------

(defmacro ram-read32 (p) `(bswap 32 (mem-read 32 ,p)))
(defmacro ram-read16 (p) `(bswap 16 (mem-read 16 ,p)))
(defmacro ram-read8 (p) `(mem-read 8 ,p))
(defmacro ram-write32 (p v) `(mem-write 32 ,p (bswap 32 ,v)))
(defmacro ram-write16 (p v) `(mem-write 16 ,p (bswap 16 ,v)))
(defmacro ram-write8 (p v) `(mem-write 8 ,p ,v))

;;; ---- interrupts ------------------------------------------------------------------------------

(defconstant +irq-vblank+ 0)
(defconstant +irq-gpu+ 1)
(defconstant +irq-cdrom+ 2)
(defconstant +irq-dma+ 3)
(defconstant +irq-timer0+ 4)
(defconstant +irq-timer1+ 5)
(defconstant +irq-timer2+ 6)
(defconstant +irq-sio+ 7)               ; controllers and memory cards
(defconstant +irq-sio1+ 8)
(defconstant +irq-spu+ 9)
(defconstant +irq-pio+ 10)              ; also lightpens

(declaim (type u32 *i-stat* *i-mask*))
(defparameter *i-stat* 0)
(defparameter *i-mask* 0)

(defun irq-update ()
  "Cause.IP2 (bit 10) from I_STAT AND I_MASK"
  (let ((c (aref (mips-cop0 *cpu*) 13)))
    (setf (aref (mips-cop0 *cpu*) 13)
          (if (/= (logand *i-stat* *i-mask*) 0) (logior c #x400) (logand c #xFFFFFBFF))))
  nil)

(defun irq-raise (n)
  "interrupt line N of the controller"
  (declare (type u8 n))
  (setq *i-stat* (logior *i-stat* (ash 1 n)))
  (irq-update))

;;; ---- events ----------------------------------------------------------------------------------

(defconstant ev-video 0)
(defconstant ev-timer 1)                ; 1, 2, 3: the timers
(defconstant ev-cdrom 4)
(defconstant ev-dma 5)
(defconstant ev-sio 6)
(defconstant ev-spu 7)
(defconstant ev-count 8)
(defconstant ev-never #xFFFFFFFFFFFFFFFF)

(declaim (type (simple-array (unsigned-byte 64) (8)) *ev-at*))
(defparameter *ev-at* (make-array 8 :element-type '(unsigned-byte 64) :initial-element #xFFFFFFFFFFFFFFFF))

(defun sched-recompute ()
  (let ((m ev-never))
    (declare (type u64 m))
    (dotimes (i ev-count) (setq m (min m (aref *ev-at* i))))
    (setq *next-event* m))
  nil)

(defun sched-at (slot at)
  "event SLOT at cycle AT (EV-NEVER: none)"
  (declare (type u8 slot) (type u64 at))
  (setf (aref *ev-at* slot) at)
  (if (< at *next-event*) (setq *next-event* at) (sched-recompute))
  nil)

(defun sched-in (slot cycles)
  (declare (type u8 slot) (type u64 cycles))
  (sched-at slot (+ *now* cycles)))

;;; ---- video timing ---------------------------------------------------------------------------

(declaim (type u64 *video-base-cycle* *video-gclk* *video-base-gclk*)
         (type u32 *line* *odd-line* *in-hblank* *field*))
(defparameter *video-base-cycle* 0)     ; the CPU cycle at GPU clock *video-base-gclk*
(defparameter *video-base-gclk* 0)
(defparameter *video-gclk* 0)           ; the GPU clock of the next video event
(defparameter *line* 0)
(defparameter *in-hblank* 0)
(defparameter *odd-line* 0)             ; GPUSTAT.31
(defparameter *field* 0)                ; GPUSTAT.13 in interlaced modes

(defun ps1-pal-p () (gpu-pal-p *gpu*))

(defun gpu-hz () (if (ps1-pal-p) 53203425 53693175))

(defun gclk-cycle (g)
  "the CPU cycle of GPU clock G (on the current ratio, from the base)"
  (declare (type u64 g))
  (+ *video-base-cycle* (ceiling (* (- g *video-base-gclk*) 33868800) (gpu-hz))))

(defun video-schedule ()
  (sched-at ev-video (max *now* (gclk-cycle *video-gclk*))))

(defun video-rebase ()
  "before GP1(08h), which may change the GPU's clock (PAL or NTSC): the
   base moves to now, in the clock that ran until now"
  (setq *video-base-gclk* (min *video-gclk*
                               (+ *video-base-gclk* (floor (* (- *now* *video-base-cycle*) (gpu-hz)) 33868800)))
        *video-base-cycle* *now*)
  nil)

(declaim (notinline ps1-vblank rcnt-hblank rcnt-vblank))
(defun ps1-vblank () nil)               ; defined again by present.lisp and the HLE
(defun rcnt-hblank () nil)              ; rcnt.lisp
(defun rcnt-vblank () nil)

(defun video-event ()
  "an hblank starts, or a line ends"
  (let* ((pal (ps1-pal-p)) (scanl (if pal 3406 3413)) (lines (if pal 314 263)))
    (if (= *in-hblank* 0)
        (progn
          (setq *in-hblank* 1)
          (rcnt-hblank)
          (setq *video-gclk* (+ *video-gclk* (- scanl 2560))))
        (progn
          (setq *in-hblank* 0 *line* (+ *line* 1))
          (setq *odd-line* (if (and (< *line* 240) (logbitp 0 *line*)) 1 0))
          (when (= *line* 240)
            (setq *vblanks* (+ *vblanks* 1))
            (irq-raise +irq-vblank+)
            (rcnt-vblank)
            (ps1-vblank))
          (when (>= *line* lines)
            (setq *line* 0 *field* (logxor *field* 1))
            (rcnt-vblank))
          (setq *video-gclk* (+ *video-gclk* 2560)))))
  (video-schedule))

;;; ---- the devices' events ----------------------------------------------------------------------

(declaim (notinline rcnt-event cdrom-event dma-event sio-event spu-event))
(defun rcnt-event (i) (declare (type u8 i) (ignore i)) nil)
(defun cdrom-event () nil)
(defun dma-event () nil)
(defun sio-event () nil)
(defun spu-event () nil)

(defun run-events ()
  "every event due at *NOW*"
  (loop
    (when (> *next-event* *now*) (return))
    (let ((slot 0) (at ev-never))
      (declare (type u8 slot) (type u64 at))
      (dotimes (i ev-count)
        (when (< (aref *ev-at* i) at) (setq at (aref *ev-at* i) slot i)))
      (setf (aref *ev-at* slot) ev-never)
      (sched-recompute)
      (case slot
        (0 (video-event))
        (1 (rcnt-event 0)) (2 (rcnt-event 1)) (3 (rcnt-event 2))
        (4 (cdrom-event))
        (5 (dma-event))
        (6 (sio-event))
        (t (spu-event)))))
  nil)

;;; ---- the devices' ports (defined in their files) ---------------------------------------------

(declaim (notinline sio-read sio-write spu-read16 spu-write16 mdec-read mdec-write))
(defun sio-read (a) (declare (type u32 a) (ignore a)) 0)
(defun sio-write (a v) (declare (type u32 a v) (ignore a v)) nil)
(defun spu-read16 (a) (declare (type u32 a) (ignore a)) 0)
(defun spu-write16 (a v) (declare (type u32 a) (type u16 v) (ignore a v)) nil)
(defun mdec-read (a) (declare (type u32 a) (ignore a)) 0)
(defun mdec-write (a v) (declare (type u32 a v) (ignore a v)) nil)

(declaim (notinline spu-reset sio-reset mdec-reset))
(defun spu-reset () nil)
(defun sio-reset () nil)
(defun mdec-reset () nil)

;;; ---- the run loop --------------------------------------------------------------------------------

;; The HLE BIOS (src/sys/ps1/bios) lives at addresses in the BIOS ROM's
;; range that no ROM code uses: a pc in BFC10000h-BFC1FFFFh is a call into
;; it. PS1-HLE-TRAP (defined again by the BIOS) runs the call -> 0 go on,
;; 1 blocked (the CPU idles until an event, then the call runs again), 2
;; the program has ended.
(defconstant +hle-trap-base+ #xBFC10000)
(defconstant +hle-trap-ret+ #xBFC1FFF0)    ; where a guest function the HLE calls returns to
;; The HLE never runs the machine itself: a BIOS function that calls guest
;; functions (interrupt handlers, event callbacks) sets the CPU up to call
;; one with its return address at +HLE-TRAP-RET+ and goes on from there
;; when it returns (src/sys/ps1/bios/kernel.lisp, "continuations").

(declaim (notinline ps1-hle-trap))
(defun ps1-hle-trap () 2)

;; 1: the HLE BIOS runs (the default); 0: a real BIOS image is in the ROM
;; (--bios), whose code at those addresses runs as any other
(declaim (type u8 *hle-on*))
(defparameter *hle-on* 1)

(defun ps1-idle ()
  "nothing to run until the next event: time moves to it, then an
   interrupt that became pending is taken"
  (when (> *next-event* *now*)
    (setq *now* (if (= *next-event* ev-never) (+ *now* 1000) *next-event*)))
  (run-events)
  (r3000a-interrupt *cpu*)
  nil)

(defun ps1-limits ()
  (when (or (and (/= *frame-limit* 0) (>= *frames* *frame-limit*))
            (and (/= *insn-limit* 0) (>= *insns* *insn-limit*)))
    (when (= *ps1-stop* 0) (setq *ps1-stop* 1)))
  nil)

(defun ps1-run ()
  "run the machine until a limit (*FRAME-LIMIT*, *INSN-LIMIT*) or the end:
   *PS1-STOP* then says why (1 a limit, 2 the program ended)"
  (let ((cpu *cpu*))
    (loop
      (when (>= *now* *next-event*)
        (run-events)
        (ps1-limits))
      (when (/= *ps1-stop* 0) (return))
      (let ((pc (mips-pc cpu)))
        (if (and (= (logand pc #xFFFF0000) +hle-trap-base+) (= *hle-on* 1))
            (let ((r (the u8 (ps1-hle-trap))))
              (cond ((= r 1) (ps1-idle) (ps1-limits))
                    ((= r 2) (setq *ps1-stop* 2))))
            (progn
              (r3000a-sys-step cpu)
              (setq *now* (+ *now* *cpi*) *insns* (+ *insns* 1)))))))
  nil)
