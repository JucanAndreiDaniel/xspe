;;;; exec.lisp - ARC middle-endian instruction fetch, LIMM, delay-slot, loop and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.arc)

(defun arc32-illegal (cpu insn)
  (declare (type arc cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (arc32) (raise :illegal)))

(defun arc16-illegal (cpu insn)
  (declare (type arc cpu) (type (unsigned-byte 16) insn) (ignore insn))
  (with-isa (arc16) (raise :illegal)))

(define-decoder arc32-decode arc32)
(define-decoder arc16-decode arc16)
(define-index-executor arc32-exec-index arc32 :illegal arc32-illegal)
(define-index-executor arc16-exec-index arc16 :illegal arc16-illegal)
(define-executor arc32-execute arc32 :illegal arc32-illegal)
(define-executor arc16-execute arc16 :illegal arc16-illegal)

(defmacro define-arc-limm-table (fn-name isa)
  "Generate (FN-NAME index) -> 1 if the decoded instruction needs a 32-bit LIMM word, else 0."
  (let ((limm-indices
          (loop for i in (isa-insn-list isa)
                for meta = (arc-meta (insn-name i))
                when (and meta (= (getf meta :limm 0) 1))
                collect (insn-index i))))
    `(defun ,fn-name (idx)
       (declare (type (signed-byte 32) idx))
       (case idx
         ,@(when limm-indices `((,limm-indices 1)))
         (t 0)))))

(define-arc-limm-table arc32-limm-p arc32)
(define-arc-limm-table arc16-limm-p arc16)

(defun arc-fetch16 (addr)
  (declare (type (unsigned-byte 32) addr))
  (with-isa (arc32) (mem 16 addr)))

(defun arc-fetch16-cpu (cpu addr)
  "Fetch 16-bit instruction halfword at virtual address ADDR through MMU (access=2 exec)."
  (declare (type arc cpu) (type (unsigned-byte 32) addr))
  (let ((pa (arc-mmu-translate cpu addr 2)))
    (if (/= (arc-exc cpu) +exc-none+)
        0
        (arc-fetch16 pa))))

(defun arc-fetch32-midend (addr)
  "Fetch a middle-endian 32-bit ARC word: high halfword at ADDR, low halfword at ADDR+2."
  (declare (type (unsigned-byte 32) addr))
  (logior (ash (arc-fetch16 addr) 16)
          (arc-fetch16 (wrap 32 (+ addr 2)))))

(defun arc-fetch32-midend-cpu (cpu addr)
  "Fetch middle-endian 32-bit ARC word at virtual address ADDR through MMU."
  (declare (type arc cpu) (type (unsigned-byte 32) addr))
  (let ((hi (arc-fetch16-cpu cpu addr)))
    (if (/= (arc-exc cpu) +exc-none+)
        0
        (let ((lo (arc-fetch16-cpu cpu (wrap 32 (+ addr 2)))))
          (if (/= (arc-exc cpu) +exc-none+)
              0
              (logior (ash hi 16) lo))))))

