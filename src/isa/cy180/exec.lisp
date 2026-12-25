;;;; exec.lisp - CDC Cyber 180 Virtual State decoder, executor, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.cy180)

(defun cy180-illegal (cpu insn)
  (declare (type cy180 cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (cy180) (raise :illegal)))

(define-executor cy180-execute cy180 :illegal cy180-illegal)
(define-decoder cy180-decode cy180)

(defun cy180-fetch (cpu pva)
  "Fetch 16-bit or 32-bit Cyber 180 instruction at 48-bit PVA -> (word << 16) for 2-byte, (h0 << 16) | h1 for 4-byte."
  (declare (type cy180 cpu) (type (unsigned-byte 64) pva))
  (let* ((a (logand pva #xFFFFFFFFFFFE))
         (h0 (cy180-load 16 a)))
    (if (/= (cy180-exc cpu) 0)
        0
        (if (>= (ash h0 -8) #x80)
            (let ((h1 (cy180-load 16 (cy180-pva-add a 2))))
              (if (/= (cy180-exc cpu) 0)
                  0
                  (logior (ash h0 16) h1)))
            (ash h0 16)))))

(defun cy180-reset (cpu start-pva &optional (mon 1))
  "Reset Cyber 180 CPU state and set P = START-PVA (halfword-aligned) and Monitor flag MON."
  (declare (type cy180 cpu) (type (unsigned-byte 64) start-pva) (type (unsigned-byte 8) mon))
  (dotimes (i 16)
    (setf (aref (cy180-x cpu) i) 0
          (aref (cy180-a cpu) i) 0))
  (let ((p (logand start-pva #xFFFFFFFFFFFE)))
    (setf (cy180-p cpu) p
          (cy180-np cpu) p
          (cy180-mon cpu) (logand mon 1)
          (cy180-pm cpu) 0
          (cy180-pmask cpu) 0
          (cy180-tcond cpu) 0
          (cy180-asid cpu) 0
          (cy180-tpva cpu) 0
          (cy180-exc cpu) 0
          (cy180-exc-code cpu) 0
          (cy180-state170 cpu) 0))
  nil)

(defun cy180-step (cpu)
  "Fetch, decode and execute one 16-bit or 32-bit Cyber 180 Virtual State instruction."
  (declare (type cy180 cpu))
  (with-isa (cy180)
    (let* ((pc (logand (insn-pc) #xFFFFFFFFFFFE))
           (h0 (cy180-load 16 pc)))
      (when (= (cy180-exc cpu) 0)
        (let* ((wide (>= (ash h0 -8) #x80))
               (len (if wide 4 2))
               (h1 (if wide (cy180-load 16 (cy180-pva-add pc 2)) 0)))
          (when (= (cy180-exc cpu) 0)
            (let ((word (if wide (logior (ash h0 16) h1) (ash h0 16))))
              (step-begin len)
              (setf (cy180-np cpu) (cy180-pva-add pc len))
              (cy180-execute cpu word)
              (when (= (cy180-exc cpu) 0)
                (step-end))))))))
  nil)

(defun cy180-step-sys (cpu)
  "Execute one Cyber 180 instruction in system mode (interval timer, IRQ polling, MMU fetch, ring/key protection, exchange/trap vectors)."
  (declare (type cy180 cpu))
  (setf (cy180-sys-mode cpu) 1)
  (cy180-tick-clock cpu 1)
  (when (/= (cy180-check-interrupts cpu) 0)
    (return-from cy180-step-sys nil))
  (with-isa (cy180)
    (let* ((pc (logand (insn-pc) #xFFFFFFFFFFFE))
           (h0 (cy180-sys-fetch16 cpu pc)))
      (if (/= (cy180-exc cpu) 0)
          (cy180-deliver-exception cpu)
          (let* ((wide (>= (ash h0 -8) #x80))
                 (len (if wide 4 2))
                 (h1 (if wide (cy180-sys-fetch16 cpu (cy180-pva-add pc 2)) 0)))
            (if (/= (cy180-exc cpu) 0)
                (cy180-deliver-exception cpu)
                (let ((word (if wide (logior (ash h0 16) h1) (ash h0 16))))
                  (step-begin len)
                  (setf (cy180-np cpu) (cy180-pva-add pc len))
                  (cy180-execute cpu word)
                  (if (= (cy180-exc cpu) 0)
                      (step-end)
                      (cy180-deliver-exception cpu))))))))
  nil)

(define-isa-run-loop cy180-run :state cy180 :step cy180-step :stop-pc (cy180-p cpu) :stop-type (unsigned-byte 64) :mask-stop (logand stop #xFFFFFFFFFFFE) :until (/= (cy180-exc cpu) 0))

(define-isa-run-loop cy180-run-sys :state cy180 :step cy180-step-sys :stop-pc (cy180-p cpu) :stop-type (unsigned-byte 64) :mask-stop (logand stop #xFFFFFFFFFFFE) :until (= (cy180-exc cpu) +exc-halt+))
