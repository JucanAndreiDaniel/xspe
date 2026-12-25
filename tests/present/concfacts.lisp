;;;; concfacts.lisp - synthetic :platform :unix build model WITHOUT :threads-host (e.g. GC/PS1/PS2/GBA on PC).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defmodel build :family build :role :build :machine :gc :mode :hle
  :platform :unix :os :unix :features (:hle))
