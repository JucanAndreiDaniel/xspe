;;;; package.lisp - OS.LINUX, and a package for each of Linux's numberings (its calls' table).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.linux
  (:use :cl :core :lib :os.unix))

(defpackage :os.linux.x86-64 (:use :cl :core :lib :os.unix))
(defpackage :os.linux.i386 (:use :cl :core :lib :os.unix))
(defpackage :os.linux.arm (:use :cl :core :lib :os.unix))
(defpackage :os.linux.a64 (:use :cl :core :lib :os.unix))
(defpackage :os.linux.rv64 (:use :cl :core :lib :os.unix))
(defpackage :os.linux.ppc64 (:use :cl :core :lib :os.unix))
(defpackage :os.linux.o32 (:use :cl :core :lib :os.unix))
