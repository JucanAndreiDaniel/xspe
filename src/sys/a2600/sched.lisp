;;;; sched.lisp - the Atari 2600's clock: the 6507's cycles, the TIA's line and its frames.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The TIA divides its colour clock by three and gives the result to the CPU
;;;; as its clock [SPG TIA 1A 2.D, SPG 3.2], so one CPU cycle is three colour
;;;; clocks and the two clocks are locked: this machine has no clock of its own
;;;; apart from that ratio. The machine counts its time in CPU cycles (*CYCLES*,
;;;; the RIOT's cycles too, riot.lisp) and the TIA counts the colour clocks of
;;;; its line (*HCLK*, 0 to 227 of 228, tia.lisp).
;;;;
;;;; There is no event queue and no clock ahead of the CPU's: every device
;;;; moves with the CPU's bus cycles (mem.lisp), so a run is the same for the
;;;; same cartridge and the same input, which is what --deterministic says.
;;;;
;;;; The frame is the program's: the TIA has no vertical counter [SPG TIA 1A
;;;; 2.B, SPG 3.3]. A frame ends at the end of VSYNC, or at 400 lines with no
;;;; VSYNC in between, so that a program that never strobes VSYNC still ends
;;;; its frames (the guard; the picture comes later, README.md). The line is
;;;; 228 colour clocks or 76 CPU cycles in both regions [SPG 3.1, 3.2]; the
;;;; nominal frame is 262 lines on NTSC and 312 on PAL [SPG "Television
;;;; protocol", VCSFACTS region.md].
;;;;
;;;; The virtual clock (a2600-clock-usec): a CPU cycle is 88/105 microseconds
;;;; on NTSC, where the colour clock is exactly 315/88 MHz, and 3000000/3546895
;;;; on PAL, whose colour clock is 4.43361875 MHz x 4/5 [VCSFACTS region.md].
;;;;
;;;; The power-on values no source gives (the RAM's and the registers', the bus
;;;; residue's, the timer's) are choices, named where they are made.

(in-package :sys.a2600)

;;; ---- the region --------------------------------------------------------------------------------

(defconstant +ntsc+ 1)
(defconstant +pal+ 2)
(defconstant +secam+ 3)

(declaim (type u8 *region*))
(defparameter *region* +ntsc+)

;;; ---- the processors and the counters ------------------------------------------------------------

(declaim (type m6502 *cpu*))
(defvar *cpu* (make-m6502))

(declaim (type u64 *cycles* *insns* *frames* *frame-limit* *insn-limit*)
         (type u32 *frame-lines*)
         (type u8 *a2600-stop* *frame-done*))
(defparameter *cycles* 0)             ; CPU cycles since power on: the RIOT's cycles
(defparameter *insns* 0)              ; instructions run (the summary's)
(defparameter *frames* 0)             ; frames completed (the presenter's, the run loop's)
(defparameter *frame-lines* 0)        ; lines since this frame's start (the 400-line guard)
(defparameter *frame-limit* 0)        ; 0: none (machine-run sets it)
(defparameter *insn-limit* 0)
(defparameter *a2600-stop* 0)         ; 1: a limit ended the run
(defparameter *frame-done* 0)         ; 1: the TIA ended a frame (tia.lisp); the run loop clears it

;;; ---- the frame boundary -------------------------------------------------------------------------

(defconstant +frame-line-max+ 400)

(defun frame-end ()
  "a frame ended: the counter, the guard's line count, and FRAME-DONE for the run loop"
  (setq *frames* (wrap 64 (+ *frames* 1)) *frame-lines* 0 *frame-done* 1)
  nil)

(defun a2600-line ()
  "the TIA finished a line: the guard, and a frame at 400 lines with no VSYNC"
  (setq *frame-lines* (wrap 32 (+ *frame-lines* 1)))
  (when (>= *frame-lines* +frame-line-max+)
    (frame-end))
  nil)

;;; ---- the virtual clock --------------------------------------------------------------------------

(defun a2600-clock-usec ()
  "the machine's time in microseconds: a cycle is the region's fraction of one"
  (if (/= *region* +ntsc+) (floor (* *cycles* 3000000) 3546895)
      (floor (* *cycles* 88) 105)))

;;; ---- power on and reset -------------------------------------------------------------------------

(defun a2600-power-on ()
  "the machine as the console's power switch makes it: the chips (each its own
   file), then the CPU in reset, its first step the reset sequence"
  (setq *cycles* 0 *insns* 0 *frames* 0 *frame-lines* 0 *a2600-stop* 0 *frame-done* 0)
  (setq *frame-limit* 0 *insn-limit* 0 *residue* 0)   ; the bus residue's power-on value
  (cart-power-on)
  (riot-power-on)
  (tia-power-on)
  (a2600-reset)
  nil)

(defun a2600-reset ()
  "RESET asserted: the CPU's next step is the reset sequence, which reads its
   vector at $FFFC (the 6507 sees $1FFC, the cartridge's last bytes but three)"
  ;; the exception is 0: none of the 6507's opcodes is one the description refuses
  ;; (src/isa/m6502/state.lisp, its values)
  (setf (m6502-rst *cpu*) 1 (m6502-halt *cpu*) +halt-run+ (m6502-exc *cpu*) 0)
  nil)
