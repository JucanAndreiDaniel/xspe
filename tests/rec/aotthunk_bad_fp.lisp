;;;; aotthunk_bad_fp.lisp - plan-abi-bridge refuses a float register cycle when only integer :scratch is given.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors

(in-package :core)

(defabi fp-cyc-a :isa a64 :word-bits 64 :align 16 :sp "SP" :link "X30"
  :args (:int ("X0") :float ("V0" "V1")) :results (:int ("X0") :float ("V0")))
(defabi fp-cyc-b :isa a64 :word-bits 64 :align 16 :sp "SP" :link "X30"
  :args (:int ("X0") :float ("V1" "V0")) :results (:int ("X0") :float ("V0")))

(format t "float cycle without float-scratch:~%")
(plan-abi-bridge 'fp-cyc-a 'fp-cyc-b '(:double :double) :scratch 11)
