;;;; loop.lisp - Zeebo ARM11 reset, BREW boot, step and 60 Hz frame loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.zeebo)

(defun vblank-event ()
  (when (and (= *frame-presented* 0) (/= *zeebo-stop* 3))
    (setq *frames* (+ *frames* 1) *vblanks* (+ *vblanks* 1))
    (zeebo-present-frame))
  (setq *frame-presented* 0 *frame-done* 1)
  (sched-in ev-vblank +frame-ticks+)
  nil)

(defun run-event (slot)
  (declare (type u8 slot) (ignore slot))
  (vblank-event)
  nil)

(defun zeebo-reset ()
  (setq *now* 0 *insns* 0 *frames* 0 *vblanks* 0 *brew-calls* 0
        *zeebo-stop* 0 *frame-done* 0 *frame-presented* 0 *exit-code* 0
        *unmapped-reads* 0 *unmapped-writes* 0)
  (sched-reset)
  (hw-reset)
  (bus-reset)
  (brew-reset)
  (dotimes (i 16) (setf (aref (arm-r *cpu*) i) 0))
  (setf (arm-pc *cpu*) +code-base+
        (arm-cpsr *cpu*) #x10                ; User mode, ARM state
        (arm-exc *cpu*) 0
        (arm-fpscr *cpu*) #x03C00000)
  (setq *entry-pc* +code-base+ *image-fmt* 0 *image-size* 0)
  (sched-in ev-vblank +frame-ticks+)
  nil)

(defun zeebo-boot ()
  "Install BREW vtables/trampolines and enter the loaded module with R0 = pIShell, R1 = classId."
  (brew-install-tables)
  (dotimes (i 16) (setf (aref (arm-r *cpu*) i) 0))
  (let* ((thumb (if (logbitp 0 *entry-pc*) 1 0))
         (pc (logand *entry-pc* #xFFFFFFFE)))
    (declare (type u8 thumb) (type u32 pc))
    (setf (aref (arm-r *cpu*) 0) +ishell-ptr+
          (aref (arm-r *cpu*) 1) *brew-class-id*
          (aref (arm-r *cpu*) 13) +stack-top+
          (aref (arm-r *cpu*) 14) (emit-trampoline 60 #x15) ; LR -> CloseApplet(0)
          (arm-pc *cpu*) pc
          (arm-cpsr *cpu*) (if (= thumb 1) #x30 #x10)
          (arm-exc *cpu*) 0))
  nil)

(declaim (notinline zeebo-steps))
(defun zeebo-steps (cpu max)
  "Run up to MAX ARM11 instructions at pc -> how many ran (redefined by src/rec/zeebo.lisp)."
  (declare (type arm cpu) (type u64 max) (ignore max))
  (arm-step cpu)
  1)

(defun zeebo-step ()
  "Execute one ARM11 instruction and dispatch any BREW SWI/SVC. Returns 0=ok, 2=exit, 3=fault."
  (when (= *zeebo-stop* 0)
    (setf (arm-exc *cpu*) 0)
    (arm-step *cpu*)
    (setq *insns* (+ *insns* 1) *now* (+ *now* 1))
    (arm-handle-exception *cpu* (:swi brew-svc :vectors nil)
      (say 0 "zeebo: cpu exception " (udec (arm-exc *cpu*)) " at pc=" (hex (arm-pc *cpu*) 8))
      (setq *zeebo-stop* 3)))
  *zeebo-stop*)

(defun zeebo-run-frame ()
  (let ((cpu *cpu*))
    (declare (type arm cpu))
    (run-until-frame-end (*zeebo-stop* *frame-done* *insns* *insn-limit* *frames* *frame-limit*)
        (let* ((ev-left (if (> *next-event* *now*) (- *next-event* *now*) 1))
               (left (if (> ev-left 0) ev-left 1))
               (budget (if (and (> *insn-limit* 0) (> (+ *insns* left) *insn-limit*))
                           (max 1 (- *insn-limit* *insns*))
                           left)))
          (declare (type u64 ev-left left budget))
          (setf (arm-exc cpu) 0)
          (let ((n (zeebo-steps cpu budget)))
            (declare (type u32 n))
            (setq *insns* (+ *insns* n) *now* (+ *now* n))
            (arm-handle-exception cpu (:swi brew-svc :vectors nil)
              (say 0 "zeebo: cpu exception " (udec (arm-exc cpu)) " at pc=" (hex (arm-pc cpu) 8))
              (setq *zeebo-stop* 3))
            (when (and (< *zeebo-stop* 2) (>= *now* *next-event*)) (run-events))))))
  *zeebo-stop*)

(defun zeebo-run ()
  (run-frames (*zeebo-stop* *frames* *frame-limit*) (zeebo-run-frame))
  *zeebo-stop*)
