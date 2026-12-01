;; &environment and MACROEXPAND-1's environment argument: a macro reads a
;; local macro of its call site (as core's WITH-ISA forms do), and one form
;; shared by two MACROLETs expands in each (the expansion cache is per form
;; and local macros)

(defmacro %ctx () ''none)
(defmacro which (&environment env) (macroexpand-1 '(%ctx) env))
(defmacro shared () '(which))          ; the same (which) cons at every use

(defun f ()
  (list (macrolet ((%ctx () ''a)) (shared))
        (macrolet ((%ctx () ''b)) (shared))
        (shared)))

(print (f))
(print (f))
(print (macroexpand-1 '(%ctx)))
