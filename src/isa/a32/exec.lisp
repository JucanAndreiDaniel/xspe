;;;; exec.lisp - AArch32 as a guest: the executors, the decoders, the step with its IT block, and the run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.a32)

(defun arm-illegal (cpu insn)
  (declare (type arm cpu) (ignore insn))
  (with-isa (a32) (raise :illegal)))

(define-executor a32-execute a32 :illegal arm-illegal)
(define-executor t32-execute t32 :illegal arm-illegal)
(define-executor t16-execute t16 :illegal arm-illegal)
(define-decoder a32-decode a32)
(define-decoder t32-decode t32)
(define-decoder t16-decode t16)

;; One instruction of the set CPSR.T selects (Arm ARM E1.2). A32: the word
;; at the pc, which must be word-aligned (a BX to an A32 address with bit 1
;; set leaves one that is not: the fetch raises :alignment, the PC
;; alignment fault). Thumb: a first halfword whose bits 15-11 are 11101,
;; 11110 or 11111 starts a 32-bit instruction (Arm ARM F3.1), the second
;; halfword its low bits. After a Thumb instruction that ran in an IT block
;; (ITSTATE<3:0> not 0 before it), the step advances ITSTATE
;; (AArch32_ITAdvance): IT itself runs outside one, so the ITSTATE it
;; writes is kept for the next instruction; an instruction that raises
;; leaves it, as the rest of the state.
(defun arm-step (cpu)
  (declare (type arm cpu))
  (with-isa (a32)
    (let ((pc (arm-pc cpu)))
      (if (= (reg-field cpsr thumb) 0)
          (if (/= (logand pc 3) 0)
              (raise :alignment)
              (let ((insn (mem 32 pc)))
                (step-begin 4)
                (a32-execute cpu insn)
                (when (= (arm-exc cpu) 0) (step-end))))
          (let* ((hw (mem 16 pc)) (it (itstate)) (in-block (/= (logand it 15) 0)))
            (if (>= (ash hw -11) #b11101)
                (let ((insn (logior (ash hw 16) (mem 16 (wrap 32 (+ pc 2))))))
                  (step-begin 4)
                  (t32-execute cpu insn))
                (progn
                  (step-begin 2)
                  (t16-execute cpu hw)))
            (when (= (arm-exc cpu) 0)
              (when in-block
                (set-itstate (if (= (logand it 7) 0) 0 (logior (logand it #xE0) (logand (ash it 1) 31)))))
              (step-end)))))))

;; step until pc = STOP, an exception, or MAX steps; -> the steps run
(defun arm-run (cpu stop max)
  (declare (type arm cpu) (type (unsigned-byte 32) stop) (type (unsigned-byte 32) max))
  (let ((n 0))
    (declare (type (unsigned-byte 32) n))
    (loop
      (when (or (= (arm-pc cpu) stop) (/= (arm-exc cpu) 0) (>= n max)) (return n))
      (arm-step cpu)
      (setq n (+ n 1)))))
