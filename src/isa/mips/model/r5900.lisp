;;;; r5900.lisp - the MIPS model of the PS2's Emotion Engine core, the R5900.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; MIPS III (64-bit registers) with parts of MIPS IV and the EE's own
;;;; instructions, little-endian [EEUM] [EECORE]. Its features:
;;;;   :mmi         128-bit GPRs and the multimedia instructions (gprhi)
;;;;   :pipe1       the second multiply/divide pipeline, hi1/lo1 (mult1 ...)
;;;;   :fpu-single  coprocessor 1 is a single-precision FPU, not IEEE 754
;;;;                exactly (no NaN, infinities or denormals) [EEUM] ch. 8
;;;;   :vu0         coprocessor 2 is VU0 in macro mode [VUUM]
;;;; and no load delay slot (loads interlock).

(in-package :isa.mips)

(defmodel r5900 :family mips
  :doc "Toshiba/Sony R5900, the PS2's Emotion Engine core: MIPS III + EE (MMI, VU0 macro)"
  :level 3
  :xlen 64
  :features (:mmi :pipe1 :fpu-single :vu0))
(defisa r5900 :width 32 :endian :little :state mips :doc "MIPS, the model r5900")
