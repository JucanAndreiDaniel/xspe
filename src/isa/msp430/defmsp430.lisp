;;;; defmsp430.lisp - MSP430/MSP430X encodings (gen/opcodes.lisp) and DEFMSP430 wrapper.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.msp430)

(define-isa-encoding-table msp430 :fields (ext mnem) :feature ext :definer defmsp430 :doc-name "MSP430")
