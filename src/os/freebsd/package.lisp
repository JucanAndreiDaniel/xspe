;;;; package.lisp - OS.FREEBSD, and a package for each ISA's system (its calls' table).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.freebsd
  (:use :cl :core :lib :os.unix))

(defpackage :os.freebsd.x86-64 (:use :cl :core :lib :os.unix))
(defpackage :os.freebsd.a64 (:use :cl :core :lib :os.unix))
