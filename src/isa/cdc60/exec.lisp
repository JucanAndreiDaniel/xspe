;;;; exec.lisp - the CDC 60-bit CP as a guest: per model the executor, decoder, step and run loop; the exchange jump.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; For each model M:
;;;;
;;;;   (M-execute cpu insn)  run the 30-bit instruction INSN
;;;;   (M-decode insn)       its index in M, or -1
;;;;   (M-length p)          1 or 2: the parcels of the instruction whose
;;;;                         upper 15 bits are P
;;;;   (M-step cpu)          one instruction: the word at P (RNI: an address
;;;;                         out of range is an error exit), the parcel, npc
;;;;                         past it, the body; nothing when the CP is
;;;;                         stopped
;;;;   (M-start cpu p)       run from word P, parcel 0
;;;;   (M-run cpu stop max)  steps until P's word is STOP, a stop, an
;;;;                         exception or MAX steps -> the steps run
;;;;
;;;; An instruction the model does not have is an error exit ([C170HR]
;;;; table 5-7: "illegal instruction"; a 30-bit instruction in the lowest
;;;; parcel too, [DTCYBER] cpuStep).
;;;;
;;;; (cdc60-exchange cpu a toggle): the exchange jump ([C170HR] 4-9,
;;;; figure 4-? "exchange package"): the 16 words at absolute A are loaded
;;;; and the old state stored there; TOGGLE 1 flips the monitor flag (CEJ,
;;;; MXN). Word 0: P (bits 53-36), A0; 1: RA, A1, B1; 2: FL, A2, B2; 3: EM,
;;;; A3, B3; 4: RAE, A4, B4; 5: FLE, A5, B5; 6: MA, A6, B6; 7: spare, A7,
;;;; B7; 10-17: X0-X7. RA and FL are 21 bits at 36 on every model here, EM
;;;; 24, RAE 21, FLE 24 ([DTCYBER] cpuExchangeJump; the expanded addresses of
;;;; the 800 series are not described). -> 1, or 0 when the package is past
;;;; central memory (nothing done).

(in-package :isa.cdc60)

