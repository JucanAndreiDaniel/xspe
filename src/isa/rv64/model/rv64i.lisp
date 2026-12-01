;;;; rv64i.lisp - the RISC-V model RV64I: the base integer ISA alone.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A RISC-V model is the set of extensions it implements ([RVUNPRIV] ch. 1,
;;;; "RISC-V ISA Overview"), one feature each, named as riscv-opcodes names
;;;; the extension without its rv/rv64 prefix (:i, :m, :a, :f, :d, :zicsr,
;;;; :zifencei). DEFRV (defrv.lisp) defines an instruction only when the
;;;; build's model has its extension. The build loads one model
;;;; (XSPE_RV64_MODEL, src/isa/rv64/files.cmake).

(in-package :isa.rv64)

(defmodel rv64i :family rv64 :isa rv64
  :doc "RV64I: the 64-bit base integer instruction set"
  :features (:i))
