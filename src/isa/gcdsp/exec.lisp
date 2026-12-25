;;;; exec.lisp - the DSP as a guest: executors, decoders, an opcode's length, requests, the step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every DEFGCDSP and DEFGCDSPX. An encoding of the table
;;;; without semantics, and an encoding no opcode has, are refused by name
;;;; (+refused-undescribed+, the word in faddr).
;;;;
;;;; A step: a pending request taken (below), the opcode fetched from IMEM
;;;; at pc, npc set past it, the opcode run, pc moved to npc; then the loop
;;;; hardware: when the loop address stack holds a value, its counter is not
;;;; 0 and the opcode just run ended at $st2, $st3 is decremented and
;;;; execution goes back to $st0 while it is not 0, else the three are
;;;; popped [GCDSPUM] 2.3 ([DOLPHINDSP] DSPIntBranch.cpp, HandleLoop: its
;;;; counter test and "ended at": the word before the next pc).
;;;;
;;;; Requests [GCDSPUM] 3: level n's vector is 2n. The machine requests a
;;;; level with GCDSP-REQUEST; the external interrupt (7) is recorded only
;;;; while EIE is set, the others always, and taken while IE is set. Before
;;;; an opcode the highest pending level allowed is taken: pc pushed on the
;;;; call stack, sr on the data stack, pc <- 2n, its request cleared, and
;;;; EIE (level 7) or IE (the others) cleared ([DOLPHINDSP] DSPCore.cpp,
;;;; CheckExceptions, CheckExternalInterrupt).

(in-package :isa.gcdsp)

