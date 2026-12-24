;;;; codes.lisp - DOS's error codes, returned in AX with CF set [MSDOS] v4.0/src/INC/ERROR.INC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :os.dos)

(defconstant +err-invalid-function+ 1)
(defconstant +err-file-not-found+ 2)
(defconstant +err-path-not-found+ 3)
(defconstant +err-too-many-open-files+ 4)
(defconstant +err-access-denied+ 5)
(defconstant +err-invalid-handle+ 6)
(defconstant +err-arena-trashed+ 7)
(defconstant +err-not-enough-memory+ 8)
(defconstant +err-invalid-block+ 9)
(defconstant +err-bad-environment+ 10)
(defconstant +err-bad-format+ 11)
(defconstant +err-invalid-access+ 12)
(defconstant +err-invalid-drive+ 15)
(defconstant +err-current-directory+ 16)   ; RMDir of the current directory
(defconstant +err-no-more-files+ 18)
(defconstant +err-file-exists+ 80)

(defconstant +string-end+ #x24)         ; AH=09h's string ends with "$"
