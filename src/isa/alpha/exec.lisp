;;;; exec.lisp - the Alpha guest role: per model the executor, decoder, step and run; illegal and not-described encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Per model M (DEFINE-ALPHA-CPU): M-EXECUTE (cpu insn) runs the
;;;; instruction word INSN, M-DECODE (insn) gives its index, M-STEP (cpu)
;;;; makes one step, M-RUN (cpu n) up to N steps, M-START (cpu pc) starts a
;;;; program.
;;;;
;;;; A step: the fall-through (core's step-begin), the word fetched at pc
;;;; (a little-endian longword; pc is a multiple of 4, as every write of
;;;; it clears the low bits), the semantics with the cycle counter's
;;;; count (below). Then with no exception the chain moves on (step-end). A
;;;; CALL_PAL goes to the PAL hook in an HLE build (pal.lisp). Every other
;;;; exception is left pending in exc with pc at the instruction (the
;;;; run-loop contract, docs/isa.md): the machine delivers it (its
;;;; PALcode), and M-RUN stops.
;;;;
;;;; The cycle counter's low 32 bits count each instruction's cycles
;;;; (lat.lisp, in defalpha's body): an OPCDEC or a refused encoding counts
;;;; none.
;;;;
;;;; An encoding of the model's table without semantics is refused
;;;; (+refused-undescribed+): the step stops with stop 3 and
;;;; alpha-refused names it. A word outside the table is an OPCDEC.
;;;;
;;;; stop: 0 running, 3 refused.

(in-package :isa.alpha)

(defmacro define-alpha-cpu (m)
  (let* ((isa (alpha-model-isa m))
         (missing (let ((have (mapcar #'insn-name (isa-insn-list isa))))
                    (remove-if (lambda (e) (member (first e) have)) (alpha-encodings m))))
         (execute (alpha-sym m 'execute)) (decode (alpha-sym m 'decode))
         (illegal (alpha-sym m 'illegal)) (run (alpha-sym m 'run)) (step (alpha-sym m 'step))
         (step-sys (alpha-sym m 'step-sys)) (run-sys (alpha-sym m 'run-sys)))
    `(progn
       ;; the table's encodings without semantics: refused (header)
       ,@(mapcar (lambda (e)
                   `(definsn ,isa ,(first e) ,(second e) (:doc "not described yet: refused")
                      (block alpha-sem (refuse +refused-undescribed+) 0)))
                 missing)
       (defun ,illegal (cpu insn)
         (declare (type alpha cpu) (type (unsigned-byte 32) insn) (ignorable insn))
         (with-isa (,isa)
           (block alpha-sem
             (raise :illegal)
             0)))
       (define-executor ,execute ,isa :illegal ,illegal)
       (define-decoder ,decode ,isa)
       (defun ,step (cpu)
         (declare (type alpha cpu))
         (with-isa (,isa)
           (when (< (alpha-stop cpu) 2)
             (step-begin)
             (,execute cpu (mem 32 (logandc2 (insn-pc) 3)))
             (let ((code (alpha-exc cpu)))
               (cond
                 ((= code 0) (step-end))
                 ((= code +exc-refused+) (setf (alpha-stop cpu) 3))
                 ((= code +exc-call-pal+)
                  (build-case
                   (:hle (setf (alpha-exc cpu) 0)
                         (step-end)
                         (alpha-pal-hook cpu))
                   (t nil)))
                 (t nil))))
           0))
       (defun ,run (cpu n)
         "up to N steps, until an exception is pending or the CPU stops; -> the steps made"
         (declare (type alpha cpu) (type (unsigned-byte 32) n))
         (let ((k 0))
           (declare (type (unsigned-byte 32) k))
           (loop while (and (< k n) (< (alpha-stop cpu) 2) (= (alpha-exc cpu) 0))
                 do (,step cpu) (setq k (+ k 1)))
           k))
       (defun ,step-sys (cpu)
         "one system-mode step: poll interrupts, MMU fetch, execute, deliver traps into PALcode"
         (declare (type alpha cpu))
         (with-isa (,isa)
           (when (< (alpha-stop cpu) 2)
             (when (= (alpha-check-interrupts cpu) 0)
               (step-begin)
               (let ((word (alpha-sys-fetch cpu (insn-pc))))
                 (if (/= (alpha-exc cpu) 0)
                     (alpha-deliver-exception cpu)
                     (progn
                       (,execute cpu word)
                       (let ((code (alpha-exc cpu)))
                         (cond
                           ((= code 0) (step-end))
                           ((= code +exc-refused+) (setf (alpha-stop cpu) 3))
                           (t (alpha-deliver-exception cpu)))))))))
           0))
       (defun ,run-sys (cpu n)
         "up to N system-mode steps, delivering traps into PALcode until CPU stops; -> steps made"
         (declare (type alpha cpu) (type (unsigned-byte 32) n))
         (let ((k 0))
           (declare (type (unsigned-byte 32) k))
           (loop while (and (< k n) (< (alpha-stop cpu) 2))
                 do (,step-sys cpu) (setq k (+ k 1)))
           k))
       (defun ,(alpha-sym m 'start) (cpu pc)
         "start CPU at PC with nothing pending"
         (declare (type alpha cpu) (type (unsigned-byte 64) pc))
         (setf (alpha-exc cpu) 0 (alpha-stop cpu) 0 (alpha-refused cpu) 0
               (alpha-pc cpu) pc (alpha-npc cpu) pc)
         0))))

(defmacro define-alpha-cpus ()
  `(progn ,@(mapcar (lambda (m) `(define-alpha-cpu ,m)) (alpha-models))))
(define-alpha-cpus)
