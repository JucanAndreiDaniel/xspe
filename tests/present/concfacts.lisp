;;;; concfacts.lisp - synthetic :platform :unix build model WITHOUT :threads-host (e.g. GC/PS1/PS2/GBA on PC)
;;;; plus an explicit 'kit concplan host profile so pconc-populate-build exercises the kit-host path.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defmodel build :family build :role :build :machine :gc :mode :hle
  :platform :unix :os :unix :features (:hle))

(define-conc-host kit
  :clusters ((0 :cores 4 :smt 2 :clock-mhz 4200 :l3-kib 16384 :capacity 1024))
  :affinity t
  :handoff-ns 2700 :handoff-p99-ns 6500
  :kernel-wait-ns 1400 :mux-late-ns 25000 :mux-p99-ns 90000
  :fiber-switch-ns 25 :spin-turn-ns 12 :mwait-turn-ns 0
  :weak-cas-ns 15 :futex-wake-ns 1400 :oversub-penalty-ns 15000)
