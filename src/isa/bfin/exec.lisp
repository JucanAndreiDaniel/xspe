;;;; exec.lisp - Blackfin guest executors, decoders, 16/32/64-bit step with hardware loops, and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Instruction length & multi-issue dispatch ([BINUTILS] opcodes/bfin-dis.c):
;;;;   - Fetch 16-bit iw0 at PC (little-endian).
;;;;   - 32-bit iff (iw0 & #xC000) == #xC000 and (iw0 & #xFE00) != #xF800;
;;;;     assemble 32-bit word (iw0 << 16) | iw1 where iw1 is at PC + 2.
;;;;   - 64-bit multi-issue packet iff 32-bit DSP instruction has bit 11 (M=#x0800) set
;;;;     and (iw0 & #xE800) != #xE800 (not Linkage): execute dsp32 at PC, then
;;;;     16-bit slot 1 at PC + 4, then 16-bit slot 2 at PC + 6 (length 8 bytes).
;;;;   - Zero-overhead hardware loops: if no exception was raised and the instruction
;;;;     did not branch (npc == fallthrough), check loop 1 (inner) then loop 0 (outer):
;;;;     when PC == LB_k and LC_k > 0, decrement LC_k and if new LC_k > 0 jump to LT_k.

(in-package :isa.bfin)

(defun bfin16-illegal (cpu insn)
  (declare (type bfin cpu) (type (unsigned-byte 16) insn) (ignore insn))
  (with-isa (bfin16) (raise :illegal)))

(defun bfin32-illegal (cpu insn)
  (declare (type bfin cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (bfin32) (raise :illegal)))

(define-executor bfin16-execute bfin16 :illegal bfin16-illegal)
(define-executor bfin32-execute bfin32 :illegal bfin32-illegal)
(define-decoder bfin16-decode bfin16)
(define-decoder bfin32-decode bfin32)

(defun bfin-fetch16 (addr)
  (declare (type (unsigned-byte 32) addr))
  (with-isa (bfin16) (mem 16 addr)))

(defun bfin-32bit-p (iw0)
  (declare (type (unsigned-byte 16) iw0))
  (and (= (logand iw0 #xC000) #xC000)
       (/= (logand iw0 #xFE00) #xF800)))

(defun bfin-multi-issue-p (iw0)
  (declare (type (unsigned-byte 16) iw0))
  (and (= (logand iw0 #xC000) #xC000)
       (/= (logand iw0 #x0800) 0)
       (/= (logand iw0 #xE800) #xE800)
       (/= (logand iw0 #xFE00) #xF800)))

(defun bfin-step (cpu)
  "Execute one 16-bit, 32-bit or 64-bit multi-issue Blackfin instruction packet."
  (declare (type bfin cpu))
  (with-isa (bfin16)
    (let* ((pc (bfin-pc cpu))
           (iw0 (bfin-fetch16 pc))
           (fallthrough (wrap 32 (+ pc 2))))
      (if (bfin-32bit-p iw0)
          (let* ((iw1 (bfin-fetch16 (wrap 32 (+ pc 2))))
                 (w32 (logior (ash (the (unsigned-byte 32) iw0) 16) iw1)))
            (if (bfin-multi-issue-p iw0)
                (let ((slot1 (bfin-fetch16 (wrap 32 (+ pc 4))))
                      (slot2 (bfin-fetch16 (wrap 32 (+ pc 6)))))
                  (setq fallthrough (wrap 32 (+ pc 8)))
                  (step-begin 8)
                  (bfin32-execute cpu w32)
                  (when (= (bfin-exc cpu) 0) (bfin16-execute cpu slot1))
                  (when (= (bfin-exc cpu) 0) (bfin16-execute cpu slot2)))
                (progn
                  (setq fallthrough (wrap 32 (+ pc 4)))
                  (step-begin 4)
                  (bfin32-execute cpu w32))))
          (progn
            (step-begin 2)
            (bfin16-execute cpu iw0)))
      (when (= (bfin-exc cpu) 0)
        ;; Advance 64-bit cycle counter
        (let ((c (wrap 32 (+ (bfin-cycles cpu) 1))))
          (setf (bfin-cycles cpu) c)
          (when (= c 0)
            (setf (bfin-cycles2 cpu) (wrap 32 (+ (bfin-cycles2 cpu) 1)))))
        ;; Zero-overhead hardware loop check (inner loop 1 has priority over loop 0)
        (when (= (bfin-npc cpu) fallthrough)
          (cond
            ((and (= pc (bfin-lb1 cpu)) (> (bfin-lc1 cpu) 0))
             (let ((nxt (- (bfin-lc1 cpu) 1)))
               (setf (bfin-lc1 cpu) nxt)
               (when (> nxt 0)
                 (setf (bfin-npc cpu) (bfin-lt1 cpu)))))
            ((and (= pc (bfin-lb0 cpu)) (> (bfin-lc0 cpu) 0))
             (let ((nxt (- (bfin-lc0 cpu) 1)))
               (setf (bfin-lc0 cpu) nxt)
               (when (> nxt 0)
                 (setf (bfin-npc cpu) (bfin-lt0 cpu)))))))
        (step-end)))))

(define-isa-run-loop bfin-run :state bfin :step bfin-step :stop-pc (bfin-pc cpu) :until (/= (bfin-exc cpu) 0))
