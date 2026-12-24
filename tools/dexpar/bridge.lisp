;;;; bridge.lisp - the bridge methods of a class [JLS21] 8.4.8.3, 15.12.4.5
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A call names the erased signature of the method that the compiler chose: x.compareTo(y) of a Comparable calls
;;;; compareTo(Object). A class whose compareTo takes a Foo has no method of that name and descriptor, and the
;;;; machine looks for nothing else. So javac adds one, a bridge, that casts its arguments and calls the written one;
;;;; and the DEX of every app has them. This makes the same ones: for each supertype's method that the class overrides
;;;; with another descriptor, unless a superclass already has a method or a bridge of the overridden one's.

(in-package :dexpar)

(defun erased (ty env)
  "the descriptor of TY with the type variables of ENV put in, also in the bounds of a method's own"
  (let ((ty (subst-type ty env)))
    (cond ((and (tv-p ty) (tv-bounds ty)) (erased (car (tv-bounds ty)) env))
          ((at-p ty) (concatenate 'string "[" (erased (at-elem ty) env)))
          (t (desc ty)))))

(defun instance-method-p (m)
  (not (or (string= (mth-name m) "<init>") (mod-p :static (mth-mods m)) (mod-p :private (mth-mods m)))))

(defun implementation (m params classes)
  "the method that the first of CLASSES (types, a class and its superclasses) with one has for M, whose parameters are
PARAMS there; one with a body before an abstract one"
  (dolist (k classes nil)
    (let ((env (type-env k)) (found nil))
      (dolist (x (cls-methods (ct-cls k)))
        (when (and (string= (mth-name x) (mth-name m)) (instance-method-p x)
                   (or (null found) (mod-p :abstract (mth-mods found)))
                   (equal (mapcar (lambda (p) (erased p env)) (mth-params x)) params)
                   ;; an abstract method of a class that is no subtype of M's implements nothing
                   (or (not (mod-p :abstract (mth-mods x))) (subclass-p (ct-cls k) (mth-cls m))))
          (setq found x)))
      (when found (return found)))))

(defun holder (m classes own)
  "(CLASS . METHOD) or (CLASS . BRIDGE) of the first of CLASSES with one of the name and descriptor of M, or NIL. OWN is
what the first class's bridges are so far. A class inside its own superclass has the superclass's bridges again, as in
javac, which goes through the classes in a class before it adds the class's bridges."
  (let ((md (mdesc m)))
    (flet ((same (x) (and (string= (mth-name x) (mth-name m)) (instance-method-p x) (string= (mdesc x) md)))
           (inside-p (k) (do ((c (cls-encl (ct-cls (car classes))) (cls-encl c))) ((null c) nil)
                           (when (eq c k) (return t)))))
      (loop for k in classes
            for c = (ct-cls k)
            for first = t then nil
            do (let ((x (or (find-if #'same (cls-methods c))
                            (find-if #'same (cond (first own) ((inside-p c) nil) (t (bridges c))) :key #'car))))
                 (when x (return (cons c x))))))))

(defun bridges (c)
  "the bridges of the class C, each as (the method whose descriptor it has, the method that it calls)"
  (complete c)
  (when (eq (cls-bridges c) :none)
    (let* ((chain (super-chain (class-type c (cls-tparams c))))
           (classes (if (interface-p c) (list (car chain)) (remove-if #'interface-p chain :key #'ct-cls)))
           (out nil))
      (dolist (s (cdr chain))
        (let ((env (type-env s)))
          (dolist (m (cls-methods (ct-cls s)))
            (when (and (instance-method-p m) (inherited-p (mth-mods m) (mth-cls m) c))
              (let ((to (implementation m (mapcar (lambda (p) (erased p env)) (mth-params m)) classes))
                    (has (holder m classes out)))
                (when (and to
                           (or (null has) (eq (cdr has) m) (not (subclass-p (car has) (mth-cls to))))
                           (if (eq to m)
                               ;; a public method of a class that is not public, which reflection could not call
                               (and (not (eq (mth-cls m) c)) (mod-p :public (mth-mods m))
                                    (not (mod-p :final (mth-mods m))) (not (mod-p :abstract (mth-mods m)))
                                    (mod-p :public (cls-mods c)) (not (mod-p :public (cls-mods (mth-cls m)))))
                               (string/= (mdesc m) (mdesc to))))
                  (setq out (append out (list (list m to))))))))))
      (setf (cls-bridges c) out)))
  (cls-bridges c))

(defun bridge-member (c bridge)
  "the member of C for BRIDGE, one of (BRIDGES C)"
  (destructuring-bind (m to) bridge
    (let* ((own (eq (mth-cls to) c))
           (owner (if own ":self" (q (cls-desc (ct-cls (cls-super c)))))))
      (unless own (foreign-if-needed (cls-desc (ct-cls (cls-super c))) (mth-name to) (mdesc to)))
      (incf *nmethods*)
      (incf *nbodies*)
      (bridge-method (q (mth-name m)) (q (mdesc m)) (q (mdesc to))
                     (append (access (remove-if-not (lambda (x) (member x '(:public :protected))) (mth-mods to)))
                             (L ":bridge" ":synthetic"))
                     (cond ((not own) "dex-invoke-super")
                           ((interface-p c) "dex-invoke-interface")
                           (t "dex-invoke-virtual"))
                     owner
                     (not (assignable-p (mth-ret to) (mth-ret m)))))))
