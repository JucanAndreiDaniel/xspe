;;;; pkg.lisp - the package of os_dos, which the assembled programs (progs.lisp) and dos.lisp are in.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.dos.test
  (:use :cl :core :lib :isa.i386 :os.dos))
