;;;; loop.lisp - N-Gage reset, Symbian SWI HLE dispatch and ARMv4T run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ngage)

(defun vsync-event ()
  (setq *lcd-vbl* (wrap 32 (+ *lcd-vbl* 1))
        *frames* (+ *frames* 1)
        *frame-done* 1)
  (ngage-frame)
  (sched-in ev-vsync +frame-cycles+)
  nil)

(defun run-event (slot)
  (declare (type u8 slot) (ignore slot))
  (vsync-event)
  nil)

(defun ngage-reset ()
  (setq *now* 0 *insns* 0 *frames* 0 *ngage-stop* 0 *frame-done* 0 *exit-code* 0)
  (sched-reset)
  (bus-reset)
  (hw-reset)
  (symbian-reset)
  (let ((cpu *cpu*))
    (declare (type arm cpu))
    (dotimes (i 16) (setf (aref (arm-r cpu) i) 0))
    (dotimes (i 22) (setf (aref (arm-bank cpu) i) 0))
    (dotimes (i 6) (setf (aref (arm-spsr cpu) i) 0))
    (setf (arm-vbase cpu) 0 (arm-irq-line cpu) 0 (arm-fiq-line cpu) 0
          (arm-halted cpu) 0 (arm-exc cpu) 0)
    (arm-reset cpu))
  (sched-in ev-vsync +frame-cycles+)
  nil)

(defun ngage-boot ()
  "Initialise ARMv4T stack, exit thunk in LR and entry PC (supporting ARM or Thumb bit 0)."
  ;; Exit thunk at +thunk-base+: SWI #0 (UserExit)
  (ng-write32 +thunk-base+ #xEF000000)
  (let ((cpu *cpu*)
        (thumb (logand *ng-entry* 1))
        (pc (logand *ng-entry* #xFFFFFFFE)))
    (declare (type arm cpu) (type u32 thumb pc))
    (setf (arm-cpsr cpu) (logior +mode-sys+ (if (= thumb 1) #x20 0))
          (aref (arm-r cpu) 13) +default-sp+
          (aref (arm-r cpu) 14) +thunk-base+
          (arm-pc cpu) pc
          (arm-npc cpu) pc
          (arm-exc cpu) 0))
  nil)

(declaim (notinline ngage-steps))
(defun ngage-steps (cpu max)
  "Run up to MAX ARMv4T instructions at pc -> how many ran (redefined by src/rec/ngage.lisp)."
  (declare (type arm cpu) (type u64 max) (ignore max))
  (arm-step cpu)
  1)

(defun ngage-run-frame ()
  (let ((cpu *cpu*)
        (cpi *cpi*))
    (declare (type arm cpu) (type u32 cpi))
    (run-until-frame-end (*ngage-stop* *frame-done* *insns* *insn-limit* *frames* *frame-limit*)
        (let* ((ev-left (if (> *next-event* *now*) (floor (- *next-event* *now*) cpi) 1))
               (left (if (> ev-left 0) ev-left 1))
               (budget (if (and (> *insn-limit* 0) (> (+ *insns* left) *insn-limit*))
                           (max 1 (- *insn-limit* *insns*))
                           left))
               (n (ngage-steps cpu budget)))
          (declare (type u64 ev-left left budget) (type u32 n))
          (when (> n 1)
            (setq *insns* (+ *insns* (- n 1))
                  *now* (+ *now* (* (- n 1) cpi))))
          (arm-handle-exception cpu (:swi symbian-swi) (setq *ngage-stop* 3))
          (setq *insns* (+ *insns* 1)
                *now* (+ *now* cpi))
          (when (>= *now* *next-event*)
            (run-events)))))
  nil)

(defun ngage-run ()
  (run-frames (*ngage-stop* *frames* *frame-limit*) (ngage-run-frame))
  nil)
