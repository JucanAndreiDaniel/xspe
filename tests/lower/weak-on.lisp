;; SPDX-License-Identifier: GPL-3.0-or-later
;; the build of lower_weak: the weak-locks switch on (tests/lower/weak.lisp)
(in-package :core)
(defmodel build :family build :role :build :machine :test :mode :hle :features (:hle :weak-locks))
