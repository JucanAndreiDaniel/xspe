;;;; package.lisp - the OS.DOS package: MS-DOS's INT 20h, 21h and 27h.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.dos
  (:use :cl :core :lib)
  (:export
    ;; the declarations (svc.lisp) and the numbers that other layers share (codes.lisp)
    #:defsvc-decl #:*svc-decls* #:svc-decl #:svc-decl-by-name #:svc-arg #:int21-number
    #:+err-invalid-function+ #:+err-file-not-found+ #:+err-path-not-found+ #:+err-too-many-open-files+
    #:+err-access-denied+ #:+err-invalid-handle+ #:+err-arena-trashed+ #:+err-not-enough-memory+
    #:+err-invalid-block+ #:+err-bad-environment+ #:+err-bad-format+ #:+err-invalid-access+
    #:+err-invalid-drive+ #:+err-current-directory+ #:+err-no-more-files+
    #:+err-file-exists+ #:+string-end+
    ;; what a board defines (state.lisp)
    #:dos-hw-putc #:dos-hw-getc #:dos-hw-time #:dos-hw-date
    #:dos-fs-open #:dos-fs-close #:dos-fs-read #:dos-fs-write #:dos-fs-seek #:dos-fs-size #:dos-fs-unlink
    #:dos-fs-rename #:dos-fs-mkdir #:dos-fs-rmdir #:dos-fs-entry
    ;; what a board calls
    #:dos-boot #:dos-exec-root #:dos-int #:dos-reg #:dos-set-reg #:dos-lin #:dos-peek8 #:dos-peek16 #:dos-poke8
    #:dos-poke16 #:*dos-psp* #:*dos-exit-code* #:*dos-trap-seg*
    #:+ax+ #:+bx+ #:+cx+ #:+dx+ #:+si+ #:+di+ #:+bp+ #:+ds+ #:+es+ #:+ss+ #:+sp+ #:+cs+ #:+ip+ #:+flags+
    #:+dos-iret+ #:+dos-go+ #:+dos-over+ #:+dos-wait+ #:+dos-trap-bytes+
    ;; the binding to IA-32 (i386.lisp)
    #:dos-i386-boot #:dos-i386-step #:dos-i386-load))
