;;;; loop.lisp - Xbox 360 reset, exception handling and Xenon run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.x360)

(defun vsync-event ()
  "Periodic 60 Hz display VSync event: advances VBL counter, schedules next VSync and runs frame hook."
  (setq *vbl-count* (+ *vbl-count* 1)
        *frames* (+ *frames* 1)
        *frame-done* 1)
  (sched-in ev-vsync +frame-cycles+)
  (x360-frame)
  nil)

(defun run-event (slot)
  (declare (type u8 slot))
  (case slot
    (t (vsync-event)))
  nil)

(defun x360-reset ()
  "Power-on reset of all six Xenon hardware threads, 512 MiB memory allocators, display, kernel HLE and scheduler."
  (setq *now* 0 *insns* 0 *frames* 0 *x360-stop* 0 *frame-done* 0
        *exit-code* 0 *last-exc* 0 *last-exc-pc* 0)
  (sched-reset)
  (x360-mm-reset)
  (display-reset)
  (krnl-reset)
  (init-xenon-thread *thr0* 0)
  (init-xenon-thread *thr1* 1)
  (init-xenon-thread *thr2* 2)
  (init-xenon-thread *thr3* 3)
  (init-xenon-thread *thr4* 4)
  (init-xenon-thread *thr5* 5)
  (x360-select-thread 0)
  (sched-in ev-vsync +frame-cycles+)
  nil)

(defun x360-handle-exception (cpu)
  "Handle a pending Xenon exception: stop cleanly as fault and record cause and PC."
  (declare (type ppu cpu))
  (let ((exc (ppu-exc cpu))
        (pc (wrap 32 (ppu-pc cpu))))
    (declare (type u8 exc) (type u32 pc))
    (when (/= exc 0)
      (setq *last-exc* exc
            *last-exc-pc* pc
            *x360-stop* 3)
      (setf (ppu-exc cpu) 0)))
  nil)

(declaim (notinline x360-steps))
(defun x360-steps (cpu max)
  "Run up to MAX Xenon instructions at pc -> how many ran (redefined by src/rec/x360.lisp)."
  (declare (type ppu cpu) (type u32 max) (ignore max))
  (ppu-step cpu)
  1)

(defun x360-run ()
  "Run Xenon until a frame ends, *frame-limit*, *insn-limit*, guest exit (*x360-stop*=2) or fault (*x360-stop*=3)."
  (let ((cpi *cpi*))
    (declare (type u32 cpi))
    (run-until-frame-end (*x360-stop* *frame-done* *insns* *insn-limit* *frames* *frame-limit*)
      (let* ((cpu (cur-cpu))
             (ev-left (if (> *next-event* *now*) (floor (- *next-event* *now*) cpi) 1))
             (left (if (> ev-left 0) ev-left 1))
             (budget (if (and (> *insn-limit* 0) (> (+ *insns* left) *insn-limit*))
                         (max 1 (wrap 32 (- *insn-limit* *insns*)))
                         (wrap 32 (min left #xFFFFFFFF))))
             (n (x360-steps cpu budget)))
        (declare (type ppu cpu) (type u64 ev-left left) (type u32 budget n))
        (when (/= (ppu-exc cpu) 0)
          (x360-handle-exception cpu))
        (setq *insns* (+ *insns* n)
              *now* (+ *now* (* n cpi)))
        (when (and (= *x360-stop* 0) (>= *now* *next-event*))
          (run-events)))))
  nil)
