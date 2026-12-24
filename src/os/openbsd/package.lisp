;;;; package.lisp - OS.OPENBSD, and a package for each ISA's system (its calls' table).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.openbsd
  (:use :cl :core :lib :os.unix))

(defpackage :os.openbsd.x86-64 (:use :cl :core :lib :os.unix))
(defpackage :os.openbsd.a64 (:use :cl :core :lib :os.unix))
