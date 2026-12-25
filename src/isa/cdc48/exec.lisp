;;;; exec.lisp - the CDC 48-bit line as a guest: each model's decoder, executor, step and run.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A step runs the instruction at P: the upper (bits 47-24) or the lower
;;;; (23-0) half of the word at P's step. NPC is the next half (the half
;;;; exit from the upper, the full exit from the lower); an instruction's
;;;; exits and jumps change it (state.lisp). An unassigned code cannot
;;;; occur: the 64 codes are the 62 instructions and the two fault stops.

(in-package :isa.cdc48)

(defun cdc48-illegal (cpu insn)
  (declare (type cdc48 cpu) (ignore insn))
  (setf (cdc48-stop cpu) +stop-fault+ (cdc48-npc cpu) (cdc48-pc cpu))
  nil)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun cdc48-cpu-forms (m)
    (let ((isa (cdc48-model-isa m))
          (w24 (member :word24 (cdc48-model-prop m :features nil))))
      (if w24
          `((define-executor ,(cdc48-sym isa "EXECUTE") ,isa :illegal cdc48-illegal)
            (define-decoder ,(cdc48-sym isa "DECODE") ,isa)
            (defun ,(cdc48-sym isa "START") (cpu p)
              "run from 24-bit word address P"
              (declare (type cdc48 cpu) (type (unsigned-byte 32) p))
              (setf (cdc48-pc cpu) (wrap 15 p) (cdc48-npc cpu) (wrap 15 p)
                    (cdc48-stop cpu) +stop-run+ (cdc48-exc cpu) 0)
              nil)
            (defun ,(cdc48-sym isa "STEP") (cpu)
              (declare (type cdc48 cpu))
              (with-isa (,isa)
                (when (= (cdc48-stop cpu) +stop-run+)
                  (let ((insn (pword24 (insn-pc))))
                    (when (= (cdc48-stop cpu) +stop-run+)
                      (setf (cdc48-npc cpu) (wrap 15 (+ (insn-pc) 1)))
                      (,(cdc48-sym isa "EXECUTE") cpu insn)
                      (when (= (cdc48-exc cpu) 0)
                        (step-end))))))
              nil)
            (defun ,(cdc48-sym isa "RUN") (cpu stop max)
              "steps until P is STOP, a stop, a refusal or MAX steps -> the steps"
              (declare (type cdc48 cpu) (type (unsigned-byte 32) stop max))
              (let ((n 0))
                (declare (type (unsigned-byte 32) n))
                (loop
                  (when (or (= (cdc48-pc cpu) stop) (/= (cdc48-exc cpu) 0)
                            (/= (cdc48-stop cpu) +stop-run+) (>= n max))
                    (return n))
                  (,(cdc48-sym isa "STEP") cpu)
                  (setq n (+ n 1)))))
            (defun ,(cdc48-sym isa "STEP-SYS") (cpu)
              "System-mode 24-bit step: DMA channels, interrupt/trap vectors, PIF fetch."
              (declare (type cdc48 cpu))
              (setf (cdc48-sys-mode cpu) 1)
              (when (= (cdc48-stop cpu) +stop-run+)
                (cdc48-sys-chan-step cpu 1)
                (cdc48-sync-fault-irqs cpu)
                (when (/= (cdc48-deliver-irq cpu 1) 0)
                  (return-from ,(cdc48-sym isa "STEP-SYS") nil))
                (,(cdc48-sym isa "STEP") cpu)
                (cdc48-sync-fault-irqs cpu)
                (cdc48-deliver-irq cpu 1))
              nil)
            (defun ,(cdc48-sym isa "RUN-SYS") (cpu stop max)
              (declare (type cdc48 cpu) (type (unsigned-byte 32) stop max))
              (setf (cdc48-sys-mode cpu) 1)
              (let ((n 0))
                (declare (type (unsigned-byte 32) n))
                (loop
                  (when (or (= (cdc48-pc cpu) stop) (/= (cdc48-exc cpu) 0)
                            (/= (cdc48-stop cpu) +stop-run+) (>= n max))
                    (return n))
                  (,(cdc48-sym isa "STEP-SYS") cpu)
                  (setq n (+ n 1))))))
          `((define-executor ,(cdc48-sym isa "EXECUTE") ,isa :illegal cdc48-illegal)
            (define-decoder ,(cdc48-sym isa "DECODE") ,isa)
            (defun ,(cdc48-sym isa "START") (cpu p)
              "run from the upper instruction of step P"
              (declare (type cdc48 cpu) (type (unsigned-byte 32) p))
              (setf (cdc48-pc cpu) (ash (wrap 15 p) 1) (cdc48-npc cpu) (ash (wrap 15 p) 1)
                    (cdc48-stop cpu) +stop-run+ (cdc48-exc cpu) 0)
              nil)
            (defun ,(cdc48-sym isa "STEP") (cpu)
              (declare (type cdc48 cpu))
              (with-isa (,isa)
                (when (= (cdc48-stop cpu) +stop-run+)
                  (let* ((w (pword (p-step)))
                         (insn (if (lower-p) (ldb (byte 24 0) w) (ldb (byte 24 24) w))))
                    (setf (cdc48-npc cpu) (wrap 16 (+ (insn-pc) 1)))
                    (,(cdc48-sym isa "EXECUTE") cpu insn)
                    (when (= (cdc48-exc cpu) 0)
                      (step-end)))))
              nil)
            (defun ,(cdc48-sym isa "RUN") (cpu stop max)
              "steps until P's step is STOP, a stop, a refusal or MAX steps -> the steps"
              (declare (type cdc48 cpu) (type (unsigned-byte 32) stop max))
              (let ((n 0))
                (declare (type (unsigned-byte 32) n))
                (loop
                  (when (or (= (ash (cdc48-pc cpu) -1) stop) (/= (cdc48-exc cpu) 0)
                            (/= (cdc48-stop cpu) +stop-run+) (>= n max))
                    (return n))
                  (,(cdc48-sym isa "STEP") cpu)
                  (setq n (+ n 1)))))
            (defun ,(cdc48-sym isa "STEP-SYS") (cpu)
              "System-mode 48-bit step: DMA channels, interrupt/trap vectors, relocation fetch."
              (declare (type cdc48 cpu))
              (setf (cdc48-sys-mode cpu) 1)
              (when (= (cdc48-stop cpu) +stop-run+)
                (cdc48-sys-chan-step cpu 0)
                (cdc48-sync-fault-irqs cpu)
                (when (/= (cdc48-deliver-irq cpu 0) 0)
                  (return-from ,(cdc48-sym isa "STEP-SYS") nil))
                (with-isa (,isa)
                  (let* ((w (cdc48-sys-read48 cpu (p-step) 1))
                         (insn (if (lower-p) (ldb (byte 24 0) w) (ldb (byte 24 24) w))))
                    (when (= (cdc48-stop cpu) +stop-run+)
                      (setf (cdc48-npc cpu) (wrap 16 (+ (insn-pc) 1)))
                      (,(cdc48-sym isa "EXECUTE") cpu insn)
                      (when (= (cdc48-exc cpu) 0)
                        (step-end)))))
                (cdc48-sync-fault-irqs cpu)
                (cdc48-deliver-irq cpu 0))
              nil)
            (defun ,(cdc48-sym isa "RUN-SYS") (cpu stop max)
              (declare (type cdc48 cpu) (type (unsigned-byte 32) stop max))
              (setf (cdc48-sys-mode cpu) 1)
              (let ((n 0))
                (declare (type (unsigned-byte 32) n))
                (loop
                  (when (or (= (ash (cdc48-pc cpu) -1) stop) (/= (cdc48-exc cpu) 0)
                            (/= (cdc48-stop cpu) +stop-run+) (>= n max))
                    (return n))
                  (,(cdc48-sym isa "STEP-SYS") cpu)
                  (setq n (+ n 1))))))))))

(defmacro define-cdc48-cpus ()
  `(progn ,@(loop for m in (cdc48-models) append (cdc48-cpu-forms m))))

(define-cdc48-cpus)

(defun cdc48-init-cpu (cpu keys)
  "clear A, Q, B0..B7, fault, refused and clock registers and set console KEYS"
  (declare (type cdc48 cpu) (type (unsigned-byte 8) keys))
  (setf (aref (cdc48-r cpu) 0) 0
        (aref (cdc48-r cpu) 1) 0)
  (dotimes (i 8) (setf (aref (cdc48-b cpu) i) 0))
  (setf (cdc48-fault cpu) 0
        (cdc48-keys cpu) keys
        (cdc48-refused cpu) 0
        (cdc48-clock cpu) 0)
  nil)
