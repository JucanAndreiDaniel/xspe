;;;; defa.lisp - A64 encodings (generated, gen/enc.lisp) and DEFA64, an instruction's semantics on its encoding.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; tools/sailscaf --a64 writes gen/enc.lisp from the decode clauses of
;;;; ScarletNX's a64.sail, one line per encoding:
;;;;
;;;;   (defa64enc add-addsub-imm-64 "100100010 sh:1 imm12:12 rn:5 rd:5" :sail "decode_add_...")
;;;;
;;;; The clause's fixed bits, and the fields it slices, by the Sail's names
;;;; (the Arm ARM's) in lower case. A free sf gives two encodings, -32 and
;;;; -64. DEFA64 takes the encoding from the table; DEFA64W writes both
;;;; widths of one body, W the width in it.

(in-package :isa.a64)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *a64-encodings* nil "((name encoding sail) ...), the last defined first")

  (defun a64-encoding (name)
    (or (second (assoc name *a64-encodings*))
        (error "no A64 encoding ~S in src/isa/a64/gen" name)))

  (defun a64-encodings () (reverse *a64-encodings*)))

(defmacro defa64enc (name encoding &key sail)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *a64-encodings* (cons (list ',name ,encoding ,sail)
                                 (remove ',name *a64-encodings* :key #'first)))
     ',name))

(defmacro defa64 (name &rest options-and-body)
  `(definsn a64 ,name ,(a64-encoding name) ,@options-and-body))

;; (defa64w base (w) body...): base-32 and base-64, W replaced by 32 and 64
(defmacro defa64w (base (w) &rest body)
  (flet ((one (width)
           (let ((name (intern (format nil "~A-~D" (symbol-name base) width) (symbol-package base))))
             `(defa64 ,name (:doc ,(string-downcase (symbol-name name))) ,@(subst width w body)))))
    `(progn ,(one 32) ,(one 64))))
