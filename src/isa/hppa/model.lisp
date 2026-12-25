;;;; model.lisp - PA-RISC (HPPA) CPU models: 32-bit PA-RISC 1.1 and 64-bit PA-RISC 2.0 on one description.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each model is a defmodel (model/<name>.lisp) and its own ISA on the one
;;;; state (HPPA). The build loads the models of XSPE_HPPA_MODELS (hppa32 and
;;;; hppa64 by default). Model properties are resolved at transpile time so
;;;; PA-RISC 1.1 vs 2.0 differences cost nothing at run time:
;;;;
;;;;   :is-pa20     T for PA-RISC 2.0 (hppa64), NIL for PA-RISC 1.1 (hppa32)
;;;;   :addr-bits   32 or 64
;;;;   :features    (:pa20) on hppa64, () on hppa32

(in-package :isa.hppa)

(define-isa-model-accessors hppa)
