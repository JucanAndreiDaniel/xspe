;;;; defmb.lisp - MicroBlaze encodings (gen/opcodes.lisp) and DEFMB wrapper.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.microblaze)

(define-isa-encoding-table mb :isa microblaze :fields (ext delay) :feature ext :definer defmb :doc-name "MicroBlaze")
