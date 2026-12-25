;;;; exec.lisp - the GBSM83 as a guest: the opcodes made, executors, the step, interrupts, reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A step [PANDOCS] "Interrupts", "halt": a halted CPU wakes when a request
;;;; is pending (GBSM83-IRQ-PENDING), else spends one internal M-cycle; with
;;;; IME set and a request pending, the CPU serves one: IME cleared, two
;;;; internal M-cycles, pc's high byte pushed, then the lowest request of IE
;;;; and IF chosen and acknowledged (GBSM83-IRQ-ACK) and pc set to its vector
;;;; #x40 + 8n, pc's low byte pushed, one more internal M-cycle, 20 cycles.
;;;; The choice comes after the first push: a high byte pushed to IE (#xFFFF)
;;;; that leaves no request cancels the dispatch (pc #x0000, IF as it was),
;;;; one that clears the lowest request lets the next be taken, and a low
;;;; byte pushed to IE is too late to change it (mooneye-test-suite
;;;; acceptance/interrupts/ie_push). Then
;;;; the opcode is fetched at pc on the bus, npc set past it (not when HALT's
;;;; bug is pending: the byte is then read twice), the opcode run, pc moved to
;;;; npc, and EI's delay counted: IME is set after the instruction that follows
;;;; EI ("EI"). A locked CPU (an illegal opcode) spends an internal M-cycle.
;;;;
;;;; The machine (src/sys/gb, gbc) defines bus.lisp's functions again and
;;;; steps with GBSM83-STEP or GBSM83-RUN; gbsm83-cycles counts the T-cycles the
;;;; table gives each instruction (the machine counts its own in the bus
;;;; functions, one M-cycle each).

(in-package :isa.gbsm83)

(define-gbsm83-opcodes)

(defun gbsm83-illegal (cpu insn)
  (declare (type gbsm83 cpu) (type (unsigned-byte 8) insn) (ignore insn))
  (with-isa (gbsm83) (block gbsm83-sem (raise :not-described) 0)))

(define-executor gbsm83-execute gbsm83 :illegal gbsm83-illegal)
(define-executor gbsm83cb-execute gbsm83cb :illegal gbsm83-illegal)
(define-decoder gbsm83-decode gbsm83)

(defun gbsm83-serve (cpu)
  "serve the lowest pending request, chosen between the two bytes pushed (header)"
  (declare (type gbsm83 cpu))
  (with-isa (gbsm83)
    (let ((pc (gbsm83-pc cpu)))
      (setf (gbsm83-ime cpu) 0 (gbsm83-eidelay cpu) 0)
      (gbsm83-bus-idle) (gbsm83-bus-idle)
      (set-reg sp (wrap 16 (- (reg sp) 1))) (set-mem 8 (reg sp) (ash pc -8))
      (let ((p (gbsm83-irq-pending)))
        (if (= p 0)
            (setf (gbsm83-pc cpu) 0)
            (let ((n (if (/= (logand p 1) 0) 0 (if (/= (logand p 2) 0) 1 (if (/= (logand p 4) 0) 2
                                                                        (if (/= (logand p 8) 0) 3 4))))))
              (setf (gbsm83-pc cpu) (+ #x40 (* 8 n)))
              (gbsm83-irq-ack n))))
      (set-reg sp (wrap 16 (- (reg sp) 1))) (set-mem 8 (reg sp) (logand pc #xFF))
      (gbsm83-bus-idle)
      (setf (gbsm83-cycles cpu) (wrap 64 (+ (gbsm83-cycles cpu) 20)))
      nil)))

(defun gbsm83-step (cpu)
  "one instruction, or a request served, or one M-cycle halted (header)"
  (declare (type gbsm83 cpu))
  (with-isa (gbsm83)
    (block gbsm83-sem
      (when (or (= (gbsm83-locked cpu) 1) (/= (gbsm83-exc cpu) 0))
        (gbsm83-bus-idle)
        (setf (gbsm83-cycles cpu) (wrap 64 (+ (gbsm83-cycles cpu) 4)))
        (return-from gbsm83-sem 0))
      (when (= (gbsm83-halt cpu) 1)
        (if (= (gbsm83-irq-pending) 0)
            (progn (gbsm83-bus-idle)
                   (setf (gbsm83-cycles cpu) (wrap 64 (+ (gbsm83-cycles cpu) 4)))
                   (return-from gbsm83-sem 0))
            (setf (gbsm83-halt cpu) 0)))
      (when (and (= (gbsm83-ime cpu) 1) (/= (gbsm83-irq-pending) 0))
        (gbsm83-serve cpu)
        (return-from gbsm83-sem 0))
      (let ((w (mem 8 (gbsm83-pc cpu))))
        (step-begin)
        (when (= (gbsm83-haltbug cpu) 1)
          (setf (gbsm83-npc cpu) (gbsm83-pc cpu) (gbsm83-haltbug cpu) 0))
        (gbsm83-execute cpu w)
        (when (= (gbsm83-exc cpu) 0)
          (step-end)
          (case (gbsm83-eidelay cpu)
            (1 (setf (gbsm83-eidelay cpu) 2))
            (2 (setf (gbsm83-eidelay cpu) 0 (gbsm83-ime cpu) 1)))))
      0)))

(define-isa-run-loop gbsm83-run :state gbsm83 :step gbsm83-step :while (and (= (gbsm83-locked cpu) 0) (= (gbsm83-exc cpu) 0)))

(defun gbsm83-reset (cpu pc)
  "start at PC with nothing pending, halted or locked (the boot ROM sets the registers it sets)"
  (declare (type gbsm83 cpu) (type (unsigned-byte 16) pc))
  (setf (gbsm83-pc cpu) pc (gbsm83-npc cpu) pc (gbsm83-ime cpu) 0 (gbsm83-eidelay cpu) 0 (gbsm83-halt cpu) 0
        (gbsm83-haltbug cpu) 0 (gbsm83-locked cpu) 0 (gbsm83-exc cpu) 0 (gbsm83-refused cpu) 0)
  nil)
