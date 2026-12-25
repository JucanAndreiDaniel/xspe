;;;; exec.lisp - the iAPX 432 as a guest: the bit-stream decoder from the tables, the operands, the step.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The fields come in the order Class, Format, References, Opcode ([I432-GDP]
;;;; 7-3). The decoder of each prefix code is made from its table at transpile
;;;; time (table.lisp's I432-TREE). A data reference ([I432-GDP] 7-11, 11-4):
;;;;   the data reference mode (2 bits), the access selection mode (2 bits),
;;;;   the displacement length control (1 bit), the access selector (4 or 8
;;;;   bits), the displacement (7 or 16 bits)
;;;; Only the scalar mode (00) with a direct access selector (the selection
;;;; mode's bit 0 is 0; its bit 1 gives the 4 or 8 bits) is described. The
;;;; record item, static array and dynamic array modes, and the indirect
;;;; access selection, are refused: the scan does not show their indirect
;;;; reference encodings clearly (:indirect-reference, README.md).
;;;; A direct access selector: its low 2 bits the environment, the rest the
;;;; access index (11-9). A branch reference (11-9): 1 bit, then 10 bits signed
;;;; relative to the start of the instruction, or 16 bits absolute.
;;;; A fault leaves IP at the instruction and stores nothing.

(in-package :isa.i432)

(defun i432-bits (cpu k)
  "the next K bits of the instruction stream, the first read the least significant"
  (declare (type gdp cpu) (type (unsigned-byte 8) k))
  (let ((v 0) (at (gdp-cur cpu)))
    (declare (type (unsigned-byte 32) v at))
    (if (> (+ at k) (* 8 (gdp-ilen cpu)))
        (progn (when (= (gdp-exc cpu) 0) (setf (gdp-exc cpu) +exc-instruction+ (gdp-fault cpu) at)) 0)
        (with-isa (i432)
          (dotimes (i k)
            (let ((b (+ at i)))
              (setq v (logior v (ash (bit-at (mem 8 (+ (gdp-ibase cpu) (ash b -3))) (logand b 7)) i)))))
          (setf (gdp-cur cpu) (+ at k))
          v))))

(defun i432-refuse (cpu what)
  (declare (type gdp cpu) (type (unsigned-byte 32) what))
  (when (= (gdp-exc cpu) 0) (setf (gdp-exc cpu) +exc-refused+ (gdp-fault cpu) what))
  nil)

(defun i432-dref (cpu)
  "one data reference -> (AD index << 16) | displacement"
  (declare (type gdp cpu))
  (let ((mode (i432-bits cpu 2)) (asm (i432-bits cpu 2)))
    (declare (type (unsigned-byte 32) mode asm))
    (cond ((/= mode 0) (i432-refuse cpu (+ #x100 mode)) 0)
          ((= (logand asm 1) 1) (i432-refuse cpu (+ #x200 asm)) 0)
          (t (let* ((dlc (i432-bits cpu 1))
                    (as (i432-bits cpu (if (= (logand asm 2) 0) 4 8)))
                    (disp (i432-bits cpu (if (= dlc 0) 7 16))))
               (the (unsigned-byte 32) (logior (ash (+ (* 64 (logand as 3)) (ash as -2)) 16) disp)))))))

(defun i432-bref (cpu start)
  "a branch reference -> the target's bit displacement"
  (declare (type gdp cpu) (type (unsigned-byte 32) start))
  (if (= (i432-bits cpu 1) 0)
      (the (unsigned-byte 32) (wrap 16 (+ start (sext 10 (i432-bits cpu 10)))))
      (the (unsigned-byte 32) (i432-bits cpu 16))))

;;; ---- operands ------------------------------------------------------------------------------

(defun i432-load (a len)
  (declare (type (unsigned-byte 32) a) (type (unsigned-byte 8) len))
  (with-isa (i432)
    (the (unsigned-byte 64) (case len (1 (mem 8 a)) (2 (mem 16 a)) (4 (mem 32 a)) (t (mem 64 a))))))

(defun i432-store (a len v)
  (declare (type (unsigned-byte 32) a) (type (unsigned-byte 8) len) (type (unsigned-byte 64) v))
  (with-isa (i432)
    (case len (1 (set-mem 8 a (wrap 8 v))) (2 (set-mem 16 a (wrap 16 v))) (4 (set-mem 32 a (wrap 32 v)))
          (t (set-mem 64 a v))))
  nil)

(defun i432-addr (cpu ref len)
  "the byte address of the data reference REF for LEN bytes; a fault past the data part"
  (declare (type gdp cpu) (type (unsigned-byte 32) ref) (type (unsigned-byte 8) len))
  (let ((adi (ash ref -16)) (disp (logand ref #xFFFF)))
    (if (> (+ disp len) (aref (gdp-ad-len cpu) adi))
        (progn (when (= (gdp-exc cpu) 0) (setf (gdp-exc cpu) +exc-displacement+ (gdp-fault cpu) ref)) 0)
        (the (unsigned-byte 32) (+ (aref (gdp-ad-base cpu) adi) disp)))))

(defun i432-addr-checked (cpu ref len req-rights)
  "System-mode rights-checked data reference address resolution."
  (declare (type gdp cpu) (type (unsigned-byte 32) ref) (type (unsigned-byte 8) len req-rights))
  (when (/= (gdp-sys-mode cpu) 0)
    (let* ((adi (ash ref -16))
           (raw-ad (aref (gdp-ad-raw cpu) adi)))
      (when (= (i432-ad-check-rights cpu raw-ad req-rights) 0)
        (return-from i432-addr-checked 0))))
  (i432-addr cpu ref len))

(defmacro slot2 (len) `(max ,len 2))

(defun i432-pop (cpu len)
  (declare (type gdp cpu) (type (unsigned-byte 8) len))
  (if (< (gdp-sp cpu) (slot2 len))
      (progn (when (= (gdp-exc cpu) 0) (setf (gdp-exc cpu) +exc-stack+ (gdp-fault cpu) len)) 0)
      (progn (setf (gdp-sp cpu) (- (gdp-sp cpu) (slot2 len)))
             (i432-load (+ (gdp-stkbase cpu) (gdp-sp cpu)) len))))

(defun i432-top (cpu len)
  (declare (type gdp cpu) (type (unsigned-byte 8) len))
  (if (< (gdp-sp cpu) (slot2 len))
      (progn (when (= (gdp-exc cpu) 0) (setf (gdp-exc cpu) +exc-stack+ (gdp-fault cpu) len)) 0)
      (i432-load (+ (gdp-stkbase cpu) (- (gdp-sp cpu) (slot2 len))) len)))

(defun i432-push (cpu len v)
  (declare (type gdp cpu) (type (unsigned-byte 8) len) (type (unsigned-byte 64) v))
  (if (> (+ (gdp-sp cpu) (slot2 len)) (gdp-stklen cpu))
      (when (= (gdp-exc cpu) 0) (setf (gdp-exc cpu) +exc-stack+ (gdp-fault cpu) len))
      ;; a character fills the double byte, the upper byte 0
      (progn (i432-store (+ (gdp-stkbase cpu) (gdp-sp cpu)) (slot2 len) (if (= len 1) (wrap 8 v) v))
             (setf (gdp-sp cpu) (+ (gdp-sp cpu) (slot2 len)))))
  nil)

(defun i432-read (cpu k len)
  "operand K (0 to 2) of LEN bytes: popped, or read through its data reference"
  (declare (type gdp cpu) (type (unsigned-byte 8) k len))
  (let ((place (aref (gdp-omap cpu) k)))
    (if (= place 0)
        (i432-pop cpu len)
        (let ((a (i432-addr-checked cpu (aref (gdp-refs cpu) (- place 1)) len +ad-read+)))
          (if (= (gdp-exc cpu) 0) (i432-load a len) 0)))))

(defun i432-write (cpu k len v)
  (declare (type gdp cpu) (type (unsigned-byte 8) k len) (type (unsigned-byte 64) v))
  (when (= (gdp-exc cpu) 0)
    (let ((place (aref (gdp-omap cpu) k)))
      (if (= place 0)
          (i432-push cpu len v)
          (let ((a (i432-addr-checked cpu (aref (gdp-refs cpu) (- place 1)) len +ad-write+)))
            (when (= (gdp-exc cpu) 0) (i432-store a len v))))))
  nil)

;;; ---- the step ------------------------------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun i432-op-fn (name) (intern (concatenate 'string "I432-OP/" (symbol-name name)) :isa.i432))

  (defun i432-run-op (name kind lens)
    "the form that reads NAME's operands, runs its body and writes its result, by KIND"
    (let ((fn (i432-op-fn name)) (l0 (first lens)) (l1 (second lens)) (l2 (third lens)))
      (ecase kind
        (:none `(,fn cpu 0 0 0))
        (:br `(,fn cpu 0 0 0))
        (:w1 `(let ((v (,fn cpu 0 0 0))) (i432-write cpu 0 ,l0 v)))
        (:sav `(let ((x (i432-top cpu ,l0))) (when (= (gdp-exc cpu) 0) (i432-write cpu 0 ,l0 (,fn cpu x 0 0)))))
        ((:r1 :br1) `(let ((x (i432-read cpu 0 ,l0))) (when (= (gdp-exc cpu) 0) (,fn cpu x 0 0))))
        (:r1w2 `(let ((x (i432-read cpu 0 ,l0)))
                  (when (= (gdp-exc cpu) 0) (i432-write cpu 1 ,l1 (,fn cpu x 0 0)))))
        ((:r12w3 :r123w3)
         `(let ((x 0) (y 0) (z 0))
            (declare (type (unsigned-byte 64) x y z))
            (if (= (gdp-swap cpu) 1)
                (setq y (i432-read cpu 1 ,l1) x (i432-read cpu 0 ,l0))
                (setq x (i432-read cpu 0 ,l0) y (i432-read cpu 1 ,l1)))
            ,@(when (eq kind :r123w3) `((setq z (i432-read cpu 2 ,l2))))
            (when (= (gdp-exc cpu) 0) (i432-write cpu 2 ,l2 (,fn cpu x y z))))))))

  (defun i432-class-form (class)
    (destructuring-bind (code order lens &optional kind) class
      (let ((ops (remove-if-not (lambda (o) (string= (second o) code)) *i432-ops*))
            (refuse `(i432-refuse cpu ,(+ #x1000 (i432-code-value code)))))
        (i432-check-prefix (remove nil (mapcar #'third ops)) (format nil "opcodes of class ~A" code))
        `(progn
           ,@(when (> order 0) `((,(i432-format-fn order) cpu)))
           ,@(when (= order 0) '((setf (gdp-nrefs cpu) 0)))
           (dotimes (k (gdp-nrefs cpu)) (setf (aref (gdp-refs cpu) k) (i432-dref cpu)))
           ,@(when (eq kind :branch) '((setf (gdp-target cpu) (i432-bref cpu (gdp-ip cpu)))))
           ,(cond ((null ops) refuse)
                  ((null (third (first ops)))
                   `(progn (setf (gdp-nip cpu) (gdp-cur cpu))
                           (when (= (gdp-exc cpu) 0) ,(i432-run-op (first (first ops)) (fourth (first ops)) lens))))
                  (t (i432-tree (mapcar #'third ops) '(i432-bits cpu 1)
                                (lambda (oc)
                                  (let ((o (find oc ops :key #'third :test #'string=)))
                                    `(progn (setf (gdp-nip cpu) (gdp-cur cpu))
                                            (when (= (gdp-exc cpu) 0) ,(i432-run-op (first o) (fourth o) lens)))))
                                refuse))))))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun i432-format-fn (order) (intern (format nil "I432-FORMAT-~D" order) :isa.i432))
  (defun i432-class-fn (code) (intern (format nil "I432-CLASS-~A" code) :isa.i432)))

;; one function for each order's format field, one for each class (the rest of its instruction), then
;; the step: the class field's decoder
(defmacro define-i432-step ()
  `(progn
     ,@(loop for (order . formats) in *i432-formats*
             collect `(defun ,(i432-format-fn order) (cpu)
                        (declare (type gdp cpu))
                        ,(i432-tree (mapcar #'first formats) '(i432-bits cpu 1)
                                    (lambda (f)
                                      (destructuring-bind (places swap) (rest (assoc f formats :test #'string=))
                                        `(progn ,@(loop for p in places for k from 0
                                                        collect `(setf (aref (gdp-omap cpu) ,k) ,p))
                                                (setf (gdp-swap cpu) ,swap (gdp-nrefs cpu) ,(reduce #'max places)))))
                                    nil)
                        nil))
     ,@(loop for c in *i432-classes*
             collect `(defun ,(i432-class-fn (first c)) (cpu)
                        (declare (type gdp cpu))
                        (with-isa (i432) ,(i432-class-form c))
                        nil))
     (defun i432-step (cpu)
       (declare (type gdp cpu))
       (with-isa (i432)
         (setf (gdp-cur cpu) (gdp-ip cpu))
         ,(i432-tree (mapcar #'first *i432-classes*) '(i432-bits cpu 1)
                     (lambda (c) `(,(i432-class-fn c) cpu))
                     '(i432-refuse cpu #xFFFF))
         (when (= (gdp-exc cpu) 0) (step-end)))
       nil)))

(define-i432-step)

(defun i432-run (cpu max)
  "steps until a fault or MAX steps -> the steps"
  (declare (type gdp cpu) (type (unsigned-byte 32) max))
  (let ((n 0))
    (declare (type (unsigned-byte 32) n))
    (loop
      (when (or (/= (gdp-exc cpu) 0) (>= n max)) (return n))
      (i432-step cpu)
      (setq n (+ n 1)))))
