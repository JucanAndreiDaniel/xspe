;;;; sched.lisp - the DS's clock: its event slots, the ARM9's interrupt bits, the hooks of its HLE ARM7.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The clock, the events and the interrupt controller are src/sys/gbads/
;;;; board.lisp's; this file names the DS's. Time is counted in bus cycles
;;;; (33.513982 MHz, params.lisp) in *CYCLES*; the ARM9 runs two instructions
;;;; a bus cycle (base.lisp's +INSNS-PER-CYCLE+), as [SCARLETNX-NDS]
;;;; src/nds/cpu/cpu.c charges its blocks (caches and wait states are not
;;;; modelled). The event slots: the LCD (a line's horizontal blank, then its
;;;; end, lcd.lisp), the four timers' overflows (timers.lisp), and the ARM7's
;;;; three (the sound driver's tick and its alarms, which the HLE ARM7 sets,
;;;; arm7/; the IPC word it takes), the ARM7's own timers, and the RTC's
;;;; interrupts; cpu.lisp's BOARD-EVENT runs them. A DMA
;;;; transfer, a card read and the divider take no time, as in [SCARLETNX-NDS].
;;;;
;;;; The ARM9's interrupt controller (GBATEK "DS Interrupts" *(unverified)*):
;;;; IME (04000208h, bit 0), IE (04000210h) and IF (04000214h, a 1 written
;;;; clears a bit). The bit numbers: 0 VBlank, 1 HBlank, 2 VCount, 3-6 the
;;;; timers, 7 the RTC (the ARM7's), 8-11 the DMA channels, 12 the keypad, 16 IPCSYNC, 17 the IPC send
;;;; FIFO empty, 18 the IPC receive FIFO not empty, 19 the card's transfer done,
;;;; 20 the card's IREQ, 21 the geometry FIFO ([SCARLETNX-NDS] nds.h).

(in-package :sys.nds)

;;; ---- the event slots (base.lisp's +EV-COUNT+ is 13) -----------------------------------------------------

(defconstant +ev-lcd+ 0)
(defconstant +ev-arm7-tick+ 5)           ; the HLE ARM7's sound driver's tick
(defconstant +ev-arm7-alarm+ 6)          ; the first of its alarms due
(defconstant +ev-ipc+ 7)                 ; the ARM7 takes the oldest word the ARM9 sent (io.lisp)
                                         ; 8-11: the ARM7's timers (base.lisp's +EV-TIMER7+)
(defconstant +ev-rtc+ 12)                ; the RTC's interrupts, looked at each 32nd of a second (rtc.lisp)

;;; ---- the ARM9's interrupts' bits ----------------------------------------------------------------------------

(defconstant +irq-vblank+ 0)
(defconstant +irq-hblank+ 1)
(defconstant +irq-vcount+ 2)
(defconstant +irq-rtc+ 7)                ; the ARM7's alone: the RTC chip's
(defconstant +irq-dma0+ 8)
(defconstant +irq-keypad+ 12)
(defconstant +irq-ipc-sync+ 16)
(defconstant +irq-ipc-send-empty+ 17)
(defconstant +irq-ipc-recv+ 18)
(defconstant +irq-card-done+ 19)
(defconstant +irq-card-ireq+ 20)
(defconstant +irq-gxfifo+ 21)

;;; ---- the ARM7 run from its program (arm7cpu.lisp): its state, which the bus and the registers read --------

;; the ARM7's state is the board's second CPU's (src/sys/gbads/board.lisp's *ARM7*)
(declaim (type u8 *arm7-lle* *arm7-bus* *arm7-halted*) (type u64 *arm7-cycles* *arm7-insns*) (type u16 *dispstat7*))
(defparameter *arm7-lle* 0)              ; 1: the card's ARM7 program runs (the boot's choice, boot.lisp)
(defparameter *arm7-bus* 0)              ; 1 while the ARM7 runs: the bus is its map (bus7.lisp)
(defparameter *arm7-halted* 0)
(defparameter *arm7-cycles* 0)           ; its clock, bus cycles
(defparameter *arm7-insns* 0)
(defparameter *dispstat7* 0)             ; the ARM7's DISPSTAT: its interrupts asked for, its VCOUNT match (lcd.lisp)

;;; ---- the HLE ARM7's hooks: the arm7/ area defines them again ------------------------------------------
;;;
;;; Without them (an lle build, which has no ARM7 program run yet) the board
;;; says what is missing, one time, and goes on where it can: the ARM7's side
;;; of the FIFO takes the words and answers none.

(declaim (type u64 *arm7-unanswered*))
(defparameter *arm7-unanswered* 0)       ; words sent to the ARM7 that nothing answered
(declaim (type u64 *opt-watch*))
(defparameter *opt-watch* 0)            ; --watch: the ARM9's writes to the word at this address said; 0 none

(declaim (notinline arm7-send arm7-sync arm7-line arm7-tick arm7-alarm arm7-reset arm7-say-summary gpu-say-summary))
(defun arm7-send (word)
  "the ARM9 sent WORD over the IPC FIFO to the ARM7"
  (declare (type u32 word) (ignore word))
  (setq *arm7-unanswered* (+ *arm7-unanswered* 1))
  (when (once 1) (say 0 "nds: the ARM9 sends to the ARM7, and this build runs no ARM7 (hle off): no answer"))
  nil)
(defun arm7-sync () "the ARM9 wrote IPCSYNC's output" nil)
(defun arm7-line (line) "line LINE of the display began" (declare (type u32 line) (ignore line)) nil)
(defun arm7-tick () (board-schedule +ev-arm7-tick+ +ev-never+) nil)
(defun arm7-alarm () (board-schedule +ev-arm7-alarm+ +ev-never+) nil)
(defun arm7-reset () "the ARM7's side at the boot (its devices, its events)" nil)
(defun arm7-say-summary () nil)
;; the GPU's counts at a run's end (a GPU area may define it again)
(defun gpu-say-summary () nil)
