;;;; erista.lisp - Nintendo Switch Erista (HAC-001, Tegra X1 T210) hardware revision model.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Original 2017 Switch hardware revision ("Erista" / Icosa, Tegra X1 T210).
;;;; Hardware revision and SoC identity from [SWITCHBREW] "Hardware" / "Package1"
;;;; and [T210TRM]; clock ceilings, DRAM capacity and LPDDR4 details
;;;; *(unverified: from memory)* until checked against a pinned Switchbrew revision.

(in-package :sys.nx)

(defmodel erista :family nx :role :machine
  :doc "Nintendo Switch Erista (HAC-001): Tegra X1 T210, 4 GiB LPDDR4"
  :soc :t210
  :features (:tegra-x1 :t210 :rcm-bug :lpddr4)
  :dram-mib 4096
  :cpu-max-mhz 1785
  :gpu-docked-mhz 768
  :gpu-handheld-mhz 384)
