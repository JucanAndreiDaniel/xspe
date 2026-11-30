;;;; bus.lisp - a machine's memory map under the MIPS models' loads, stores and fetches (LPS3_MIPS_BUS).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded right after state.lisp when the build's machine sets
;;;; LPS3_MIPS_BUS (src/isa/mips/files.cmake): a machine with devices in
;;;; the address space (the PS1's I/O at 1F801000h, its RAM mirrors and
;;;; scratchpad [PSXSPX] "Memory Map") routes every access of the models
;;;; through functions it defines again, instead of the flat guest memory
;;;; of src/core/mem.lisp. MIPS-LOAD and MIPS-STORE (state.lisp) are
;;;; redefined here, before any DEFMIPS body expands them, to
;;;;
;;;;   (mips-bus-read8 a) .. (mips-bus-read128 a)     -> the value, little-endian
;;;;   (mips-bus-write8 a v) .. (mips-bus-write128 a v)
;;;;
;;;; whose definitions below are the flat memory (what a build without a
;;;; bus has, so the ISA's tests print the same with it). They are declared
;;;; notinline: the machine's own definitions, loaded later, are the ones
;;;; ECL calls and ctil lowers (docs/lisp.md, "Packages"). The machine raises
;;;; a bus error by leaving +exc-ibe+ or +exc-dbe+ in mips-exc of the CPU
;;;; it runs (state.lisp).
;;;;
;;;; A build without LPS3_MIPS_BUS does not load this file: the semantics
;;;; then read (mem-read n a) directly, which is what isel's tiles match.

(in-package :isa.mips)

(declaim (notinline mips-bus-read8 mips-bus-read16 mips-bus-read32 mips-bus-read64 mips-bus-read128
                    mips-bus-write8 mips-bus-write16 mips-bus-write32 mips-bus-write64 mips-bus-write128))

(defun mips-bus-read8 (a) (declare (type u32 a)) (mem-read 8 a))
(defun mips-bus-read16 (a) (declare (type u32 a)) (bswap 16 (mem-read 16 a)))
(defun mips-bus-read32 (a) (declare (type u32 a)) (bswap 32 (mem-read 32 a)))
(defun mips-bus-read64 (a) (declare (type u32 a)) (bswap 64 (mem-read 64 a)))
(defun mips-bus-read128 (a) (declare (type u32 a)) (bswap 128 (mem-read 128 a)))

(defun mips-bus-write8 (a v) (declare (type u32 a) (type u8 v)) (mem-write 8 a v) nil)
(defun mips-bus-write16 (a v) (declare (type u32 a) (type u16 v)) (mem-write 16 a (bswap 16 v)) nil)
(defun mips-bus-write32 (a v) (declare (type u32 a) (type u32 v)) (mem-write 32 a (bswap 32 v)) nil)
(defun mips-bus-write64 (a v) (declare (type u32 a) (type u64 v)) (mem-write 64 a (bswap 64 v)) nil)
(defun mips-bus-write128 (a v) (declare (type u32 a) (type u128 v)) (mem-write 128 a (bswap 128 v)) nil)

;; N-bit little-endian accesses at address A (modulo 2^32), through the bus
(defmacro mips-load (n a)
  `(,(ecase n (8 'mips-bus-read8) (16 'mips-bus-read16) (32 'mips-bus-read32)
              (64 'mips-bus-read64) (128 'mips-bus-read128))
    (wrap 32 ,a)))
(defmacro mips-store (n a v)
  `(,(ecase n (8 'mips-bus-write8) (16 'mips-bus-write16) (32 'mips-bus-write32)
              (64 'mips-bus-write64) (128 'mips-bus-write128))
    (wrap 32 ,a) (wrap ,n ,v)))
