;;;; loop.lisp - iOS AArch64 EL0 reset, boot, SVC dispatch and frame run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ios)

(defun vsync-event ()
  (setq *frames* (+ *frames* 1)
        *frame-done* 1)
  (ios-frame)
  (sched-in ev-vsync +frame-cycles+)
  nil)

(defun run-event (slot)
  (declare (type u8 slot) (ignore slot))
  (vsync-event)
  nil)

(defun ios-reset ()
  (host-wmem-reserve +aspace-bits+)
  (setq *now* 0 *insns* 0 *frames* 0 *ios-stop* 0 *frame-done* 0 *exit-code* 0)
  (sched-reset)
  (darwin-configure-abi)
  (darwin-reset)
  (loader-reset)
  (let ((cpu *cpu*))
    (declare (type a64 cpu))
    (dotimes (i 32)
      (setf (aref (a64-x cpu) i) 0
            (aref (a64-v cpu) i) 0))
    (setf (a64-nzcv cpu) 0
          (a64-pc cpu) 0
          (a64-npc cpu) 0
          (a64-exc cpu) 0
          (a64-excl-on cpu) 0
          (a64-tpidr cpu) 0
          (a64-tpidrro cpu) 0
          (a64-fpcr cpu) 0
          (a64-fpsr cpu) 0))
  (sched-in ev-vsync +frame-cycles+)
  nil)

(defun ios-boot ()
  "Initialise EL0 stack, Darwin TLS (TPIDRRO_EL0 & x18), return thunk in X30, and entry PC."
  (ios-install-stubs)
  (let ((cpu *cpu*))
    (declare (type a64 cpu))
    (ios-tls-init cpu)
    ;; argc=1, argv=0, envp=0, apple=0 (Darwin crt0/main entry registers)
    (setf (aref (a64-x cpu) 0) 1
          (aref (a64-x cpu) 1) 0
          (aref (a64-x cpu) 2) 0
          (aref (a64-x cpu) 3) 0
          (aref (a64-x cpu) 30) +exit-thunk+
          (aref (a64-x cpu) 31) *ios-sp*
          (a64-pc cpu) *ios-entry*
          (a64-npc cpu) *ios-entry*
          (a64-exc cpu) 0))
  nil)

(defun ios-handle-exc (cpu)
  "Handle AArch64 EL0 exceptions: SVC #0x80 (Darwin/XNU), SVC #0x1000+id (libSystem), else stop."
  (declare (type a64 cpu))
  (let ((exc (a64-exc cpu)))
    (declare (type u8 exc))
    (cond ((= exc 0) nil)
          ((= exc +exc-syscall+)
           (let* ((pc (a64-pc cpu))
                  (insn (ios-r32 pc))
                  (imm (ldb (byte 16 5) insn))
                  (next (wrap 64 (+ pc 4))))
             (declare (type u64 pc next) (type u32 insn imm))
             (setf (a64-exc cpu) 0
                   (a64-pc cpu) next
                   (a64-npc cpu) next)
             (cond
               ((= imm #x80)
                (darwin-syscall cpu))
               ((and (>= imm #x1000) (< imm (+ #x1000 +stub-count+)))
                (libsystem-call cpu (- imm #x1000)))
               (t
                (say 0 "ios: unhandled SVC #0x" (hex imm 4) " at pc 0x" (hex pc 12))
                (setq *ios-stop* 3)))))
          ((= exc +exc-breakpoint+)
           (say 0 "ios: BRK at pc 0x" (hex (a64-pc cpu) 12))
           (setq *ios-stop* 3))
          (t
           (say 0 "ios: illegal instruction 0x" (hex (ios-r32 (a64-pc cpu)) 8)
                " at pc 0x" (hex (a64-pc cpu) 12))
           (setq *ios-stop* 3))))
  nil)

(declaim (notinline ios-steps))
(defun ios-steps (cpu max)
  "Run up to MAX AArch64 EL0 instructions at pc -> how many ran (redefined by src/rec/ios.lisp)."
  (declare (type a64 cpu) (type u32 max) (ignore max))
  (a64-step cpu)
  1)

(defun ios-run-frame ()
  (let ((cpu *cpu*)
        (cpi *cpi*))
    (declare (type a64 cpu) (type u32 cpi))
    (run-until-frame-end (*ios-stop* *frame-done* *insns* *insn-limit* *frames* *frame-limit*)
        (let* ((ev-left (if (> *next-event* *now*) (floor (- *next-event* *now*) cpi) 1))
               (left (if (> ev-left 0) ev-left 1))
               (budget (if (and (> *insn-limit* 0) (> (+ *insns* left) *insn-limit*))
                           (max 1 (wrap 32 (- *insn-limit* *insns*)))
                           (wrap 32 (min left #xFFFFFFFF))))
               (n (ios-steps cpu budget)))
          (declare (type u64 ev-left left) (type u32 budget n))
          (when (> n 1)
            (setq *insns* (+ *insns* (- n 1))
                  *now* (+ *now* (* (- n 1) cpi))))
          (ios-handle-exc cpu)
          (setq *insns* (+ *insns* 1)
                *now* (+ *now* cpi))
          (when (>= *now* *next-event*)
            (run-events)))))
  nil)

(defun ios-run ()
  (run-frames (*ios-stop* *frames* *frame-limit*) (ios-run-frame))
  nil)