(defun cdc60-exchange (cpu a toggle)
  (declare (type cdc60 cpu) (type (unsigned-byte 32) a) (type (unsigned-byte 8) toggle))
  (let ((a (wrap 18 a)))
    (if (>= (+ a #o20) (cdc60-cmwords cpu))
        (the (unsigned-byte 8) 0)
        (let ((xs (cdc60-x cpu)) (as (cdc60-a cpu)) (bs (cdc60-b cpu)))
          (flet ((rd (k) (wrap 60 (mem-read 64 (* 8 (+ a k)) :be)))
                 (wr (k v) (mem-write 64 (* 8 (+ a k)) (wrap 60 v) :be)))
            (let ((w0 (rd 0)) (w1 (rd 1)) (w2 (rd 2)) (w3 (rd 3))
                  (w4 (rd 4)) (w5 (rd 5)) (w6 (rd 6)) (w7 (rd 7)))
              (declare (type (unsigned-byte 64) w0 w1 w2 w3 w4 w5 w6 w7))
              ;; the old state out
              (wr 0 (logior (ash (wrap 18 (ash (cdc60-pc cpu) -2)) 36) (ash (aref as 0) 18)))
              (wr 1 (logior (ash (cdc60-ra cpu) 36) (ash (aref as 1) 18) (aref bs 1)))
              (wr 2 (logior (ash (cdc60-fl cpu) 36) (ash (aref as 2) 18) (aref bs 2)))
              (wr 3 (logior (ash (cdc60-em cpu) 36) (ash (aref as 3) 18) (aref bs 3)))
              (wr 4 (logior (ash (cdc60-rae cpu) 36) (ash (aref as 4) 18) (aref bs 4)))
              (wr 5 (logior (ash (cdc60-fle cpu) 36) (ash (aref as 5) 18) (aref bs 5)))
              (wr 6 (logior (ash (cdc60-ma cpu) 36) (ash (aref as 6) 18) (aref bs 6)))
              (wr 7 (logior (ash (cdc60-spare cpu) 36) (ash (aref as 7) 18) (aref bs 7)))
              (dotimes (k 8)
                (let ((v (rd (+ 8 k))))
                  (wr (+ 8 k) (aref xs k))
                  (setf (aref xs k) v)))
              ;; the new state in
              (setf (cdc60-pc cpu) (ash (ldb (byte 18 36) w0) 2)
                    (cdc60-npc cpu) (ash (ldb (byte 18 36) w0) 2)
                    (aref as 0) (ldb (byte 18 18) w0) (aref bs 0) 0
                    (cdc60-ra cpu) (ldb (byte 21 36) w1) (aref as 1) (ldb (byte 18 18) w1) (aref bs 1) (ldb (byte 18 0) w1)
                    (cdc60-fl cpu) (ldb (byte 21 36) w2) (aref as 2) (ldb (byte 18 18) w2) (aref bs 2) (ldb (byte 18 0) w2)
                    (cdc60-em cpu) (ldb (byte 24 36) w3) (aref as 3) (ldb (byte 18 18) w3) (aref bs 3) (ldb (byte 18 0) w3)
                    (cdc60-rae cpu) (ldb (byte 21 36) w4) (aref as 4) (ldb (byte 18 18) w4) (aref bs 4) (ldb (byte 18 0) w4)
                    (cdc60-fle cpu) (ldb (byte 24 36) w5) (aref as 5) (ldb (byte 18 18) w5) (aref bs 5) (ldb (byte 18 0) w5)
                    (cdc60-ma cpu) (ldb (byte 18 36) w6) (aref as 6) (ldb (byte 18 18) w6) (aref bs 6) (ldb (byte 18 0) w6)
                    (cdc60-spare cpu) (ldb (byte 24 36) w7) (aref as 7) (ldb (byte 18 18) w7) (aref bs 7) (ldb (byte 18 0) w7)
                    (cdc60-exitc cpu) 0
                    (cdc60-stop cpu) +stop-run+)
              (when (= toggle 1) (setf (cdc60-mf cpu) (- 1 (cdc60-mf cpu))))
              (the (unsigned-byte 8) 1)))))))

(defun cdc60-illegal (cpu insn)
  (declare (type cdc60 cpu) (ignore insn))
  ;; an error exit, as ERROR-EXIT (state.lisp) with no model in scope: P's word is pc's
  (let ((next-p (wrap 18 (+ (ash (cdc60-pc cpu) -2) 1))))
    (when (< (cdc60-ra cpu) (cdc60-cmwords cpu))
      (mem-write 64 (* 8 (cdc60-ra cpu))
                 (logior (ash (cdc60-exitc cpu) 48) (ash next-p 30)) :be))
    (setf (cdc60-err-pc cpu) (ash next-p 2)
          (cdc60-stop cpu) +stop-error+
          (cdc60-npc cpu) 0))
  nil)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun cdc60-cpu-forms (m)
    (let* ((isa (cdc60-model-isa m))
           (two (loop for i in (isa-insn-list isa)
                      when (= (cdc60-parcels (insn-name i) m) 2) collect (insn-index i))))
      `((define-executor ,(cdc60-sym isa "EXECUTE") ,isa :illegal cdc60-illegal)
        (define-decoder ,(cdc60-sym isa "DECODE") ,isa)
        (defun ,(cdc60-sym isa "LENGTH") (p)
          (declare (type (unsigned-byte 32) p))
          (case (,(cdc60-sym isa "DECODE") (ash (wrap 15 p) 15)) (,two 2) (t 1)))
        (defun ,(cdc60-sym isa "START") (cpu p)
          (declare (type cdc60 cpu) (type (unsigned-byte 32) p))
          (setf (cdc60-pc cpu) (ash (wrap 18 p) 2) (cdc60-npc cpu) (ash (wrap 18 p) 2)
                (cdc60-stop cpu) +stop-run+ (cdc60-exc cpu) 0)
          nil)
        (defun ,(cdc60-sym isa "STEP") (cpu)
          (declare (type cdc60 cpu))
          (with-isa (,isa)
            (when (= (cdc60-stop cpu) +stop-run+)
              (block c60-sem
                (let ((p (p-word)) (parcel (logand (insn-pc) 3)))
                  ;; RNI: the word at P, an address out of range an error exit
                  ;; that stores the word at RA only when the exit mode selects it
                  (unless (in-range-p p)
                    (setf (cdc60-exitc cpu) (logior (cdc60-exitc cpu) +exit-address+))
                    (if (/= (logand (cdc60-em cpu) (ash +exit-address+ 12)) 0)
                        (error-exit)
                        (progn (setf (cdc60-stop cpu) +stop-error+) (setf (cdc60-pc cpu) 0 (cdc60-npc cpu) 0)
                               (done))))
                  (let* ((w (cm-word (cm-abs p)))
                         (insn (if (= parcel 3)
                                   (ash (ldb (byte 15 0) w) 15)
                                   (ldb (byte 30 (- 30 (* 15 parcel))) w)))
                         (len (,(cdc60-sym isa "LENGTH") (ash insn -15))))
                    (setf (cdc60-word cpu) w)
                    (when (and (= parcel 3) (= len 2)) (error-exit))
                    (setf (cdc60-npc cpu) (wrap 20 (+ (insn-pc) len)))
                    (,(cdc60-sym isa "EXECUTE") cpu insn)
                    (when (= (cdc60-exc cpu) 0)
                      (step-end)))))))
          nil)
        (defun ,(cdc60-sym isa "RUN") (cpu stop max)
          (declare (type cdc60 cpu) (type (unsigned-byte 32) stop max))
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (= (ash (cdc60-pc cpu) -2) stop) (/= (cdc60-exc cpu) 0)
                        (/= (cdc60-stop cpu) +stop-run+) (>= n max))
                (return n))
              (,(cdc60-sym isa "STEP") cpu)
              (setq n (+ n 1)))))
        (defun ,(cdc60-sym isa "STEP-SYS") (cpu)
          "System-mode CP step: services PP exchange requests, steps instruction, traps Job error exits to Monitor."
          (declare (type cdc60 cpu))
          (setf (cdc60-sys-mode cpu) 1)
          (when (/= (cdc60-service-pp cpu) 0)
            (return-from ,(cdc60-sym isa "STEP-SYS") nil))
          (when (= (cdc60-stop cpu) +stop-run+)
            (,(cdc60-sym isa "STEP") cpu)
            (setf (cdc60-clock cpu) (wrap 64 (+ (cdc60-clock cpu) 1)))
            (when (= (cdc60-stop cpu) +stop-error+)
              (cdc60-deliver-error-exit cpu)))
          nil)
        (defun ,(cdc60-sym isa "RUN-SYS") (cpu stop max)
          (declare (type cdc60 cpu) (type (unsigned-byte 32) stop max))
          (setf (cdc60-sys-mode cpu) 1)
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (= (ash (cdc60-pc cpu) -2) stop) (/= (cdc60-exc cpu) 0)
                        (/= (cdc60-stop cpu) +stop-run+) (>= n max))
                (return n))
              (,(cdc60-sym isa "STEP-SYS") cpu)
              (setq n (+ n 1)))))))))

(defmacro define-cdc60-cpus ()
  `(progn ,@(loop for m in (cdc60-models) append (cdc60-cpu-forms m))))

(define-cdc60-cpus)
