;;;; model/sm61.lisp - NVIDIA Pascal GP10x shader ISA model (SM61, GP102..GP108)
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.nvsass)

(defmodel sm61 :family nvsass :isa nvsass :role :gpu
  :doc "NVIDIA Pascal GP10x shader ISA (SM61): 64-bit instructions with control words, no uniform datapath, DocumentSASS SIDL encodings"
  :word-bits 64
  :features (:control-words :predicate-guards)
  :sm "sm_61"
  :arch :pascal
  :insn-bits 64
  :gpr-count 255
  :pred-count 7
  :ugpr-count 0
  :upred-count 0
  :warp-size 32
  :cost-model nil)
