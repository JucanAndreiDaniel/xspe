;;;; package.lisp - OS.NETBSD, and a package for each ISA's system (its calls' table).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.netbsd
  (:use :cl :core :lib :os.unix))

(defpackage :os.netbsd.x86-64 (:use :cl :core :lib :os.unix))
(defpackage :os.netbsd.a64 (:use :cl :core :lib :os.unix))
