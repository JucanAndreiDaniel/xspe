;; Every componentwise SPIR-V semantics instantiated for many types and float
;; environments, each vector instance checked lane by lane against the
;; scalar instance on pseudo-random values. Ends with an error on a mismatch.

(in-package :isa.spirv)

(setq *print-pretty* nil)
;; IEEE results (infinities, NaNs) rather than ECL's floating-point traps, as ctil
#+ecl (ext:trap-fpe t nil)
(defvar *seed* 12345)
(defun rnd (bits)
  (let ((v 0))
    (dotimes (i (ceiling bits 16) (ldb (byte bits 0) v))
      (setq *seed* (mod (+ (* *seed* 1103515245) 12345) 2147483648))
      (setq v (logior (ash v 16) (ldb (byte 16 8) *seed*))))))

(defun rfloat (w)
  ;; small floats (no overflow in a product or sum), zeros, a denormal
  (let ((k (rnd 4)))
    (cond ((= k 0) 0)
          ((= k 1) (if (= w 32) 1 1))
          (t (let ((f (* (- (rnd 16) 32768) (/ (1+ (rnd 8)) 4096.0d0))))
               (if (= w 32) (f32-bits (float f 1.0)) (f64-bits f)))))))

(defun comp-type (class w) (if (eq class :bool) '(:bool) (list class w)))

;; operand and result types of OP for components of CLASS and width W, N
;; components (1: scalar). -> (rtype . otypes) or nil when not applicable.
(defun signature (op class w n)
  (let* ((vec (lambda (ty) (if (= n 1) ty (list :vec n ty))))
         (c (comp-type class w))
         (tv (funcall vec c))
         (bool (funcall vec '(:bool)))
         (name (symbol-name op)))
    (flet ((same (k) (cons tv (make-list k :initial-element tv))))
      (cond
        ((member name '("OPIADDCARRY" "OPISUBBORROW" "OPUMULEXTENDED" "OPSMULEXTENDED") :test #'string=)
         (list (list :struct tv tv) tv tv))
        ((member name '("OPBITFIELDINSERT") :test #'string=) (list tv tv tv '(:int 32) '(:int 32)))
        ((member name '("OPBITFIELDUEXTRACT" "OPBITFIELDSEXTRACT") :test #'string=)
         (list tv tv '(:int 32) '(:int 32)))
        ((member name '("OPSHIFTLEFTLOGICAL" "OPSHIFTRIGHTLOGICAL" "OPSHIFTRIGHTARITHMETIC") :test #'string=)
         (list tv tv (funcall vec '(:int 8))))
        ((member name '("OPUCONVERT" "OPSCONVERT") :test #'string=)
         (list (funcall vec (list :int (if (= w 64) 16 (* 2 w)))) tv))
        ((string= name "OPFCONVERT") (list (funcall vec (list :float (if (= w 32) 64 32))) tv))
        ((member name '("OPCONVERTFTOU" "OPCONVERTFTOS") :test #'string=) (list (funcall vec '(:int 64)) tv))
        ((member name '("OPCONVERTSTOF" "OPCONVERTUTOF") :test #'string=) (list (funcall vec '(:float 64)) tv))
        ((string= name "OPBITCOUNT") (list tv tv))
        ((and (> (length name) 4) (or (string= (subseq name 0 3) "OPI") (string= (subseq name 0 3) "OPU")
                                      (string= (subseq name 0 3) "OPS") (string= (subseq name 0 3) "OPF"))
              (search "THAN" name))
         (list bool tv tv))
        ((member name '("OPIEQUAL" "OPINOTEQUAL" "OPFORDEQUAL" "OPFUNORDEQUAL" "OPFORDNOTEQUAL"
                        "OPFUNORDNOTEQUAL" "OPLOGICALEQUAL" "OPLOGICALNOTEQUAL") :test #'string=)
         (list bool tv tv))
        ((member name '("OPISNAN" "OPISINF") :test #'string=) (list bool tv))
        (t (let ((k (count-if (lambda (p) (not (spv-literal-kind-p (second p))))
                                  (spvs-params (spv-find-sem op)))))
             (same k)))))))

(defun lanes (ty v)
  "-> the components of V of vector type TY, component 0 first"
  (if (not (eq (car ty) :vec)) (list v)
  (let* ((w (spv-type-bits (third ty))) (n (second ty)))
    (loop for i below n collect (ldb (byte w (* w (- n 1 i))) v)))))

(defun rand-value (ty)
  (multiple-value-bind (class w n) (spv-comp ty)
    (let ((v 0))
      (dotimes (i n v)
        (setq v (logior (ash v w)
                        (cond ((eq class :float) (rfloat w))
                              ((eq class :bool) (rnd 1))
                              ;; small shifts and fields stay mostly defined
                              ((< w 16) (rnd 3))
                              (t (rnd w)))))))))

(defvar *checks* 0)
(defvar *fails* 0)
(defvar *instances* 0)

(defun instance (op rtype ops fenv)
  (incf *instances*)
  (eval (spv-sem-lambda op rtype :ops ops :fenv fenv)))

(defun member-lanes (rtype v)
  "struct of vectors -> per member the lanes; vector -> its lanes"
  (if (eq (car rtype) :struct)
      (let ((pos (spv-type-bits rtype)))
        (mapcar (lambda (m) (decf pos (spv-type-bits m)) (lanes m (ldb (byte (spv-type-bits m) pos) v)))
                (cdr rtype)))
      (list (lanes rtype v))))

(defun scalarize (ty)
  (cond ((eq (car ty) :vec) (third ty))
        ((eq (car ty) :struct) (cons :struct (mapcar #'scalarize (cdr ty))))
        (t ty)))

(defun check-op (op class w n fenv)
  (let* ((sem (spv-find-sem op))
         (sig (and (assoc class (spvs-clauses sem)) (signature op class w n))))
    ;; ctil's transpile-time integers stop at 511 bits: a struct of two
    ;; v4i64 (512 bits) is left out
    (when (and sig (<= (spv-type-bits (car sig)) 256))
      (let* ((rtype (spv-type (car sig))) (ops (mapcar #'spv-type (cdr sig)))
             (vf (instance op rtype ops fenv))
             (sf (instance op (scalarize rtype) (mapcar #'scalarize ops) fenv)))
        (when vf
          (dotimes (trial 6)
            (let* ((args (mapcar #'rand-value ops))
                   (vr (progn (setq *undefined* 0) (apply vf args)))
                   (vu *undefined*))
              (dotimes (i (if (= n 1) 0 n))
                (let* ((sargs (mapcar (lambda (ty a) (if (eq (car ty) :vec) (nth i (lanes ty a)) a)) ops args))
                       (sr (progn (setq *undefined* 0) (apply sf sargs)))
                       (su *undefined*)
                       (got (mapcar (lambda (l) (nth i l)) (member-lanes rtype vr)))
                       (want (if (eq (car rtype) :struct)
                                 (mapcar #'car (member-lanes (scalarize rtype) sr))
                                 (list sr))))
                  (incf *checks*)
                  ;; a defined scalar lane must agree with the vector's lane
                  (when (and (= su 0) (= vu 0) (not (equal got want)))
                    (incf *fails*)
                    (format t "MISMATCH ~A ~S ~S lane ~D: ~X vs ~X~%" op rtype fenv i got want)))))))))))

(defvar *fenvs* '((:denorm :preserve :nan :preserve) (:denorm :flush :nan :preserve) (:denorm :any :nan :fast)))

(let ((ops nil))
  (dolist (i *spv-inst-list*)
    (when (spvi-sem i) (push (string-upcase (spvi-name i)) ops)))
  (setq ops (sort ops #'string<))
  (dolist (k ops)
    (let ((op (intern k)))
      (when op
        (dolist (class '(:int :float :bool))
          (dolist (w (case class (:int '(8 16 32 64)) (:float '(32 64)) (t '(1))))
            (dolist (n '(1 2 3 4))
              (dolist (fenv (if (eq class :float) *fenvs* (list (car *fenvs*))))
                (check-op op class w n fenv)))))))))

;; GLSL.std.450: the same, named (glsl Name)
(dolist (name '("SAbs" "SSign" "UMin" "UMax" "SMin" "SMax" "UClamp" "SClamp" "FindILsb" "FindUMsb" "FindSMsb"
                "FAbs" "FMin" "FMax" "FClamp" "Fma" "FMix" "Sqrt" "InverseSqrt" "Trunc" "Floor" "Ceil"
                "RoundEven" "Round"))
  (dolist (class '(:int :float))
    (dolist (w (if (eq class :int) '(32) '(32 64)))
      (dolist (n '(1 4))
        (dolist (fenv (if (eq class :float) *fenvs* (list (car *fenvs*))))
          (let* ((op (list 'glsl name))
                 (sem (spv-find-sem op))
                 (k (length (spvs-params sem)))
                 (tv (if (= n 1) (list class w) (list :vec n (list class w))))
                 (vf (and (assoc class (spvs-clauses sem))
                          (instance op tv (make-list k :initial-element tv) fenv))))
            (when vf
              (dotimes (trial 6)
                (let* ((args (loop repeat k collect (rand-value tv)))
                       (vr (progn (setq *undefined* 0) (apply vf args)))
                       (vu *undefined*)
                       (sf (instance op (list class w) (make-list k :initial-element (list class w)) fenv)))
                  (dotimes (i n)
                    (let* ((sargs (mapcar (lambda (a) (if (= n 1) a (nth i (lanes tv a)))) args))
                           (sr (progn (setq *undefined* 0) (apply sf sargs))))
                      (incf *checks*)
                      (when (and (= vu 0) (= *undefined* 0)
                                 (/= sr (if (= n 1) vr (nth i (lanes tv vr)))))
                        (incf *fails*)
                        (format t "MISMATCH ~A ~S lane ~D~%" name tv i)))))))))))))

;; coverage: computational instructions without semantics
(let ((missing nil))
  (dolist (i (reverse *spv-inst-list*))
    (when (and (member (spvi-class i) '("Arithmetic" "Bit" "Relational_and_Logical" "Conversion" "Composite")
                       :test #'string=)
               (not (spvi-sem i))
               (null (spvi-exts i))
               (not (equal (spvi-version i) "None")))
      (push (spvi-name i) missing)))
  (format t "semantics: ~D core instructions (and GLSL.std.450); ~D instances, ~D lane checks, ~D mismatches~%"
          (count-if #'spvi-sem *spv-inst-list*) *instances* *checks* *fails*)
  (format t "core computational instructions without semantics (TODO): ~{~A~^ ~}~%" (reverse missing)))
(when (> *fails* 0) (error "~D mismatches" *fails*))
