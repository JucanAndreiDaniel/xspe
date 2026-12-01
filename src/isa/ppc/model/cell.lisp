;;;; cell.lisp - the PowerPC model of the Cell Broadband Engine's PPU (the PS3's).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 64-bit PowerPC (PowerISA 2.02) with VMX, as a PS3 runs it, big-endian.
;;;; Its implementation-specific behaviour, each as seen on a PS3:
;;;;   :estimate-tables  fres and frsqrte are table lookups (fpu.lisp)
;;;;   :fctiw-sext       fctiw/fctiwz sign-extend the word into the high word,
;;;;                     which Book I leaves undefined (ps3autotests
;;;;                     ppu_float_conversion)
;;;;   :vmx-left-right   the Cell's VMX loads and stores lvlx, lvrx, stvlx,
;;;;                     stvrx (and their LRU forms), vmx.lisp
;;;; and its sizes: a 128-byte cache line (dcbz) and reservation granule
;;;; (lwarx/stwcx.), a 79.8 MHz timebase (the unix resolute's host-timebase).

(in-package :isa.ppc)

(defmodel cell :family ppc :isa ppu
  :doc "Cell Broadband Engine PPU: 64-bit PowerPC (PowerISA 2.02) with VMX"
  :endian :big
  :features (:estimate-tables :fctiw-sext :vmx-left-right)
  :cache-line 128
  :reservation 128
  :timebase-hz 79800000)
