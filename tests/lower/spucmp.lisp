;; lowering: every SPU compare, integer and float, register and immediate forms, stepped by the lowered interpreter
;; from edge and random operands, against the same step run by ctil's evaluator while this program is lowered
;; (spucmp-tables). A lane that differs is printed with its operands. The byte and halfword signed compares were
;; wrong once (clang 22 at -O2 with AVX-512: x86's code generator turned the SLP vectorizer's blend of an arithmetic
;; shift and a mask into an OR, taking the shift's unused lane as zero; the fields came from lower.c's LDB of the
;; high half)
(in-package :isa.spu)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *spucmp-rr* '(ceq ceqh ceqb cgt cgth cgtb clgt clgth clgtb fceq fcgt fcmeq fcmgt dfceq dfcgt dfcmeq dfcmgt))
  (defparameter *spucmp-ri* '(ceqi ceqhi ceqbi cgti cgthi cgtbi clgti clgthi clgtbi))
  (defparameter *spucmp-i10* '(#x000 #x001 #x07F #x080 #x0FF #x100 #x1FF #x200 #x27F #x380 #x3D8 #x3FF))
  (defun spucmp-mix (x)
    (let ((z (ldb (byte 64 0) (* (logxor x (ash x -29)) #xBF58476D1CE4E5B9))))
      (logxor z (ash z -32))))
  (defun spucmp-operands ()
    "16 operands: lane edges of every width, a case from a game, then random"
    (append (list 0 (1- (ash 1 128)) #x7F7F7F7F7F7F7F7F7F7F7F7F7F7F7F7F #x80808080808080808080808080808080
                  #x017F80FE00FF7E81017F80FE00FF7E81 #x7FFF80000001FFFF7FFF80000001FFFF
                  #x7FFFFFFF80000000000000017FFFFFFF #x3F8000007F800000FF800000BF800000
                  #xEEF75D949FC0869AAE4FA501205365C6)
            (loop for k below 7 collect (logior (ash (spucmp-mix (* 2 k)) 64) (spucmp-mix (1+ (* 2 k)))))))
  (defun spucmp-run (word a b)
    "rt after one step of WORD at 0x100 with ra (r4) = A and rb (r5) = B, in the evaluator"
    (let ((cpu (make-spu)))
      (setf (aref (spu-gpr cpu) 4) a (aref (spu-gpr cpu) 5) b)
      (spu-ls-store cpu #x100 4 word)
      (setf (spu-pc cpu) #x100 (spu-status cpu) +spu-running+)
      (spu-step cpu)
      (aref (spu-gpr cpu) 3)))
  (defun spucmp-cases ()
    "-> ((name word a b) ...), the instructions in order"
    (let ((ops (spucmp-operands)) (cases nil))
      (dolist (name *spucmp-rr*)
        (dotimes (i 16)
          (push (list name (isa-encode 'spu name :rt 3 :ra 4 :rb 5) (nth i ops) (nth (mod (+ (* 7 i) 5) 16) ops)) cases)
          (push (list name (isa-encode 'spu name :rt 3 :ra 4 :rb 5) (nth i ops) (nth i ops)) cases)))
      (dolist (name *spucmp-ri*)
        (dolist (imm *spucmp-i10*)
          (dotimes (i 16)
            (push (list name (isa-encode 'spu name :rt 3 :ra 4 :i10 imm) (nth i ops) 0) cases))))
      (nreverse cases))))

(defmacro spucmp-tables ()
  "the cases and the evaluator's results as tables, and SPUCMP-NAME printing the k-th instruction's name"
  (let* ((cases (spucmp-cases)) (n (length cases)) (names (append *spucmp-rr* *spucmp-ri*)))
    `(progn
       (declaim (type (simple-array (unsigned-byte 32) (,n)) *spucmp-word*)
                (type (simple-array (unsigned-byte 128) (,n)) *spucmp-a* *spucmp-b* *spucmp-want*)
                (type (simple-array (unsigned-byte 8) (,n)) *spucmp-op*))
       (defparameter *spucmp-word* (make-array ,n :element-type '(unsigned-byte 32)
                                                  :initial-contents ',(mapcar #'second cases)))
       (defparameter *spucmp-a* (make-array ,n :element-type '(unsigned-byte 128)
                                               :initial-contents ',(mapcar #'third cases)))
       (defparameter *spucmp-b* (make-array ,n :element-type '(unsigned-byte 128)
                                               :initial-contents ',(mapcar #'fourth cases)))
       (defparameter *spucmp-want* (make-array ,n :element-type '(unsigned-byte 128)
                                                  :initial-contents ',(mapcar (lambda (c) (apply #'spucmp-run (cdr c))) cases)))
       (defparameter *spucmp-op* (make-array ,n :element-type '(unsigned-byte 8)
                                                :initial-contents ',(mapcar (lambda (c) (position (first c) names)) cases)))
       (defconstant +spucmp-n+ ,n)
       (defconstant +spucmp-ops+ ,(length names))
       (defun spucmp-name (k)
         (declare (type (unsigned-byte 8) k))
         (case k ,@(loop for nm in names for k from 0 collect `(,k (host-write-string ,(string-downcase (symbol-name nm))))))
         nil))))

(spucmp-tables)

(defvar *spucmp-cpu* (make-spu))
(declaim (type spu *spucmp-cpu*))

(defun spucmp-hex (v)
  (declare (type (unsigned-byte 128) v))
  (host-write-hex (ldb (byte 64 64) v) 16) (host-write-hex (ldb (byte 64 0) v) 16))

(define-entry main "main" ()
  (let ((cpu *spucmp-cpu*))
    (dotimes (k +spucmp-ops+)
      (let ((ok 0) (bad 0))
        (declare (type (unsigned-byte 32) ok bad))
        (dotimes (i +spucmp-n+)
          (when (= (aref *spucmp-op* i) k)
            (setf (aref (spu-gpr cpu) 4) (aref *spucmp-a* i) (aref (spu-gpr cpu) 5) (aref *spucmp-b* i)
                  (aref (spu-gpr cpu) 3) 0)
            (spu-ls-store cpu #x100 4 (aref *spucmp-word* i))
            (setf (spu-pc cpu) #x100 (spu-status cpu) +spu-running+)
            (spu-step cpu)
            (if (= (aref (spu-gpr cpu) 3) (aref *spucmp-want* i))
                (setq ok (+ ok 1))
                (progn
                  (setq bad (+ bad 1))
                  (when (<= bad 3)
                    (host-write-string "  ") (spucmp-name k) (host-write-string " word ")
                    (host-write-hex (aref *spucmp-word* i) 8) (host-write-string " a ") (spucmp-hex (aref *spucmp-a* i))
                    (host-write-string " b ") (spucmp-hex (aref *spucmp-b* i)) (host-write-string " got ")
                    (spucmp-hex (aref (spu-gpr cpu) 3)) (host-write-string " want ") (spucmp-hex (aref *spucmp-want* i))
                    (host-newline))))))
        (spucmp-name k) (host-write-string ": ") (host-write-udec ok) (host-write-string " of ")
        (host-write-udec (+ ok bad)) (host-write-string " as the evaluator") (host-newline))))
  nil)
