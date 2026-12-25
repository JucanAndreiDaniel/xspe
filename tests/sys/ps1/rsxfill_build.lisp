;;;; rsxfill_build.lisp - RSX build model for ps1_rsxfill (exercises :gpu-rsx gpu-draw/gpu-block in show.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defmodel build :family build :role :build :machine :ps1 :mode :hle
  :platform :lv2 :picture-pixels 524288 :features (:gpu-rsx))
