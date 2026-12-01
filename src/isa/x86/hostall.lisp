;;;; hostall.lisp - a build CPU with every feature, for machine-independent output.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Tests whose output must not depend on the machine that runs them pin it
;;;; with the znver4 cost model (tests/CMakeLists.txt; hostcpu.lisp); a build
;;;; whose CPU host is not x86 loads it too (src/isa/x86/files.cmake).

(in-package :isa.x86)

(defmodel host :family x86 :isa x86 :role :host :vendor "any" :cpu-family 0 :cpu-model 0 :march ""
  :source "all" :features :all)
