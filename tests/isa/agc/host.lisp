;; the AGC as a host (src/isel/agc.lisp): its tiles, from its semantics; each instruction with a result in
;; A, its fields known (as a recompiler sees them), covered by the tiles; each plan put into words by
;; AGC-ASSEMBLE (the encodings of sem.lisp) and run by the interpreter from random states, against the
;; guest instruction run from the same state. A must agree. Then our program, composed into one
;; expression, covered and run.
(in-package :isel)

(defvar *agc-seed* 4242)
(defun agc-rnd (bits)
  (setq *agc-seed* (mod (+ (* *agc-seed* 1103515245) 12345) 2147483648))
  (ldb (byte bits 8) *agc-seed*))

(defun agc-run-items (a mem items)
  "A after ITEMS (assembled at 4000) ran from A, with MEM ((address . word) ...) in erasable memory"
  (let ((cpu (isa.agc:make-agc)))
    (loop for w in (isa.agc:agc-assemble #o4000 items) for i from 0 do (isa.agc:agc-poke cpu 0 (+ #o4000 i) w))
    (dolist (m mem) (isa.agc:agc-poke cpu 0 (car m) (cdr m)))
    (setf (isa.agc:agc-a cpu) a (isa.agc:agc-b cpu) (isa.agc:agc-peek cpu #o4000) (isa.agc:agc-s cpu) #o4000
          (isa.agc:agc-z cpu) #o4001 (isa.agc:agc-raw cpu) 1)
    (dotimes (i (length items)) (isa.agc:agc-step cpu))
    (isa.agc:agc-a cpu)))

(defun agc-octal (code)
  "CODE's instructions as text, their operands in octal"
  (mapcar (lambda (c) (format nil "(~(~A~)~{ ~O~})" (car c) (cdr c))) code))

(defparameter *agc-a* '(:rf isa.agc::a) "the place of A in a value")
(defun agc-extra-p (name) (isa.agc:agc-op-extra (find name (isa.agc:agc-ops) :key #'isa.agc:agc-op-name)))

(defun agc-cover (e)
  (with-isel-host ((agc-host)) (cover (simp e) :a nil (make-hash-table :test 'equal))))

(let ((*print-pretty* nil) (covered 0) (runs 0) (agree 0) (none nil))
  (format t "tiles:~{ ~(~A~)~}~%" (mapcar (lambda (tl) (getf tl :op)) (agc-tiles)))
  (dolist (insn (isa-insn-list 'isa.agc:agc))
    (multiple-value-bind (key e) (agc-insn-result insn)
      (when key
        (let ((fields (remove-if-not #'symbolp (insn-asm insn))) (ok nil))
          (dotimes (n 16)
            (let* ((vals (mapcar (lambda (f) (declare (ignore f)) (+ #o100 (agc-rnd 9))) fields))
                   (env (mapcar #'cons fields vals)))
              (multiple-value-bind (cost plan) (agc-cover (sublis env e))
                (if (null cost)
                    (pushnew (insn-name insn) none)
                    (let* ((code (agc-plan-code plan))
                           (guest (append (and (agc-extra-p (insn-name insn)) '((isa.agc::extend)))
                                          (list (cons (insn-name insn) vals))))
                           (a (agc-rnd 16))
                           (mem (mapcar (lambda (v) (cons v (agc-rnd 15))) vals)))
                      (unless ok
                        (setq ok t)
                        (incf covered)
                        (format t " ~(~A~) [~D MCT]:~{ ~A~}~%" (insn-name insn) cost (agc-octal code)))
                      (incf runs)
                      (when (= (agc-run-items a mem guest) (agc-run-items a mem code)) (incf agree)))))))))))
  (format t "~D covered; ~D/~D runs agree; not covered:~{ ~(~A~)~}~%" covered agree runs none)
  ;; the editing registers: CA 20 re-edits, the tile is not defined there; CA 24 (a counter) has it
  (format t "CA 20 covered: ~A; CA 24 covered: ~A~%"
          (and (agc-cover (sublis '((isa.agc::k . #o20))
                                  (nth-value 1 (agc-insn-result (find-insn 'isa.agc:agc 'isa.agc::ca)))))
               t)
          (and (agc-cover (sublis '((isa.agc::k . #o24))
                                  (nth-value 1 (agc-insn-result (find-insn 'isa.agc:agc 'isa.agc::ca)))))
               t)))

;; our program: A <- ((c(100) + c(101)) AND c(102)) - c(103), with c(100) negated first: CS 100, AD 101,
;; MASK 102, EXTEND, SU 103. Composed into one expression, covered, assembled and run against the program
(defun agc-compose (items)
  "the value of A after ITEMS, as one expression of A"
  (let ((e *agc-a*))
    (dolist (it items e)
      (unless (eq (car it) 'isa.agc::extend)
        (let* ((insn (find-insn 'isa.agc:agc (car it)))
               (fields (remove-if-not #'symbolp (insn-asm insn)))
               (x (nth-value 1 (agc-insn-result insn))))
          (setq e (subst e *agc-a* (sublis (mapcar #'cons fields (cdr it)) x) :test #'equal)))))))

(let* ((*print-pretty* nil)
       (prog '((isa.agc::cs #o100) (isa.agc::ad #o101) (isa.agc::mask #o102) (isa.agc::extend) (isa.agc::su #o103)))
       (agree 0))
  (multiple-value-bind (cost plan) (agc-cover (agc-compose prog))
    (let ((code (agc-plan-code plan)))
      (dotimes (n 64)
        (let ((mem (list (cons #o100 (agc-rnd 15)) (cons #o101 (agc-rnd 15)) (cons #o102 (agc-rnd 15))
                         (cons #o103 (agc-rnd 15))))
              (a (agc-rnd 16)))
          (when (= (agc-run-items a mem prog) (agc-run-items a mem code)) (incf agree))))
      (format t "program: [~D MCT]~{ ~A~}, words~{ ~5,'0O~}; ~D/64 runs agree~%"
              cost (agc-octal code) (isa.agc:agc-assemble #o4000 code) agree))))

;; the bits of a value that a function named in :functions gives, as the declaration says them: the most met
(loop for (f . args) in '((isa.agc:agc-read :cpu 12) (isa.agc::add1c 16 16) (isa.agc::neg16 16) (isa.agc::correct 16))
      for declared = (second (assoc f (getf *agc-fixed-host* :functions)))
      do (let ((cpu (isa.agc:make-agc)) (most 0))
           (dotimes (k 2000)
             (setf (isa.agc:agc-a cpu) (agc-rnd 16) (isa.agc:agc-q cpu) (agc-rnd 16))
             (isa.agc:agc-poke cpu 0 (+ #o100 (mod k 64)) (agc-rnd 15))
             (setq most (max most (integer-length (apply f (mapcar (lambda (a) (if (eq a :cpu) cpu (agc-rnd a))) args))))))
           (format t "~(~A~) gives ~D bits, declared ~A~%" f most declared)))
