;;;; bus.lisp - a machine's memory map under the PowerPC's loads, stores and fetches (XSPE_PPC_BUS).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after util.lisp (before any instruction body expands) when the
;;;; build's machine sets XSPE_PPC_BUS (files.cmake), as the MIPS models' bus
;;;; and AArch32's are (src/isa/mips/bus.lisp, src/isa/a32/bus.lisp): a
;;;; machine with devices in the address space and an address translation
;;;; of its own (the GameCube's registers at 0C000000h behind its BATs,
;;;; src/sys/gc/bus.lisp) routes every access of the CPU through functions
;;;; it defines again, instead of the flat guest memory of src/core/mem.lisp.
;;;; The memory (util.lisp's DEF-PPU-MEMORY) is declared again here with the
;;;; bus, so core's MEM and SET-MEM in the instructions become
;;;;
;;;;   (ppc-bus-read8 ea) .. (ppc-bus-read64 ea)       -> the value, in the model's byte order
;;;;   (ppc-bus-write8 ea v) .. (ppc-bus-write64 ea v)
;;;;
;;;; and, in a model with VMX (its quadword loads and stores), ppc-bus-read128 and ppc-bus-write128
;;;;
;;;; with EA the effective address (the machine translates it), and the step's
;;;; fetch (exec.lisp's PPU-FETCH, which reads *PPC-BUS*) becomes
;;;;
;;;;   (ppc-bus-fetch32 ea)                             -> the instruction word
;;;;
;;;; which is the 32-bit read until the machine defines it again (the 750
;;;; translates a fetch through its IBATs and data through its DBATs). The
;;;; 64-bit model cellhv (:oea64) takes its addresses whole, 64 bits (its
;;;; XLEN), and its machine translates each access with ppc64-translate
;;;; (slb.lisp). The
;;;; definitions (core's DEFBUS, src/core/bus.lisp) are the flat memory
;;;; (what a build without the bus has, so the ISA's tests print the same
;;;; with it), declared notinline: the machine's own, loaded later, are the
;;;; ones ECL calls and ctil lowers (docs/lisp.md, "Packages"). A build without XSPE_PPC_BUS does not load
;;;; this file: the semantics read the core memory directly, which is what
;;;; isel's tiles match. A 32-bit model's (gekko's) addresses are 32 bits; a 64-bit
;;;; model's (cellhv's) are 64 bits, the model's XLEN.

(in-package :isa.ppc)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (setq *ppc-bus* t))

;; the flat memory in the model's byte order, and an instruction fetch the 32-bit read, for a
;; machine that does not tell them apart; the memory again, through the bus: (mem 32 a) is
;; (ppc-bus-read32 (wrap 32 a)). The address is the model's GPR width (a macro: the model is the
;; build's, known when this file loads)
(defmacro def-ppc-bus ()
  `(defbus ppc-bus ppu :order (model-value :endian) :addr-width ,(ppu-xlen)
     :sizes ,(if (ppu-model-has :vmx) '(8 16 32 64 128) '(8 16 32 64)) :fetch 32 :defmem nil))
(def-ppc-bus)

;; atomic compare-and-swap through the machine's bus (XSPE_THREADS_HOST / :ppc-cas on :oea64);
;; defaults to flat guest memory until the machine defines them again (sys/ps3/hw/cpu.lisp)
(declaim (notinline ppc-bus-cas32 ppc-bus-cas64))
(defun ppc-bus-cas32 (a old new)
  (declare (type (unsigned-byte 64) a) (type (unsigned-byte 32) old new))
  (mem-cas 32 (wrap 32 a) old new :big))
(defun ppc-bus-cas64 (a old new)
  (declare (type (unsigned-byte 64) a old new))
  (mem-cas 64 (wrap 32 a) old new :big))
