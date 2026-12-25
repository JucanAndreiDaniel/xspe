;;;; exec.lisp - CDC Cyber 200 / Model 205 decoder, executor, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.cy200)

(defun cy200-illegal (cpu insn)
  (declare (type cy200 cpu) (type (unsigned-byte 64) insn) (ignore insn))
  (with-isa (cy200) (raise :illegal)))

(define-executor cy200-execute cy200 :illegal cy200-illegal)
(define-decoder cy200-decode cy200)

(defun cy200-fetch (cpu bit-pc)
  "Fetch 32-bit scalar or 64-bit vector instruction at 32-bit-aligned bit address BIT-PC."
  (declare (type cy200 cpu) (type (unsigned-byte 64) bit-pc))
  (let* ((a (logand bit-pc #xFFFFFFFFFFE0))
         (w0 (cy200-read-32 cpu a)))
    (if (/= (cy200-exc cpu) 0)
        0
        (if (>= (ash w0 -24) #x80)
            (let ((w1 (cy200-read-32 cpu (wrap 48 (+ a 32)))))
              (if (/= (cy200-exc cpu) 0)
                  0
                  (logior (ash w0 32) w1)))
            (ash w0 32)))))

(defun cy200-reset (cpu start-bit-addr &optional (mon 1))
  "Reset Cyber 200/205 CPU state and set bit-addressed P = START-BIT-ADDR (32-bit aligned)."
  (declare (type cy200 cpu) (type (unsigned-byte 64) start-bit-addr) (type (unsigned-byte 8) mon))
  (dotimes (i 256)
    (setf (aref (cy200-r cpu) i) 0))
  (let ((p (logand start-bit-addr #xFFFFFFFFFFE0)))
    (setf (cy200-p cpu) p
          (cy200-np cpu) p
          (cy200-mon cpu) (logand mon 1)
          (cy200-df cpu) 0
          (cy200-ptb cpu) 0
          (cy200-faddr cpu) 0
          (cy200-exc cpu) 0
          (cy200-exc-code cpu) 0))
  nil)

(defun cy200-step (cpu)
  "Fetch, decode and execute one 32-bit scalar or 64-bit vector Cyber 200/205 instruction."
  (declare (type cy200 cpu))
  (with-isa (cy200)
    (let* ((pc (logand (insn-pc) #xFFFFFFFFFFE0))
           (w0 (cy200-read-32 cpu pc)))
      (when (= (cy200-exc cpu) 0)
        (let* ((wide (>= (ash w0 -24) #x80))
               (step-bits (if wide 64 32))
               (w1 (if wide (cy200-read-32 cpu (wrap 48 (+ pc 32))) 0)))
          (when (= (cy200-exc cpu) 0)
            (let ((word (if wide (logior (ash w0 32) w1) (ash w0 32))))
              (step-begin step-bits)
              (cy200-execute cpu word)
              (setf (aref (cy200-r cpu) 0) 0)
              (when (= (cy200-exc cpu) 0)
                (step-end))))))))
  nil)

(defun cy200-step-sys (cpu)
  "Execute one Cyber 200/205 instruction in system mode (channels, clock, IRQ polling, APT/Space-Table fetch, Invisible Exchange)."
  (declare (type cy200 cpu))
  (setf (cy200-sys-mode cpu) 1)
  (cy200-chan-step cpu)
  (cy200-tick-clock cpu 1)
  (when (/= (cy200-check-interrupts cpu) 0)
    (return-from cy200-step-sys nil))
  (with-isa (cy200)
    (let* ((pc (logand (insn-pc) #xFFFFFFFFFFE0))
           (w0 (cy200-sys-fetch32 cpu pc)))
      (if (/= (cy200-exc cpu) 0)
          (cy200-deliver-exception cpu)
          (let* ((wide (>= (ash w0 -24) #x80))
                 (step-bits (if wide 64 32))
                 (w1 (if wide (cy200-sys-fetch32 cpu (wrap 48 (+ pc 32))) 0)))
            (if (/= (cy200-exc cpu) 0)
                (cy200-deliver-exception cpu)
                (let ((word (if wide (logior (ash w0 32) w1) (ash w0 32))))
                  (step-begin step-bits)
                  (cy200-execute cpu word)
                  (setf (aref (cy200-r cpu) 0) 0)
                  (if (= (cy200-exc cpu) 0)
                      (step-end)
                      (cy200-deliver-exception cpu))))))))
  nil)

(define-isa-run-loop cy200-run :state cy200 :step cy200-step :stop-pc (cy200-p cpu) :stop-type (unsigned-byte 64) :mask-stop (logand stop #xFFFFFFFFFFE0) :until (/= (cy200-exc cpu) 0))

(define-isa-run-loop cy200-run-sys :state cy200 :step cy200-step-sys :stop-pc (cy200-p cpu) :stop-type (unsigned-byte 64) :mask-stop (logand stop #xFFFFFFFFFFE0) :until (= (cy200-exc cpu) +exc-halt+))
