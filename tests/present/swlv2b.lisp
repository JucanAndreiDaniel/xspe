;;;; swlv2b.lisp - LV2 build model for present_swlv2 (N64 picture budget with RSX).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defmodel build :family build :role :build :machine :n64 :mode :hle
  :platform :lv2 :picture-pixels 307200 :features (:gpu-rsx))
