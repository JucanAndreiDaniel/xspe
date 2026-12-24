;; A closure takes only the variables its body may reference, after its macros expand: what it takes is
;; shared with the form that bound it, and what it reaches through a macro is taken too
(defun call-it (f) (funcall f))
;; a closure that assigns a captured variable: the stack and another closure see it
(format t "setq ~S~%"
        (let ((n 1) (other 10))
          (let ((inc (lambda () (setq n (+ n other)))) (get (lambda () n)))
            (funcall inc) (funcall inc)
            (list n (funcall get) (progn (setq n 100) (funcall get))))))
;; nested closures sharing one variable, the inner one made inside the outer
(format t "nested ~S~%"
        (let ((count 0))
          (let ((make (lambda () (lambda () (incf count)))))
            (let ((a (funcall make)) (b (funcall make)))
              (funcall a) (funcall b) (funcall a)
              count))))
;; a variable the body names only through a global macro's expansion
(defmacro the-total () 'total)
(format t "global macro ~S~%" (let ((total 42) (unused 0)) (declare (ignore unused)) (call-it (lambda () (the-total)))))
;; through a local macro of the enclosing MACROLET, and through one the closure's own body defines
(format t "local macros ~S~%"
        (let ((x 5))
          (macrolet ((get-x () 'x))
            (list (call-it (lambda () (get-x)))
                  (call-it (lambda () (macrolet ((twice-x () '(* 2 x))) (twice-x))))))))
;; a LABELS function named like a global macro: its calls are calls, not expansions (this macro takes no
;; argument, so expanding one of them would be an error)
(defmacro shadowed () ''macro)
(format t "labels shadow ~S~%"
        (let ((k 3))
          (labels ((shadowed (a) (if (> a 0) (+ k (shadowed (- a 1))) 0)))
            (call-it (lambda () (shadowed 2))))))
;; the same LABELS inside a closure's body, where the closure's own walk meets it
(format t "labels inside ~S~%"
        (let ((k 4))
          (call-it (lambda () (labels ((shadowed (a) (if (> a 0) (+ k (shadowed (- a 1))) 0))) (shadowed 2))))))
;; LET*: a closure made between two bindings; one made after both sees both
(format t "let* ~S~%"
        (let* ((a 1) (f (lambda () a)) (b (+ a 1)) (g (lambda () (list a b))))
          (setq a 7)
          (list (funcall f) (funcall g) b)))
;; an inner binding shadows an outer one of the same name
(format t "shadowing ~S~%" (let ((v 'outer)) (let ((v 'inner)) (call-it (lambda () v)))))
;; backquote: what its unquotes evaluate is taken
(format t "backquote ~S~%" (let ((p 1) (q 2)) (call-it (lambda () `(p ,p q ,@(list q))))))
;; a closure made by a macro's expansion inside a closure: what the inner one needs, the outer one takes
(defmacro deferred (form) (list 'lambda nil form))
(format t "macro lambda ~S~%" (let ((w 9)) (funcall (call-it (lambda () (deferred (* w w)))))))
;; one binding per iteration, each closure its own
(format t "per iteration ~S~%" (mapcar #'funcall (let ((r nil)) (dotimes (i 3 (nreverse r)) (let ((j (* i 10))) (push (lambda () j) r))))))
;; kept closures over FLET, LABELS, same-name LET+FLET, nested FLET, and MACROLET survive a macro redefinition (epoch bump)
(defmacro epoch-bump (x) x)
(defun make-flet-kept (k)
  (flet ((helper (v) (+ v k)))
    (lambda (x) (helper x))))
(defun make-labels-kept (k)
  (labels ((evenp-k (n) (if (= n 0) k (oddp-k (- n 1))))
           (oddp-k (n) (if (= n 0) 0 (evenp-k (- n 1)))))
    (lambda (n) (evenp-k n))))
(defun make-lisp2-kept (v)
  (let ((same v))
    (flet ((same (d) (setq same (+ same d)) same))
      (lambda (d) (list same (same d) same)))))
(defun make-nested-flet-kept (k)
  (flet ((add-k (v) (+ v k)))
    (let ((mid (lambda () (lambda (x) (add-k x)))))
      (funcall mid))))
(defun make-macrolet-kept (k)
  (macrolet ((plus-k (v) `(+ ,v k)))
    (lambda (x) (plus-k x))))
(let ((f1 (make-flet-kept 10))
      (f2 (make-labels-kept 7))
      (f3 (make-lisp2-kept 3))
      (f4 (make-nested-flet-kept 20))
      (f5 (make-macrolet-kept 30)))
  (eval '(defmacro epoch-bump (x) x))
  (format t "epoch flet ~S~%" (funcall f1 5))
  (format t "epoch labels ~S~%" (list (funcall f2 4) (funcall f2 3)))
  (format t "epoch lisp2 ~S~%" (funcall f3 4))
  (format t "epoch nested flet ~S~%" (funcall f4 6))
  (format t "epoch macrolet ~S~%" (funcall f5 9)))
