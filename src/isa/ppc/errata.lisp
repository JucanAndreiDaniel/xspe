;;;; errata.lisp - known faults and measured microarchitecture penalties for PowerPC models (docs/errata.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ppc)

(deferrata cell-ppu-lhs-stall
  :models (cell cellhv)
  :steppings :all
  :blame :chip
  :worst :slow
  :what "store-to-load hit on the same word (stw then lwz) has no forwarding and stalls until the store retires (64 cycles same word vs 3 cycles other line)"
  :source (:both (:doc "[CBEPH] (PPE Execution Pipeline, LHS: 40 cycles)")
                 (:run :date "2026-12-22"
                       :card "Cell BE PPU (PS3)"
                       :program "Amberlith PPU LHS probe (#4282)"))
  :test "amberlith_ppu_lhs"
  :needs-card t
  :effect (:price :key :lhs-stall-cycles :cost 64 :unit :cycle :baseline 3))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun ppc-lhs-stall-cycles (&optional (model (isa-model 'ppu nil)))
    "measured LHS store-to-load stall penalty for MODEL, derived from its errata row (fallback 0)"
    (model-price-with-errata model :lhs-stall-cycles 0)))
