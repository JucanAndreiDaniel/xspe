;;;; exec.lisp - DEX instruction expansion, fetch and execution [DEX039].
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.dex)

(defmacro define-dex ()
  `(progn
     ,@(loop for (name code fmt ref key pattern) in (reverse *dex-rows*) collect
         `(definsn dex ,(dex-name name) ,pattern
            (setf (dex-npc cpu) (wrap 32 (+ (dex-pc cpu) ,(dex-length fmt))))
            (cond ((> (dex-npc cpu) (dex-limit cpu)) (raise :truncated))
                  ,@(when (and (eq (second key) :wide) (member fmt '(:22x :32x)))
                      '(((or (= a 65535) (= b 65535)) (raise :illegal))))
                  (t ,(dex-body key fmt ref)))))))

(define-dex)

(defun dex-illegal (cpu word)
  (declare (type dex cpu) (type (unsigned-byte 80) word) (ignore word))
  (with-isa (dex) (raise :illegal)))

(define-decoder dex-decode dex)
(define-executor dex-execute dex :illegal dex-illegal)

(defun dex-step (cpu)
  (declare (type dex cpu))
  (with-isa (dex)
    (let ((pc (dex-pc cpu)) (limit (dex-limit cpu)) (word 0))
      (declare (type (unsigned-byte 80) word))
      (if (or (>= pc limit) (> limit 65536)) (raise :bounds)
          (progn
            (dotimes (i (min 5 (- limit pc)))
              (setq word (wrap 80 (logior word (ash (aref (dex-code cpu) (+ pc i)) (* 16 i))))))
            (dex-execute cpu word)
            (when (= (dex-exc cpu) 0) (setf (dex-pc cpu) (dex-npc cpu))))))))

(define-isa-run-loop dex-run :state dex :step dex-step :max-type u32 :while (= (dex-exc cpu) 0))
