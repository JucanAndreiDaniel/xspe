;;;; layout.lisp - the layouts of the structures that a service and a kit that calls it both read.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A layout is declared once. A service's body reads it by its constants (NAME-BYTES, NAME-FIELD-AT);
;;;; tools/horizon/hzgen.lisp makes a kit's C from the same form (HZ_LAYOUT). It holds the fields that someone reads
;;;; or writes, not each field of the structure.

(in-package :os.horizon.service)

(defmacro deflayout (name bytes &rest fields)
  "the structure NAME of BYTES bytes, with each FIELD as (name offset)"
  `(progn (defconstant ,(intern (format nil "~A-BYTES" name)) ,bytes)
          ,@(mapcar (lambda (f)
                      `(defconstant ,(intern (format nil "~A-~A-AT" name (first f))) ,(second f)))
                    fields)))

(defmacro defclient-string (name string)
  "a string that only a caller writes (HZ_STRING): no code here"
  (declare (ignore name string))
  '(progn))
