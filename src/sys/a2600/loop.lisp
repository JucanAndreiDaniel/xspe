;;;; loop.lisp - the Atari 2600's run loop: one instruction at a time, a frame at a time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An instruction steps, and the bus cycles it makes move the TIA and the
;;;; RIOT with the CPU (mem.lisp): there is nothing to run ahead of it. A frame
;;;; ends where the TIA says (sched.lisp): at the end of VSYNC, or at 400
;;;; lines with no VSYNC. The console's pads are read once a frame, at the
;;;; frame's start, as the joystick ports are read once a field in practice.
;;;;
;;;; A stopped or deadlocked program makes the watchdog say so (src/run/
;;; machine.lisp); a 6507 that JAMs on an undocumented opcode
;; (src/isa/m6502/undoc.lisp) makes its one cycle at each step and never comes
;; back, for nothing can reset it but the console's power. No step leaves an
;; exception today (no model leaves a 6507 opcode undefined, so nothing
;; refuses one): when one does, M6502-EXC is where the run stops, as the N64's
;; loop does (src/sys/n64/loop.lisp).

(in-package :sys.a2600)

(defun a2600-step (cpu)
  "one instruction: the 6507's step, whose bus cycles move the devices"
  (declare (type m6502 cpu))
  (isa.m6502::mos6507-step cpu)
  (setq *insns* (wrap 64 (+ *insns* 1)))
  nil)

(defun a2600-run ()
  "run the machine until a frame ends or a limit stops it"
  (let ((cpu *cpu*))
    (declare (type m6502 cpu))
    (loop
      (when (or (/= *a2600-stop* 0) (/= *frame-done* 0)) (return))
      (when (and (/= *insn-limit* 0) (>= *insns* *insn-limit*))
        (setq *a2600-stop* 1)
        (return))
      (a2600-step cpu))
    (when (/= *frame-done* 0)
      (setq *frame-done* 0)
      (read-pads)
      (a2600-show))
    (when (and (/= *frame-limit* 0) (>= *frames* *frame-limit*))
      (setq *a2600-stop* 1))
    nil))