(defun arc-is-16bit-major (major)
  (declare (type (unsigned-byte 8) major))
  (with-isa (arc32)
    (feature-case
      (:arcv2 (>= major #x08))
      (t (>= major #x0C)))))

(defun arc-step (cpu)
  "Fetch, decode and execute one 16-bit or 32-bit ARC instruction (with optional
   32-bit LIMM, MMU translation, Timer 0 tick, IRQ/exception dispatch, delay-slot
   commit and zero-overhead hardware loop LP)."
  (declare (type arc cpu))
  (when (/= (arc-sys-mode cpu) 0)
    (arc-timer0-tick cpu)
    (let ((irq-vec (arc-pending-irq-vec cpu)))
      (declare (type (unsigned-byte 8) irq-vec))
      (when (/= irq-vec 0)
        (arc-take-irq cpu irq-vec)
        (return-from arc-step nil)))
    (when (/= (arc-sleeping cpu) 0)
      (return-from arc-step nil)))
  (let* ((pc (arc-pc cpu))
         (in-dly (= (arc-dly cpu) 1))
         (h0 (arc-fetch16-cpu cpu pc)))
    (when (/= (arc-exc cpu) +exc-none+)
      (when (/= (arc-sys-mode cpu) 0)
        (arc-take-exception cpu (arc-exc cpu)))
      (return-from arc-step nil))
    (let ((major (ldb (byte 5 11) h0)))
      (when in-dly
        (setf (arc-dly cpu) 0
              (arc-indelay cpu) 1))
      (if (arc-is-16bit-major major)
          (let* ((idx (arc16-decode h0))
                 (has-limm (if (>= idx 0) (arc16-limm-p idx) 0))
                 (len (if (/= has-limm 0) 6 2)))
            (when (/= has-limm 0)
              (setf (arc-limm0 cpu) (arc-fetch32-midend-cpu cpu (wrap 32 (+ pc 2)))))
            (when (= (arc-exc cpu) +exc-none+)
              (setf (arc-npc cpu) (wrap 32 (+ pc len)))
              (arc16-exec-index cpu idx h0)))
          (let ((h1 (arc-fetch16-cpu cpu (wrap 32 (+ pc 2)))))
            (when (= (arc-exc cpu) +exc-none+)
              (let* ((word (logior (ash h0 16) h1))
                     (idx (arc32-decode word))
                     (has-limm (if (>= idx 0) (arc32-limm-p idx) 0))
                     (len (if (/= has-limm 0) 8 4)))
                (when (/= has-limm 0)
                  (setf (arc-limm0 cpu) (arc-fetch32-midend-cpu cpu (wrap 32 (+ pc 4)))))
                (when (= (arc-exc cpu) +exc-none+)
                  (setf (arc-npc cpu) (wrap 32 (+ pc len)))
                  (arc32-exec-index cpu idx word))))))
      ;; Dispatch synchronous exception in system mode, or leave arc-exc set in user/unit mode
      (when (/= (arc-exc cpu) +exc-none+)
        (if (/= (arc-sys-mode cpu) 0)
            (arc-take-exception cpu (arc-exc cpu))
            ;; Legacy user/unit tests expect PC advanced on completed trap/break instructions
            (setf (arc-pc cpu) (arc-npc cpu)
                  (arc-indelay cpu) 0))
        (return-from arc-step nil))
      ;; Commit pending delay slot, or check zero-overhead loop (LP_START / LP_END / LP_COUNT)
      (cond
        (in-dly
         (let ((taken (= (arc-dtaken cpu) 1))
               (is-call (= (arc-dcall cpu) 1))
               (target (arc-dtarget cpu)))
           (setf (arc-dtaken cpu) 0
                 (arc-dcall cpu) 0
                 (arc-indelay cpu) 0)
           (if taken
               (progn
                 (when is-call (arc-w cpu 31 (arc-npc cpu)))
                 (setf (arc-pc cpu) target))
               (setf (arc-pc cpu) (arc-npc cpu)))))
        ((and (= (arc-dly cpu) 0)
              (= (bit-at (arc-status cpu) 12) 0)
              (= (arc-npc cpu) (arc-lp-end cpu))
              (/= (arc-lp-end cpu) 0))
         (let ((cnt (aref (arc-gpr cpu) 60)))
           (cond ((> cnt 1)
                  (setf (aref (arc-gpr cpu) 60) (wrap 32 (- cnt 1))
                        (arc-pc cpu) (arc-lp-start cpu)))
                 ((= cnt 1)
                  (setf (aref (arc-gpr cpu) 60) 0
                        (arc-pc cpu) (arc-npc cpu)))
                 (t (setf (arc-pc cpu) (arc-npc cpu))))))
        (t (setf (arc-pc cpu) (arc-npc cpu))))))
  nil)

(define-isa-run-loop arc-run :state arc :step arc-step :while (and (= (arc-exc cpu) +exc-none+) (= (bit-at (arc-status cpu) 0) 0)))
