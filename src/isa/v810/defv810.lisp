;;;; defv810.lisp - NEC V810 / VUE encodings (gen/opcodes.lisp) and DEFV810 wrapper.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.v810)

(define-isa-encoding-table v810 :fields (ext mnem (len :default 2)) :feature ext :accessors ((v810-len len)) :definer defv810 :doc-name "V810")
