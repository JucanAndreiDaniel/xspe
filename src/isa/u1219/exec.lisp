;;;; exec.lisp - the UNIVAC 1219 as a guest: per model the executor, the decoder, the time of an instruction, the step and the run.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; For each model M (the one model is u1219, so the names are U1219-...):
;;;;
;;;;   (M-execute cpu insn)  run the 18-bit word INSN
;;;;   (M-decode insn)       its instruction's index in M, or -1
;;;;   (M-insn-us insn)      its execution time in microseconds ([PX3943]
;;;;                         Tables 1.2-2 to 1.2-15, ops.lisp; SF adds the
;;;;                         time of its shifts itself, sem.lisp)
;;;;   (M-step cpu)          one step: an interrupt's entrance instruction,
;;;;                         or a wait, or the instruction at P (below);
;;;;                         then the I/O section (io.lisp). Nothing when the
;;;;                         computer is stopped or an exception waits.
;;;;   (M-run cpu max)       steps until a STOP stops the computer, an
;;;;                         exception, or MAX steps -> the steps run
;;;;   (M-start cpu p)       P = p, the computer running, no exception
;;;;   (M-set-keys cpu stop skip)  the console's stop keys and skip keys
;;;;                         (bits 4-0 each)
;;;;
;;;; An instruction: the word at P, npc = P + 1, the body, the time to us,
;;;; the comparison designator cleared unless the instruction is a compare
;;;; (02, 03, 06, 07) or a jump 60 to 67 ([PX3943] 1.2-4d.4c), P <- npc.
;;;;
;;;; The time is the oracle's count ([U1219-SE] emulator.rs: the time of
;;;; each instruction run, from instruction.rs microseconds()), with
;;;; [PX3943]'s times where the two differ (README.md, "The time").
;;;;
;;;; THE INTERRUPTS ([PX3943] 1.6b and 1.6c.3, 1.6e.1; [PX5010] "Interrupts
;;;; and Assigned Interrupt Addresses", "Input/Output Priority"). Before each
;;;; instruction the interrupt scan takes the first interrupt that waits, in
;;;; this order, unless the interrupt lockout is set or the comparison
;;;; designator is set ("no interrupt will be honored while the designator
;;;; is set"):
;;;;
;;;;   the fault (an illegal code)          entrance 0, or 0500 with AUTO RECOVERY
;;;;   the intercomputer time-out           011
;;;;   the RTC monitor                      012
;;;;   the RTC overflow                     013
;;;;   the synchronizing interrupt          016
;;;;   a channel's external interrupt       0100 + 2k (0300 + 2(k - 8)); not with
;;;;                                        the external interrupt lockout set
;;;;   a channel's output monitor           0140 + 2k (0340 + 2(k - 8))
;;;;   a channel's input monitor            0160 + 2k (0360 + 2(k - 8))
;;;;
;;;; the channels' in the order of the kinds, the highest channel first
;;;; *(unverified: [PX5010] says "channel dependent ... highest channel
;;;; number order" for the three)*. [PX5010] puts the synchronizing interrupt
;;;; before the RTC overflow; this model follows [PX3943] (README.md).
;;;;
;;;; Taking it sets the interrupt lockout and runs the instruction of the
;;;; entrance register with P unchanged: the next instruction is the
;;;; program's, unless the entrance instruction jumps (an RJP or IRJP then
;;;; stores P, not P + 1: NEXT-P, ops.lisp). [PX5010]: "To ignore the
;;;; interrupt, a Remove Interrupt Lockout instruction is used, and the
;;;; program will continue ... since the P-register is not affected by the
;;;; interrupt itself." The step counts the entrance instruction's time and
;;;; nothing for the interrupt sequence *(unverified: neither manual gives
;;;; its time)*.
;;;;
;;;; An illegal code ([PX3943] Table 1.2-15: 00, 01, 77, 50:00, 50:77;
;;;; [PX5010]'s "Not Used" codes, here 50:04-10, 50:64-71, 50:74-76 too)
;;;; takes 2 microseconds and requests the fault interrupt; P goes on
;;;; *(unverified: the P that the fault's RJP stores)*. With the interrupt
;;;; lockout set the fault waits for RIL, as every interrupt does.
;;;;
;;;; WTFI: no instruction runs until an interrupt is taken; each step of the
;;;; wait is 2 microseconds (a memory cycle) of the clock *(model-choice)*.

(in-package :isa.u1219)

(defun u1219-illegal (cpu insn)
  (declare (type u1219 cpu) (ignore insn))
  (when (/= (u1219-sys-mode cpu) 0)
    (setf (u1219-fault-cause cpu) +fault-illegal+
          (u1219-fault-addr cpu) (u1219-pc cpu))
    (when (/= (u1219-exec-mode cpu) 0)
      (setf (u1219-worker-pc cpu) (u1219-pc cpu)
            (u1219-saved-mode cpu) 1
            (u1219-exec-mode cpu) 0)))
  (setf (u1219-intp cpu) (logior (u1219-intp cpu) +int-fault+))
  nil)

(defun u1219-high-bit (m)
  "the highest set bit of M below 16, or 16"
  (declare (type (unsigned-byte 32) m))
  (let ((r 16))
    (declare (type (unsigned-byte 32) r))
    (loop for k of-type (unsigned-byte 32) from 15 downto 0
          do (when (= (bit-at m k) 1) (setq r k) (return)))
    r))

(defun u1219-int-take (cpu)
  "the interrupt scan: the entrance address of the interrupt taken (its request cleared, the interrupt lockout
   set), or +io-none+"
  (declare (type u1219 cpu))
  (let ((d (u1219-des cpu)) (s (u1219-intp cpu)) (e +io-none+))
    (declare (type (unsigned-byte 32) d s e))
    (unless (or (/= (logand d +des-il+) 0) (/= (logand d +des-cmp+) 0))
      (cond ((/= (logand s +int-prot+) 0)
             ;; Protection / privilege fault takes highest priority -> Fault entrance
             (setf (u1219-intp cpu) (logand s (lognot +int-prot+))
                   e (if (= (u1219-autorec cpu) 1) #o500 0)))
            ((/= s 0)
             ;; the lowest bit waiting: the first in the order
             (let ((b 1))
               (declare (type (unsigned-byte 32) b))
               (loop while (= (logand s b) 0) do (setq b (ash b 1)))
               (setf (u1219-intp cpu) (logand s (lognot b))
                     e (case b
                         (1 (if (= (u1219-autorec cpu) 1) #o500 0))
                         (2 #o11) (4 #o12) (8 #o13) (t #o16)))))
            ((and (/= (u1219-eip cpu) 0) (= (logand d +des-xl+) 0))
             (let ((k (u1219-high-bit (u1219-eip cpu))))
               (setf (u1219-eip cpu) (logand (u1219-eip cpu) (lognot (ash 1 k))) e (u1219-ei-entry k))))
            ((/= (u1219-omp cpu) 0)
             (let ((k (u1219-high-bit (u1219-omp cpu))))
               (setf (u1219-omp cpu) (logand (u1219-omp cpu) (lognot (ash 1 k))) e (u1219-om-entry k))))
            ((/= (u1219-imp cpu) 0)
             (let ((k (u1219-high-bit (u1219-imp cpu))))
               (setf (u1219-imp cpu) (logand (u1219-imp cpu) (lognot (ash 1 k))) e (u1219-im-entry k)))))
      (unless (= e +io-none+)
        (when (and (/= (u1219-sys-mode cpu) 0) (/= (u1219-exec-mode cpu) 0))
          (setf (u1219-saved-mode cpu) (u1219-exec-mode cpu)
                (u1219-worker-pc cpu) (u1219-pc cpu)
                (u1219-exec-mode cpu) 0))
        (setf (u1219-des cpu) (logior (u1219-des cpu) +des-il+) (u1219-wait cpu) 0)))
    e))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun u1219-time-cases (isa)
    "the CASE clauses of ISA's time: ((indices) time) for each time, the shifts (:shift) apart"
    (let ((groups nil))
      (dolist (i (isa-insn-list isa))
        (let* ((tm (u1219-time-of (insn-name i))) (key (if (eq tm :sf) 4 tm)) (g (assoc key groups)))
          (if g (push (insn-index i) (cdr g)) (push (list key (insn-index i)) groups))))
      (loop for (tm . idx) in groups
            collect `(,(reverse idx) ,(if (eq tm :shift) '(if (= k 0) 2 (+ 4 (* 2 (floor k 4)))) tm)))))

  (defun u1219-cpu-forms (m)
    (let ((isa (u1219-model-isa m)))
      `((define-executor ,(u1219-sym isa "EXECUTE") ,isa :illegal u1219-illegal)
        (define-decoder ,(u1219-sym isa "DECODE") ,isa)
        (defun ,(u1219-sym isa "INSN-US") (insn)
          "the execution time of INSN in microseconds; 2 for an illegal code"
          (declare (type (unsigned-byte 32) insn))
          (let ((k (wrap 6 insn)))
            (declare (type (unsigned-byte 32) k) (ignorable k))
            (the (unsigned-byte 32)
                 (case (,(u1219-sym isa "DECODE") insn)
                   ,@(u1219-time-cases isa)
                   (t 2)))))
        (defun ,(u1219-sym isa "STEP") (cpu)
          (declare (type u1219 cpu))
          (with-isa (,isa)
            (when (and (= (u1219-stop cpu) +stop-run+) (= (u1219-exc cpu) 0))
              (let* ((p (u1219-pc cpu)) (e (u1219-int-take cpu))
                     ;; the instruction's address and the P after it: an entrance register's with P kept
                     (at (if (/= e +io-none+) e p)) (np (if (/= e +io-none+) p (wrap 16 (+ p 1)))))
                (declare (type (unsigned-byte 32) p e at np))
                (if (and (= e +io-none+) (= (u1219-wait cpu) 1))
                    (setf (u1219-us cpu) (+ (u1219-us cpu) 2))
                    (let* ((insn (if (and (/= (u1219-sys-mode cpu) 0) (= e +io-none+))
                                     (u1219-sys-read cpu at)
                                     (u1219-word cpu at)))
                           (f (bit-field insn 12 6)))
                      (declare (type (unsigned-byte 32) insn f))
                      (if (and (/= (u1219-sys-mode cpu) 0) (/= (logand (u1219-intp cpu) +int-prot+) 0))
                          ;; Instruction fetch faulted in Worker mode: leave P intact for Executive handler
                          (setf (u1219-us cpu) (+ (u1219-us cpu) 2))
                          (progn
                            (setf (u1219-pc cpu) at (u1219-npc cpu) np)
                            (,(u1219-sym isa "EXECUTE") cpu insn)
                            (if (= (u1219-exc cpu) 0)
                                (progn
                                  ;; a compare (02, 03, 06, 07) and the jumps 60 to 67 keep the comparison designator
                                  (unless (or (and (< f 8) (= (bit-at f 1) 1)) (= (ash f -3) 6))
                                    (set-reg-fields des cmp 0 eq 0 lt 0))
                                  (setf (u1219-us cpu) (+ (u1219-us cpu) (,(u1219-sym isa "INSN-US") insn)))
                                  (unless (and (/= (u1219-sys-mode cpu) 0)
                                               (/= (logand (u1219-intp cpu) +int-prot+) 0))
                                    (step-end)))
                                (setf (u1219-pc cpu) p))))))
                (when (= (u1219-exc cpu) 0)
                  (u1219-io-service cpu)))))
          nil)
        (defun ,(u1219-sym isa "RUN") (cpu max)
          (declare (type u1219 cpu) (type (unsigned-byte 32) max))
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (/= (u1219-stop cpu) +stop-run+) (/= (u1219-exc cpu) 0) (>= n max))
                (return n))
              (,(u1219-sym isa "STEP") cpu)
              (setq n (+ n 1)))))
        (defun ,(u1219-sym isa "START") (cpu p)
          (declare (type u1219 cpu) (type (unsigned-byte 32) p))
          (setf (u1219-pc cpu) (wrap 16 p) (u1219-npc cpu) (wrap 16 p)
                (u1219-stop cpu) +stop-run+ (u1219-stopped cpu) 0 (u1219-exc cpu) 0 (u1219-wait cpu) 0)
          nil)
        (defun ,(u1219-sym isa "SET-KEYS") (cpu stop skip)
          (declare (type u1219 cpu) (type (unsigned-byte 32) stop skip))
          (setf (u1219-stopkeys cpu) (wrap 5 stop) (u1219-skipkeys cpu) (wrap 5 skip))
          nil)))))

(defmacro define-u1219-cpus ()
  `(progn ,@(loop for m in (u1219-models) append (u1219-cpu-forms m))))

(define-u1219-cpus)
