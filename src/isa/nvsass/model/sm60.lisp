;;;; model/sm60.lisp - NVIDIA Pascal GP100 shader ISA model (SM60, GP100)
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.nvsass)

(defmodel sm60 :family nvsass :isa nvsass :role :gpu
  :doc "NVIDIA Pascal GP100 shader ISA (SM60): 64-bit instructions with control words, no uniform datapath, DocumentSASS SIDL encodings"
  :word-bits 64
  :features (:control-words :predicate-guards :fp64)
  :sm "sm_60"
  :arch :pascal
  :insn-bits 64
  :gpr-count 255
  :pred-count 7
  :ugpr-count 0
  :upred-count 0
  :warp-size 32
  :cost-model nil)
