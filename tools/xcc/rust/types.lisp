;;;; types.lisp - the Rust checker's types: hash-consed, with inference variables [RUSTREF types]
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A type is a number: a kind, a word A and a list of types. Two types with no variables are equal
;;;; when their numbers are. Lifetimes are not part of a type: the borrow checker is not written.
;;;; A variable's binding goes on a trail, so that a trial unification can be undone.

(in-package :xcc.rust)

(defenum ty
  none
  (error "after a reason: it unifies with every type")
  bool char str never
  (int "A: i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize, from 0")
  (float "A: 32 or 64")
  tuple
  (adt "A: the struct or enum; the list: its generic arguments")
  (ref "A: 1 for &mut; the list: the referent")
  (ptr "A: 1 for *mut; the list: the pointee")
  (array "A: the length; the list: the element")
  slice
  (fnptr "A: 1 unsafe, 2 extern; the list: the parameters and the result")
  (fnitem "A: the function; the list: its generic arguments")
  (param "A: the parameter's definition")
  (var "A: the variable")
  (proj "A: the associated type; the list: Self and the trait's arguments"))

(defenum var any int float)

(defconstant +int-i32+ 2)
(defconstant +int-isize+ 5)
(defconstant +int-u8+ 6)
(defconstant +int-u32+ 8)
(defconstant +int-u64+ 9)
(defconstant +int-u128+ 10)
(defconstant +int-usize+ 11)

(defconstant +ty-cap+ 262144)
(defconstant +ty-hash+ 524288)
(defconstant +var-cap+ 262144)

(def-u32s +ty-cap+ *ty-kind* *ty-a* *ty-first* *ty-n* *ty-vars* *ty-slot*)
(def-u32s +var-cap+ *vr-bind* *vr-kind* *vr-node* *tr-var* *tr-bind* *tr-kind*)
(def-u32s +ty-hash+ *ty-hash*)
(def-u32-vars *nty* *nvar* *ntrail* (*nty0* 0 "how many types core has: they stay"))

(defun tk (ty) (declare (type (unsigned-byte 32) ty)) (aref *ty-kind* ty))
(defun ta (ty) (declare (type (unsigned-byte 32) ty)) (aref *ty-a* ty))
(defun tn (ty) (declare (type (unsigned-byte 32) ty)) (aref *ty-n* ty))
(defun targ (ty i)
  (declare (type (unsigned-byte 32) ty i))
  (pl (aref *ty-first* ty) i))
(defun elem (ty) (declare (type (unsigned-byte 32) ty)) (targ ty 0))

(defun mk-type (kind a from)
  "the type of KIND and A whose list is the entries of *TMP* from FROM, which are popped"
  (declare (type (unsigned-byte 32) kind a from))
  (let ((n (- *ntmp* from)) (h 0))
    (declare (type (unsigned-byte 32) n h))
    (setq h (wrap 32 (+ (* kind 2654435761) (* a 40503))))
    (dotimes (i n)
      (setq h (wrap 32 (* (logxor h (aref *tmp* (+ from i))) 16777619))))
    (let ((slot (logand h (- +ty-hash+ 1))))
      (declare (type (unsigned-byte 32) slot))
      (loop
        (let ((ty (aref *ty-hash* slot)))
          (declare (type (unsigned-byte 32) ty))
          (when (= ty 0) (return))
          (when (and (= (tk ty) kind) (= (ta ty) a) (= (tn ty) n))
            (let ((same 1))
              (declare (type (unsigned-byte 32) same))
              (dotimes (i n)
                (when (/= (targ ty i) (aref *tmp* (+ from i))) (setq same 0)))
              (when (= same 1)
                (setq *ntmp* from)
                (return-from mk-type ty)))))
        (setq slot (logand (+ slot 1) (- +ty-hash+ 1))))
      (when (>= *nty* (- +ty-cap+ 1))
        (when (= *bad* 0) (setq *bad* +r-full+))
        (setq *ntmp* from)
        (return-from mk-type +ty-error+))
      (let ((ty (+ *nty* 1)) (vars (if (= kind +ty-var+) 1 0)))
        (declare (type (unsigned-byte 32) ty vars))
        (dotimes (i n)
          (when (/= (aref *ty-vars* (aref *tmp* (+ from i))) 0) (setq vars 1)))
        (setq *nty* ty)
        (setf (aref *ty-kind* ty) kind (aref *ty-a* ty) a (aref *ty-n* ty) n (aref *ty-vars* ty) vars)
        (setf (aref *ty-first* ty) (pool-take from))
        (setf (aref *ty-hash* slot) ty (aref *ty-slot* ty) slot)
        ty))))

