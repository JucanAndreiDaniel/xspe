;;;; mariko.lisp - Nintendo Switch Mariko (HAC-001(-01) / Lite / OLED, T210B01) hardware revision model.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 2019+ Switch hardware revision ("Mariko" / Iowa / Hoag / Aula, Tegra X1+ T210B01).
;;;; Hardware revision and SoC identity from [SWITCHBREW] "Hardware" / "Package1";
;;;; clock ceilings, DRAM capacity and LPDDR4X details *(unverified: from memory)*
;;;; until checked against a pinned Switchbrew revision.

(in-package :sys.nx)

(defmodel mariko :family nx :role :machine
  :doc "Nintendo Switch Mariko (HAC-001(-01)): Tegra X1+ T210B01, 4 GiB LPDDR4X"
  :soc :t210b01
  :features (:tegra-x1-plus :t210b01 :lpddr4x :low-power-soc)
  :dram-mib 4096
  :cpu-max-mhz 1785
  :gpu-docked-mhz 768
  :gpu-handheld-mhz 460)
