;;;; deffrv.lisp - FR-V generated encodings (gen/opcodes.lisp) and DEFFRV wrapper.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.frv)

(define-isa-encoding-table frv :fields ((ext :default :base) (mnem :default "")) :feature ext :definer deffrv :doc-name "FR-V")
