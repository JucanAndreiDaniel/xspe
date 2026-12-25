;;;; exec.lisp - NEC V810 / VUE guest executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.v810)

(defun v810-illegal (cpu insn)
  (declare (type v810 cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (v810) (raise :illegal)))

(define-executor v810-execute v810 :illegal v810-illegal)
(define-decoder v810-decode v810)

(defun v810-fetch (addr)
  "Fetch V810 instruction at ADDR as unified 32-bit word: (w0 << 16) for 16-bit, (w0 << 16) | w1 for 32-bit."
  (declare (type (unsigned-byte 32) addr))
  (let* ((a (logand addr #xFFFFFFFE))
         (w0 (v810-load 16 a)))
    (if (>= (ash w0 -10) #x28)
        (logior (ash w0 16) (v810-load 16 (wrap 32 (+ a 2))))
        (ash w0 16))))

(defun v810-reset-pc (cpu addr)
  "Set PC to ADDR (halfword-aligned), NPC = ADDR, EXC = 0."
  (declare (type v810 cpu) (type (unsigned-byte 32) addr))
  (let ((a (logand addr #xFFFFFFFE)))
    (setf (v810-pc cpu) a
          (v810-npc cpu) a
          (v810-exc cpu) 0
          (v810-trap-vec cpu) 0))
  nil)

(defun v810-interrupt (cpu level)
  "Attempt to deliver external maskable interrupt LEVEL (0..15) per [V810UM] Section 7.2.
Returns 1 if accepted (PC vectors to FFFFFE00h + LEVEL*16), 0 if masked by PSW."
  (declare (type v810 cpu) (type (unsigned-byte 8) level))
  (let* ((lvl (logand level 15))
         (psw (aref (v810-sr cpu) +sr-psw+))
         (imask (ldb (byte 4 16) psw)))
    (declare (type (unsigned-byte 8) lvl imask) (type (unsigned-byte 32) psw))
    (if (or (/= (logand psw (logior +psw-id+ +psw-ep+ +psw-np+)) 0)
            (< lvl imask))
        0
        (let* ((next-imask (if (< lvl 15) (+ lvl 1) 15))
               (new-psw (logior (logand psw (logxor #xFFFFFFFF +psw-imask+))
                                (ash next-imask 16)
                                +psw-ep+
                                +psw-id+))
               (ret-pc (if (= (v810-exc cpu) +exc-halt+) (v810-npc cpu) (v810-pc cpu)))
               (vec (logior #xFFFFFE00 (ash lvl 4))))
          (declare (type (unsigned-byte 8) next-imask) (type (unsigned-byte 32) new-psw ret-pc vec))
          (setf (aref (v810-sr cpu) +sr-eipc+) ret-pc
                (aref (v810-sr cpu) +sr-eipsw+) psw
                (aref (v810-sr cpu) +sr-ecr+) (logior #x0000FE00 (ash lvl 4))
                (aref (v810-sr cpu) +sr-psw+) new-psw
                (v810-pc cpu) vec
                (v810-npc cpu) vec
                (v810-exc cpu) 0)
          1))))

(defun v810-step (cpu)
  (declare (type v810 cpu))
  (with-isa (v810)
    (let* ((pc (logand (insn-pc) #xFFFFFFFE))
           (w0 (v810-load 16 pc))
           (wide (>= (ash w0 -10) #x28))
           (len (if wide 4 2))
           (word (if wide
                     (logior (ash w0 16) (v810-load 16 (wrap 32 (+ pc 2))))
                     (ash w0 16))))
      (step-begin len)
      (v810-execute cpu word)
      (when (= (v810-exc cpu) 0)
        (step-end)))))

(define-isa-run-loop v810-run :state v810 :step v810-step :stop-pc (v810-pc cpu) :mask-stop (logand stop #xFFFFFFFE) :until (/= (v810-exc cpu) 0))
