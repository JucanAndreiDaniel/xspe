;;;; build.lisp - os_dos's build switches, whatever the tree's are: IA-32 with its bus and system level.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defmodel build :family build :role :build :features (:i386-bus :i386-sys))
