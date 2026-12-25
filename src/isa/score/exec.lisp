;;;; exec.lisp - Sunplus S+core decoders, P-bit stream fetch (16/32/PCE on Score7, 16/32/48 on Score3) and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.score)

(defun score-illegal (cpu insn)
  (declare (ignore insn))
  (score-raise cpu 1))

(define-executor score32-execute score32 :illegal score-illegal)
(define-decoder  score32-decode  score32)

(define-executor score16-execute score16 :illegal score-illegal)
(define-decoder  score16-decode  score16)

(define-executor score48-execute score48 :illegal score-illegal)
(define-decoder  score48-decode  score48)

(defun score-pack32-pbits (insn30)
  "Insert Score7 P-bits (bit 31 = 1, bit 15 = 1) into a 30-bit stripped 32-bit instruction."
  (declare (type (unsigned-byte 32) insn30))
  (logior #x80008000
          (ash (logand insn30 #x3FFF8000) 1)
          (logand insn30 #x7FFF)))

(defun score3-pack32-pbits (insn30)
  "Insert Score3 32-bit P-bits (hi halfword bit 15 = 1, lo halfword bit 15 = 0) into 30-bit payload."
  (declare (type (unsigned-byte 32) insn30))
  (logior #x80000000
          (ash (logand insn30 #x3FFF8000) 1)
          (logand insn30 #x7FFF)))

(defun score-step (cpu)
  "Fetch, decode and execute one Sunplus S+core instruction (or Score7 16+16 PCE parallel pair)."
  (with-isa (score32)
    (let ((pc (score-pc cpu)))
      (setf (score-branch-taken cpu) 0)
      (if (model-has :score3)
          ;; Score3: h0[15]=0 -> 16-bit; h0[15]=1,h1[15]=0 -> 32-bit; h0[15]=1,h1[15]=1,h2[15]=0 -> 48-bit
          (let ((h0 (mem 16 pc)))
            (if (not (logbitp 15 h0))
                (progn
                  (score16-execute cpu (logand h0 #x7FFF))
                  (setf (score-pc cpu)
                        (if (/= (score-branch-taken cpu) 0) (score-npc cpu) (wrap 32 (+ pc 2)))))
                (let ((h1 (mem 16 (wrap 32 (+ pc 2)))))
                  (if (not (logbitp 15 h1))
                      (let ((insn30 (logior (ash (logand h0 #x7FFF) 15) (logand h1 #x7FFF))))
                        (score32-execute cpu insn30)
                        (setf (score-pc cpu)
                              (if (/= (score-branch-taken cpu) 0) (score-npc cpu) (wrap 32 (+ pc 4)))))
                      (let* ((h2 (mem 16 (wrap 32 (+ pc 4))))
                             (insn45 (logior (ash (logand h0 #x7FFF) 30)
                                             (ash (logand h1 #x7FFF) 15)
                                             (logand h2 #x7FFF))))
                        (score48-execute cpu insn45)
                        (setf (score-pc cpu)
                              (if (/= (score-branch-taken cpu) 0) (score-npc cpu) (wrap 32 (+ pc 6)))))))))
          ;; Score7: odd halfword -> 16-bit; aligned word: 80008000 -> 32-bit, 00008000 -> PCE 16||16, else 16-bit
          (if (/= (logand pc 2) 0)
              (let ((h0 (mem 16 pc)))
                (score16-execute cpu (logand h0 #x7FFF))
                (setf (score-pc cpu)
                      (if (/= (score-branch-taken cpu) 0) (score-npc cpu) (wrap 32 (+ pc 2)))))
              (let ((w (mem 32 pc)))
                (cond
                  ((= (logand w #x80008000) #x80008000)
                   (let ((insn30 (logior (logand w #x7FFF) (ash (logand w #x7FFF0000) -1))))
                     (score32-execute cpu insn30)
                     (setf (score-pc cpu)
                           (if (/= (score-branch-taken cpu) 0) (score-npc cpu) (wrap 32 (+ pc 4))))))
                  ((= (logand w #x8000) #x8000)
                   ;; Score7 PCE parallel 16+16 pair: high halfword || low halfword
                   (let ((hi15 (logand (ash w -16) #x7FFF))
                         (lo15 (logand w #x7FFF)))
                     (score-pce-begin cpu)
                     (score16-execute cpu hi15)
                     (score16-execute cpu lo15)
                     (score-pce-commit cpu)
                     (setf (score-pc cpu)
                           (if (/= (score-branch-taken cpu) 0) (score-npc cpu) (wrap 32 (+ pc 4))))))
                  (t
                   (let ((h0 (logand w #xFFFF)))
                     (score16-execute cpu (logand h0 #x7FFF))
                     (setf (score-pc cpu)
                           (if (/= (score-branch-taken cpu) 0) (score-npc cpu) (wrap 32 (+ pc 2))))))))))
      (score-pc cpu))))

(define-isa-run-loop score-run :step score-step :stop-pc (score-pc cpu) :while (and (= (score-exc cpu) 0) (= (score-halted cpu) 0)))
