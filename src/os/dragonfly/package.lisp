;;;; package.lisp - OS.DRAGONFLY, and the package of its x86-64 system (its calls' table).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.dragonfly
  (:use :cl :core :lib :os.unix))

(defpackage :os.dragonfly.x86-64 (:use :cl :core :lib :os.unix))
