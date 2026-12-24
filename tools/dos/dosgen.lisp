;;;; dosgen.lisp - the assembler include by which a program on DOS makes its calls, from src/os/dos's declarations.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; ctil --eval over core, lib, XSPE_DOS_DECLS (src/os/dos/decls.cmake) and this file writes it to standard output
;;;; (tools/isagen/buildgen.cmake): GNU assembler text for 16-bit code. For each served INT 21h function,
;;;; DOS_<NAME>, its number, and the macro dos_<name>, which makes the call with the registers already set (named in
;;;; the comment); for each error code, DOS_ERR_<NAME>.

(defpackage :os.dos.gen
  (:use :cl))

(in-package :os.dos.gen)

(defun c-name (symbol)
  (substitute #\_ #\- (string-downcase (subseq (symbol-name symbol) 4))))

(format t "/* made by tools/dos/dosgen.lisp from src/os/dos: do not edit */~%")
(dolist (e '(os.dos:+err-invalid-function+ os.dos:+err-file-not-found+ os.dos:+err-path-not-found+
             os.dos:+err-too-many-open-files+ os.dos:+err-access-denied+ os.dos:+err-invalid-handle+
             os.dos:+err-arena-trashed+ os.dos:+err-not-enough-memory+ os.dos:+err-invalid-block+
             os.dos:+err-bad-environment+ os.dos:+err-bad-format+ os.dos:+err-invalid-access+
             os.dos:+err-file-exists+
             os.dos:+err-invalid-drive+ os.dos:+err-current-directory+ os.dos:+err-no-more-files+))
  (let ((n (symbol-name e)))
    (format t ".set DOS_~A, ~D~%" (substitute #\_ #\- (subseq n 1 (1- (length n)))) (symbol-value e))))

(dolist (d os.dos:*svc-decls*)
  (unless (getf (fourth d) :refused)
    (let ((ah (logand (first d) 255))
          (name (c-name (second d))))
      (format t "~%.set DOS_~:@(~A~), 0x~2,'0X~%" name ah)
      (format t "~@[/* ~{~(~A~)~^ ~} */~%~]" (getf (fourth d) :args))
      (format t ".macro dos_~A~%	movb $0x~2,'0X, %ah~%	int $0x21~%.endm~%" name ah))))