(defmacro with-mk-type ((kind a) &body body)
  "collect TMP-PUSHes in BODY into a hash-consed type of KIND and A"
  (let ((f (gensym "FR")))
    `(letu ((,f *ntmp*))
       ,@body
       (mk-type ,kind ,a ,f))))

(defun mk0 (kind a)
  (declare (type (unsigned-byte 32) kind a))
  (mk-type kind a *ntmp*))

(defun mk1 (kind a x)
  (declare (type (unsigned-byte 32) kind a x))
  (with-mk-type (kind a) (tmp-push x)))

(defun types-reset ()
  "core's types, or else the types of the fixed numbers, in their order"
  (loop for i from (+ *nty0* 1) to *nty*
        do (setf (aref *ty-hash* (aref *ty-slot* i)) 0))
  (setq *nty* *nty0* *nvar* 0 *ntrail* 0)
  (when (= *nty0* 0)
    (mk0 +ty-error+ 0)
    (mk0 +ty-bool+ 0)
    (mk0 +ty-char+ 0)
    (mk0 +ty-str+ 0)
    (mk0 +ty-never+ 0)))

(defun unit () (mk0 +ty-tuple+ 0))
(defun int-ty (code) (declare (type (unsigned-byte 32) code)) (mk0 +ty-int+ code))
(defun float-ty (w) (declare (type (unsigned-byte 32) w)) (mk0 +ty-float+ w))

(defun new-var (kind node)
  "a variable, whose node names the place of a report"
  (declare (type (unsigned-byte 32) kind node))
  (if (>= *nvar* (- +var-cap+ 1))
      (progn (check-fail +r-full+ node) +ty-error+)
      (let ((v (+ *nvar* 1)))
        (declare (type (unsigned-byte 32) v))
        (setq *nvar* v)
        (setf (aref *vr-bind* v) 0 (aref *vr-kind* v) kind (aref *vr-node* v) node)
        (mk0 +ty-var+ v))))

(defun shallow (ty)
  "TY, a bound variable followed"
  (declare (type (unsigned-byte 32) ty))
  (let ((t1 ty))
    (declare (type (unsigned-byte 32) t1))
    (loop while (= (tk t1) +ty-var+)
          do (let ((b (aref *vr-bind* (ta t1))))
               (declare (type (unsigned-byte 32) b))
               (when (= b 0) (return))
               (setq t1 b)))
    t1))

(defun zonk (ty)
  "TY with each bound variable replaced"
  (declare (type (unsigned-byte 32) ty))
  (letu ((t1 (shallow ty)))
    (if (or (= (aref *ty-vars* t1) 0) (= (tk t1) +ty-var+))
        t1
        (with-mk-type ((tk t1) (ta t1))
          (dotimes (i (tn t1)) (tmp-push (zonk (targ t1 i))))))))

(defun has-vars (ty)
  "has the zonked TY a variable that is not bound"
  (declare (type (unsigned-byte 32) ty))
  (/= (aref *ty-vars* (zonk ty)) 0))

(defun var-kind (ty)
  "the kind of the unbound variable TY, or 3"
  (declare (type (unsigned-byte 32) ty))
  (if (= (tk ty) +ty-var+) (aref *vr-kind* (ta ty)) 3))

(defun occurs (v ty)
  (declare (type (unsigned-byte 32) v ty))
  (let ((t1 (shallow ty)))
    (declare (type (unsigned-byte 32) t1))
    (cond ((= (aref *ty-vars* t1) 0) nil)
          ((= (tk t1) +ty-var+) (= (ta t1) v))
          (t (dotimes (i (tn t1))
               (when (occurs v (targ t1 i)) (return-from occurs t)))
             nil))))

(defun trail (v)
  (declare (type (unsigned-byte 32) v))
  (push-to *ntrail* +var-cap+ (when (= *bad* 0) (setq *bad* +r-full+))
           *tr-var* v *tr-bind* (aref *vr-bind* v) *tr-kind* (aref *vr-kind* v)))

(defun rollback (mark)
  "undo the bindings made since *NTRAIL* was MARK"
  (declare (type (unsigned-byte 32) mark))
  (loop while (> *ntrail* mark)
        do (setq *ntrail* (- *ntrail* 1))
           (letu ((v (aref *tr-var* *ntrail*)))
             (setf (aref *vr-bind* v) (aref *tr-bind* *ntrail*)
                   (aref *vr-kind* v) (aref *tr-kind* *ntrail*)))))

(defmacro with-trial (&body body)
  "run BODY and always roll back the unification trail afterwards"
  (let ((m (gensym "MK")))
    `(letu ((,m *ntrail*))
       ,@body
       (rollback ,m))))

