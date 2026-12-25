;;;; deflm32.lisp - LatticeMico32 encodings (gen/opcodes.lisp) and DEFLM32 wrapper.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.lm32)

(define-isa-encoding-table lm32 :fields (ext mnem) :feature ext :definer deflm32 :doc-name "LM32")