;; the table's encodings without semantics: refused (header)
(defmacro define-gcdsp-undescribed ()
  (let ((have (mapcar #'insn-name (isa-insn-list 'gcdsp)))
        (have-x (mapcar #'insn-name (isa-insn-list 'gcdspx))))
    `(progn
       ,@(loop for e in (gcdsp-encodings) unless (member (first e) have)
               collect `(definsn gcdsp ,(first e) ,(second e) (:doc "not described yet: refused")
                          (block gcdsp-sem (refuse +refused-undescribed+ insn) 0)))
       ,@(loop for e in (gcdsp-ext-encodings) unless (member (first e) have-x)
               collect `(definsn gcdspx ,(first e) ,(second e) (:doc "not described yet: refused")
                          (block gcdsp-sem (refuse +refused-undescribed+ insn) 0))))))
(define-gcdsp-undescribed)

(defun gcdsp-illegal (cpu insn)
  (declare (type gcdsp cpu) (type (unsigned-byte 16) insn))
  (with-isa (gcdsp) (block gcdsp-sem (refuse +refused-undescribed+ insn) 0)))

(defun gcdspx-illegal (cpu insn)
  (declare (type gcdsp cpu) (type (unsigned-byte 8) insn))
  (with-isa (gcdspx) (block gcdsp-sem (refuse +refused-undescribed+ insn) 0)))

(define-executor gcdsp-execute gcdsp :illegal gcdsp-illegal)
(define-decoder gcdsp-decode gcdsp)
(define-executor gcdspx-execute gcdspx :illegal gcdspx-illegal)
(define-decoder gcdspx-decode gcdspx)

;; (gcdsp-length w): 2 for an opcode with a second word, else 1
(defmacro define-gcdsp-length ()
  (let ((two (loop for i in (isa-insn-list 'gcdsp)
                   when (fourth (assoc (insn-name i) *gcdsp-encodings*)) collect (insn-index i))))
    `(defun gcdsp-length (w)
       (declare (type (unsigned-byte 16) w))
       (case (gcdsp-decode w) (,two 2) (t 1)))))
(define-gcdsp-length)

(defun gcdsp-request (cpu level)
  "request exception LEVEL (1-7) of the DSP (header)"
  (declare (type gcdsp cpu) (type (unsigned-byte 3) level))
  (with-isa (gcdsp)
    (when (or (/= level 7) (= (reg-field sr eie) 1))
      (setf (gcdsp-ints cpu) (logior (gcdsp-ints cpu) (ash 1 level))))
    nil))

(defun gcdsp-reset (cpu)
  "the DSP's reset: pc at the reset vector 0, the wrapping registers #xFFFF, the stacks empty,
   nothing pending, halted or refused ([DOLPHINDSP] DSPCore.cpp, Reset)"
  (declare (type gcdsp cpu))
  (setf (gcdsp-pc cpu) 0 (gcdsp-npc cpu) 0 (gcdsp-halt cpu) 0 (gcdsp-exc cpu) 0 (gcdsp-refused cpu) 0
        (gcdsp-ints cpu) 0 (gcdsp-faddr cpu) 0)
  (dotimes (k 4) (setf (aref (gcdsp-wr cpu) k) #xFFFF (aref (gcdsp-sn cpu) k) 0 (aref (gcdsp-st cpu) k) 0))
  nil)

;; take the highest pending request allowed (header)
(defun gcdsp-take (cpu)
  (declare (type gcdsp cpu))
  (with-isa (gcdsp)
    (block gcdsp-sem
      (let ((n 7))
        (declare (type (unsigned-byte 8) n))
        (loop while (> n 0)
              do (when (and (/= (logand (gcdsp-ints cpu) (ash 1 n)) 0) (or (= n 7) (= (reg-field sr ie) 1)))
                   (push-stack 0 (gcdsp-pc cpu))
                   (push-stack 1 (reg sr))
                   (setf (gcdsp-pc cpu) (* 2 n)
                         (gcdsp-ints cpu) (logand (gcdsp-ints cpu) (lognot (ash 1 n))))
                   (if (= n 7) (set-reg-field sr eie 0) (set-reg-field sr ie 0))
                   (return-from gcdsp-sem 0))
                 (setq n (- n 1))))
      0)))

;; the loop hardware after an opcode (header)
(defun gcdsp-loop-end (cpu)
  (declare (type gcdsp cpu))
  (with-isa (gcdsp)
    (block gcdsp-sem
      (when (and (> (aref (gcdsp-sn cpu) 2) 0) (/= (aref (gcdsp-st cpu) 3) 0)
                 (= (aref (gcdsp-st cpu) 2) (wrap 16 (- (gcdsp-pc cpu) 1))))
        (let ((c (wrap 16 (- (aref (gcdsp-st cpu) 3) 1))))
          (setf (aref (gcdsp-st cpu) 3) c)
          (if (/= c 0)
              (setf (gcdsp-pc cpu) (aref (gcdsp-st cpu) 0))
              (progn (pop-stack 0) (pop-stack 2) (pop-stack 3)))))
      0)))

(defun gcdsp-step (cpu)
  "one step (header); nothing when halted or refused"
  (declare (type gcdsp cpu))
  (with-isa (gcdsp)
    (block gcdsp-sem
      (when (or (= (gcdsp-halt cpu) 1) (/= (gcdsp-exc cpu) 0)) (return-from gcdsp-sem 0))
      (when (/= (gcdsp-ints cpu) 0) (gcdsp-take cpu) (exit-if-refused))
      (let ((w (gcdsp-imem-read cpu (gcdsp-pc cpu))))
        (when (/= (gcdsp-exc cpu) 0)
          (setf (gcdsp-refused cpu) +refused-unmapped-fetch+)
          (return-from gcdsp-sem 0))
        (step-begin)
        (gcdsp-execute cpu w)
        (when (= (gcdsp-exc cpu) 0)
          (step-end)
          (gcdsp-loop-end cpu)))
      0)))

(define-isa-run-loop gcdsp-run :state gcdsp :step gcdsp-step :while (and (= (gcdsp-halt cpu) 0) (= (gcdsp-exc cpu) 0)))
