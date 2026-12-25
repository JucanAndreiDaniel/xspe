;;;; exec.lisp - the CDC 12-bit line as a guest: per model, the executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every DEFC12. For each model M of the build:
;;;;
;;;;   (M-execute cpu insn)  run the 24-bit instruction word INSN
;;;;   (M-decode insn)       its instruction's index in M, or -1
;;;;   (M-length w)          1 or 2: the words of the instruction whose first
;;;;                         word is W
;;;;   (M-step cpu)          one instruction: the words at P and P + 1 in the
;;;;                         relative bank, npc past its words, the body,
;;;;                         P <- npc; nothing when the processor is stopped
;;;;   (M-start cpu p)       run from P
;;;;   (M-run cpu stop max)  steps until P = STOP, a stop, an exception or
;;;;                         MAX steps -> the steps run
;;;;
;;;; An undefined code is a pass on the 160-A ([CDC160ARM] A-2 note 2) and
;;;; the exception :illegal elsewhere (the 160's 01 E outside 02 10 12, a
;;;; Cyber 170 PP's 263x-267x): left in exc with P at the instruction.

(in-package :isa.cdc12)

;; the exception :illegal (state.lisp's DEFEXCEPTIONS: +EXC-ILLEGAL+), set
;; in the state as RAISE does: no model's ISA is in scope here
(defun cdc12-illegal (cpu insn)
  (declare (type cdc12 cpu) (ignore insn))
  (setf (cdc12-exc cpu) +exc-illegal+)
  nil)

(defun cdc12-pass (cpu insn)
  (declare (type cdc12 cpu) (ignore cpu insn))
  nil)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun cdc12-cpu-forms (m)
    (let* ((isa (cdc12-model-isa m))
           (two (loop for i in (isa-insn-list isa)
                      when (= (cdc12-words (insn-name i) m) 2) collect (insn-index i))))
      `((define-executor ,(cdc12-sym isa "EXECUTE") ,isa
          :illegal ,(if (cdc12-model-has m :nop-undef) 'cdc12-pass 'cdc12-illegal))
        (define-decoder ,(cdc12-sym isa "DECODE") ,isa)
        (defun ,(cdc12-sym isa "LENGTH") (w)
          (declare (type (unsigned-byte 32) w))
          ,(if two
               `(case (,(cdc12-sym isa "DECODE") (ash (wrap 12 w) 12)) (,two 2) (t 1))
               `(progn w 1)))
        (defun ,(cdc12-sym isa "START") (cpu p)
          (declare (type cdc12 cpu) (type (unsigned-byte 16) p))
          (setf (cdc12-pc cpu) (wrap 12 p) (cdc12-npc cpu) (wrap 12 p)
                (cdc12-stop cpu) +stop-run+ (cdc12-wait cpu) 0 (cdc12-exc cpu) 0)
          nil)
        (defun ,(cdc12-sym isa "STEP") (cpu)
          (declare (type cdc12 cpu))
          (with-isa (,isa)
            (when (= (cdc12-stop cpu) +stop-run+)
              (setf (cdc12-wait cpu) 0)
              (let* ((w1 (rdw (rel-addr 0)))
                     ;; a block transfer in progress runs its own instruction again
                     (insn (if (= (cdc12-blk cpu) 0)
                               (logior (ash w1 12) (rdw (rel-addr 1)))
                               (cdc12-blkop cpu))))
                (setf (cdc12-blkop cpu) insn)
                (setf (cdc12-npc cpu) (p-plus (insn-pc) (,(cdc12-sym isa "LENGTH") (ash insn -12))))
                (,(cdc12-sym isa "EXECUTE") cpu insn)
                (when (= (cdc12-exc cpu) 0)
                  (step-end)))))
          nil)
        (defun ,(cdc12-sym isa "RUN") (cpu stop max)
          (declare (type cdc12 cpu) (type (unsigned-byte 16) stop) (type (unsigned-byte 32) max))
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (= (cdc12-pc cpu) stop) (/= (cdc12-exc cpu) 0) (/= (cdc12-stop cpu) +stop-run+)
                        (>= n max))
                (return n))
              (,(cdc12-sym isa "STEP") cpu)
              (setq n (+ n 1)))))
        (defun ,(cdc12-sym isa "STEP-SYS") (cpu)
          "System-mode step: advances 160-A buffer channel & delivers interrupts before stepping."
          (declare (type cdc12 cpu))
          (setf (cdc12-sys-mode cpu) 1)
          (when (= (cdc12-stop cpu) +stop-run+)
            ,@(when (eq (cdc12-model-prop m :line) :c160)
                `((cdc12-buf-step cpu)
                  (when (/= (cdc12-deliver-irq cpu) 0)
                    (return-from ,(cdc12-sym isa "STEP-SYS") nil))))
            (,(cdc12-sym isa "STEP") cpu))
          nil)
        (defun ,(cdc12-sym isa "RUN-SYS") (cpu stop max)
          (declare (type cdc12 cpu) (type (unsigned-byte 16) stop) (type (unsigned-byte 32) max))
          (setf (cdc12-sys-mode cpu) 1)
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (= (cdc12-pc cpu) stop) (/= (cdc12-exc cpu) 0) (/= (cdc12-stop cpu) +stop-run+)
                        (>= n max))
                (return n))
              (,(cdc12-sym isa "STEP-SYS") cpu)
              (setq n (+ n 1)))))))))

(defmacro define-cdc12-cpus ()
  `(progn ,@(loop for m in (cdc12-models) append (cdc12-cpu-forms m))))

(define-cdc12-cpus)
