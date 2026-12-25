;;;; package.lisp - the DEV.IO.PL061 package: ARM PrimeCell PL061 8-bit GPIO controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.io.pl061
  (:use :cl :core :lib :dev)
  (:export
    #:pl061 #:make-pl061 #:pl061-reset #:pl061-read #:pl061-write
    #:pl061-set-pins #:pl061-get-pins))