(defun bind-var (var ty)
  "bind the unbound variable type VAR to TY"
  (declare (type (unsigned-byte 32) var ty))
  (letu ((v (ta var)) (kind (aref *vr-kind* v)))
    (cond ((= (tk ty) +ty-var+)
           (letu ((w (ta ty)) (other (aref *vr-kind* w)))
             (cond ((and (/= kind 0) (/= other 0) (/= kind other)) nil)
                   (t (when (and (= other 0) (/= kind 0))
                        (trail w)
                        (setf (aref *vr-kind* w) kind))
                      (trail v)
                      (setf (aref *vr-bind* v) ty)
                      t))))
          ((and (= kind +var-int+) (/= (tk ty) +ty-int+) (/= ty +ty-error+)) nil)
          ((and (= kind +var-float+) (/= (tk ty) +ty-float+) (/= ty +ty-error+)) nil)
          ((occurs v ty) nil)
          (t (trail v)
             (setf (aref *vr-bind* v) ty)
             t))))

(defun unify (a b)
  "make A and B equal; false when they cannot be. A failure may leave bindings: see ROLLBACK"
  (declare (type (unsigned-byte 32) a b))
  (let ((x (shallow a)) (y (shallow b)))
    (declare (type (unsigned-byte 32) x y))
    (cond ((= x y) t)
          ((or (= x +ty-error+) (= y +ty-error+)) t)
          ((= (tk x) +ty-var+) (bind-var x y))
          ((= (tk y) +ty-var+) (bind-var y x))
          ((or (/= (tk x) (tk y)) (/= (ta x) (ta y)) (/= (tn x) (tn y))) nil)
          (t (dotimes (i (tn x))
               (unless (unify (targ x i) (targ y i)) (return-from unify nil)))
             t))))

(defun try-unify (a b)
  "UNIFY, which leaves no binding when it fails"
  (declare (type (unsigned-byte 32) a b))
  (let ((mark *ntrail*))
    (declare (type (unsigned-byte 32) mark))
    (cond ((unify a b) t)
          (t (rollback mark) nil))))

(defun can-unify (a b)
  "could A and B be equal; binds nothing"
  (declare (type (unsigned-byte 32) a b))
  (let ((mark *ntrail*))
    (declare (type (unsigned-byte 32) mark))
    (let ((ok (unify a b)))
      (rollback mark)
      ok)))
