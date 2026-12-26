;;;; ppc64le.lisp - a generic 64-bit little-endian PowerPC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; PowerISA in little-endian mode, as POWER8 and later run Linux's ppc64le:
;;;; data accesses and instruction fetches are little-endian ([PPCISA] Book I
;;;; 1.10, Book III MSR[LE], here fixed at build time). None of the Cell's
;;;; implementation choices: fres and frsqrte give the IEEE quotients (no
;;;; estimate tables), fctiw leaves the high word 0, and lvlx, lvrx, stvlx
;;;; and stvrx are not defined. Its sizes are POWER8's and POWER9's: a
;;;; 128-byte cache line and reservation granule, a 512 MHz timebase. VMX
;;;; keeps the big-endian element numbering until a little-endian one is
;;;; written (docs/norm.md, topic 8). Its registers are 64-bit, and it has
;;;; the 64-bit instructions, VMX, fsqrt and PowerISA 2.07 quadword atomics
;;;; (:xlen 64, :ppc64 :vmx :fsqrt :isa207).

(in-package :isa.ppc)

(defmodel ppc64le :family ppc :isa ppu
  :doc "a generic 64-bit little-endian PowerPC (PowerISA, POWER8 and later)"
  :endian :little
  :xlen 64
  :features (:ppc64 :vmx :fsqrt :isa207)
  :cache-line 128
  :reservation 128
  :timebase-hz 512000000)
