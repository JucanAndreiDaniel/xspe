;;;; defor1k.lisp - OpenRISC 1000 encodings (gen/opcodes.lisp) and DEFOR1K wrapper.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.or1k)

(define-isa-encoding-table or1k :fields (ext mnem delay (also :quote t)) :feature ext :definer defor1k :doc-name "OR1K")
