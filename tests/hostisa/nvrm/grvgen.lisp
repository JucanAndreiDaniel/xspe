;;;; grvgen.lisp - the GRV compiler of the loaded nvsass model, by what the kernel generators need of it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(defun gen-pascal-p () (isa.nvsass:nvsass-model-case ((:sm60 :sm61) t) (t nil)))
(defun gen-sym (fmt) (find-symbol (format nil fmt (if (gen-pascal-p) "GRVSM6X" "GRVSM89")) :isel))
(defun gen-expanded () (symbol-value (gen-sym "*~A-EXPANDED*")))
(defun gen-fn (name)
  "NAME (nvrm-hw-...) for SM75 and later, NAME with 61 after its -hw for Pascal"
  (let ((i (search "-hw-" name)))
    (if (gen-pascal-p) (concatenate 'string (subseq name 0 (+ i 3)) "61" (subseq name (+ i 3))) name)))
(defun gen-compile (what)
  "Compile the current graph -> (values bytes length gprs); WHAT names it in the error."
  (let* ((buf (make-array 16384 :element-type '(unsigned-byte 8) :initial-element 0))
         (len (funcall (gen-sym "~A-COMPILE-BYTES") buf 0)))
    (when (= len 0) (error "~A compile failed: why ~D" what (funcall (gen-sym "~A-WHY-CODE"))))
    (values buf len (funcall (gen-sym "~A-GPR-COUNT")))))
