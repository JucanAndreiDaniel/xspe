;;;; gpbuild.lisp - build model with :guest-profile on (for core_guestprof).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defmodel build :family build :role :build :machine :toy :features (:guest-profile))
