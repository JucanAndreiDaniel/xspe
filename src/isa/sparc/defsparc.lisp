;;;; defsparc.lisp - SPARC encodings (gen/opcodes.lisp) and DEFSPARC wrapper.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.sparc)

(define-isa-encoding-table sparc :fields (ext mnem delay) :feature ext :definer defsparc :doc-name "SPARC")
