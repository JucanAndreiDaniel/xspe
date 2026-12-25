;;;; errata.lisp - known faults and performance quirks for Intel i915 GPU models (docs/errata.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.i915)

(deferrata gen9-wc-readback
  :models (kbl cfl)
  :steppings :all
  :driver "i915"
  :kernel "Linux 6.18"
  :blame :chip
  :worst :slow
  :what "CPU reads through a write-combined GEM map bypass cache (~100 ns/word: 65,536 words in 6 ms WC vs 0.06 ms cached)"
  :source (:run :date "2026-12-23"
                :card "Intel HD Graphics 620 (KBL GT2, 8086:5921)"
                :program "i915 presenter readback (#4268)")
  :test "i915_frame_hw"
  :needs-card t
  :effect (:price :key :wc-read-factor :cost 100 :unit :x-cached :baseline 1))
