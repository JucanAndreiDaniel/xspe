;;;; exec.lisp - CDC's 16-bit line as a guest: each model's decoder, executor, step, run and interrupt.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A step runs the instruction at P: the words at P, P + 1 and P + 2 as
;;;; one 48-bit word (ops.lisp). NPC is P + 2 for a storage reference
;;;; instruction with delta 0, else P + 1 (table 3-2); on the Cyber 18 an
;;;; enhanced storage or field reference is two words, three with its
;;;; delta 0, and LRG and SRG two ([CY18HR] table 4-8, 4-12: INSN-LENGTH,
;;;; ops.lisp's CDC16-LENGTH at run time). Jumps and skips change it. After the step EIN's count (IENP) goes down, and the
;;;; interrupt system is active when it reaches 0. An unassigned code (a
;;;; shift of neither A nor Q) is the exception :illegal's place, a pass
;;;; here *(unverified: [C1700RM] does not say)*.
;;;;
;;;; (M-interrupt cpu line): the interrupt of LINE (0-15) taken (4-3):
;;;; "the computer automatically stores the return address in the lower 15
;;;; bits of the storage location reserved for that interrupt state. Bit
;;;; 16 [15] of the storage location is set or cleared to record the
;;;; current state of the OVERFLOW indicator. The OVERFLOW indicator itself
;;;; is then cleared. The computer then deactivates the interrupt system
;;;; and transfers control" to 0101 + 4 * line (table 4-1). The machine
;;;; calls it between steps, when the system is active and M has the line.

(in-package :isa.cdc16)

;; the words of the instruction W1 W2 ..., ENH 1 for the enhanced set
(defmacro insn-length (enh w1 w2)
  `(let ((f (ldb (byte 4 12) ,w1)) (f1 (ldb (byte 4 8) ,w1)) (lo (ldb (byte 8 0) ,w1)))
     (cond ((/= f 0) (if (= lo 0) 2 1))
           ((= ,enh 0) 1)
           ((and (or (= f1 4) (= f1 5)) (/= lo 0)) (if (= (ldb (byte 8 0) ,w2) 0) 3 2))
           ((and (= f1 11) (or (= lo 2) (= lo 3))) 2)
           (t 1))))

(defun cdc16-pass (cpu insn)
  (declare (type cdc16 cpu) (ignore cpu insn))
  nil)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun cdc16-cpu-forms (m)
    (let ((isa (cdc16-model-isa m)))
      `((define-executor ,(cdc16-sym isa "EXECUTE") ,isa :illegal cdc16-pass)
        (define-decoder ,(cdc16-sym isa "DECODE") ,isa)
        (defun ,(cdc16-sym isa "START") (cpu p)
          "run from P"
          (declare (type cdc16 cpu) (type (unsigned-byte 32) p))
          (setf (cdc16-pc cpu) (wrap 15 p) (cdc16-npc cpu) (wrap 15 p)
                (cdc16-stop cpu) +stop-run+ (cdc16-exc cpu) 0)
          nil)
        (defun ,(cdc16-sym isa "STEP") (cpu)
          (declare (type cdc16 cpu))
          (with-isa (,isa)
            (when (= (cdc16-stop cpu) +stop-run+)
              (let* ((p (insn-pc))
                     (w1 (word p))
                     (w2 (word (+ p 1)))
                     (insn (logior (ash (the (unsigned-byte 48) w1) 32)
                                   (ash (the (unsigned-byte 48) w2) 16)
                                   (word (+ p 2)))))
                (declare (type (unsigned-byte 48) insn))
                (setf (cdc16-npc cpu)
                      (wrap 15 (+ p (insn-length ,(if (cdc16-model-prop m :enhanced nil) 1 0) w1 w2))))
                (,(cdc16-sym isa "EXECUTE") cpu insn)
                (when (= (cdc16-exc cpu) 0)
                  (step-end)
                  (when (> (cdc16-ienp cpu) 0)
                    (setf (cdc16-ienp cpu) (- (cdc16-ienp cpu) 1))
                    (when (= (cdc16-ienp cpu) 0) (setf (cdc16-ien cpu) 1)))))))
          nil)
        (defun ,(cdc16-sym isa "INTERRUPT") (cpu line)
          "take the interrupt of LINE: P and the OVERFLOW indicator saved, the system off"
          (declare (type cdc16 cpu) (type (unsigned-byte 32) line))
          (with-isa (,isa)
            (let ((at (+ #x100 (* 4 (logand line 15)))))
              (set-word-raw at (logior (ash (cdc16-ovf cpu) 15) (wrap 15 (cdc16-pc cpu))))
              (setf (cdc16-ovf cpu) 0 (cdc16-ien cpu) 0 (cdc16-ienp cpu) 0
                    (cdc16-pc cpu) (+ at 1) (cdc16-npc cpu) (+ at 1))))
          nil)
        (defun ,(cdc16-sym isa "RUN") (cpu stop max)
          "steps until P is STOP, a stop, a refusal or MAX steps -> the steps"
          (declare (type cdc16 cpu) (type (unsigned-byte 32) stop max))
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (= (cdc16-pc cpu) stop) (/= (cdc16-exc cpu) 0)
                        (/= (cdc16-stop cpu) +stop-run+) (>= n max))
                (return n))
              (,(cdc16-sym isa "STEP") cpu)
              (setq n (+ n 1)))))
        (defun ,(cdc16-sym isa "STEP-SYS") (cpu)
          "System-mode step: polls 16-level IRQ controller, fetches via page MMU, enforces jump-to-protected check."
          (declare (type cdc16 cpu))
          (setf (cdc16-sys-mode cpu) 1)
          (when (= (cdc16-stop cpu) +stop-run+)
            (when (/= (cdc16-poll-irq cpu) 0)
              (return-from ,(cdc16-sym isa "STEP-SYS") nil))
            (with-isa (,isa)
              (let* ((p (insn-pc))
                     (w1 (cdc16-sys-read cpu p))
                     (w2 (cdc16-sys-read cpu (+ p 1)))
                     (insn (logior (ash (the (unsigned-byte 48) w1) 32)
                                   (ash (the (unsigned-byte 48) w2) 16)
                                   (cdc16-sys-read cpu (+ p 2)))))
                (declare (type (unsigned-byte 48) insn))
                (setf (cdc16-npc cpu)
                      (wrap 15 (+ p (insn-length ,(if (cdc16-model-prop m :enhanced nil) 1 0) w1 w2))))
                (,(cdc16-sym isa "EXECUTE") cpu insn)
                (when (= (cdc16-exc cpu) 0)
                  (when (/= (cdc16-check-jump-prot cpu p (cdc16-npc cpu)) 0)
                    (step-end))
                  (when (> (cdc16-ienp cpu) 0)
                    (setf (cdc16-ienp cpu) (- (cdc16-ienp cpu) 1))
                    (when (= (cdc16-ienp cpu) 0) (setf (cdc16-ien cpu) 1))))
                (cdc16-status-word cpu))))
          nil)
        (defun ,(cdc16-sym isa "RUN-SYS") (cpu stop max)
          "System-mode run loop until P is STOP, a stop, a refusal or MAX steps -> steps."
          (declare (type cdc16 cpu) (type (unsigned-byte 32) stop max))
          (setf (cdc16-sys-mode cpu) 1)
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (= (cdc16-pc cpu) stop) (/= (cdc16-exc cpu) 0)
                        (/= (cdc16-stop cpu) +stop-run+) (>= n max))
                (return n))
              (,(cdc16-sym isa "STEP-SYS") cpu)
              (setq n (+ n 1)))))))))

(defmacro define-cdc16-cpus ()
  `(progn ,@(loop for m in (cdc16-models) append (cdc16-cpu-forms m))))

(define-cdc16-cpus)
