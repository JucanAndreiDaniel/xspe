;;;; model.lisp - Renesas RX CPU models: RXv1, RXv2, and RXv3 on one description.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each model is a defmodel (model/<name>.lisp) and its own ISA on the single
;;;; RX state (XSPE_RX_MODELS loads rxv1, rxv2, and rxv3 by default):
;;;;
;;;;   :version    1 (RXv1), 2 (RXv2), 3 (RXv3)
;;;;   :features   () on rxv1, (:rxv2) on rxv2, (:rxv2 :rxv3) on rxv3

(in-package :isa.rx)

(define-isa-model-accessors rx)
