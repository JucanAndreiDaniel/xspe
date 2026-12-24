;;;; agc.lisp - the AGC Block II as an isel host: its tiles, from the DEFAGC semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/agc (docs/isa.md, "As a host"), made by host-acc.lisp: A is a fixed register.
;;;; The word at K is a call of AGC-READ in a tile's body. A channel read (READ, RAND, ROR, RXOR) is I/O, not
;;;; a value: no tile. "Set c(K) = b(K), re-editing" ([M9]) changes nothing outside the editing registers
;;;; 0020-0023: there the tile is undefined, and the cover takes it only where K is known to be another.

(in-package :isel)

(define-fixed-host agc
  :isa 'isa.agc:agc
  :registers ((:a isa.agc::a))
  :functions ((isa.agc:agc-read 16) (isa.agc::add1c 16) (isa.agc::neg16 16) (isa.agc::correct 16)
              (isa.agc::ovf16 16))
  ;; the count of the MCTs and the extracode switch's reset are the step's
  :beside ((isa.agc:agc-mct) (isa.agc:agc-ext))
  :rewrites ((isa.agc:agc-write isa.agc:agc-read 16 19))
  ;; an extracode runs after an EXTEND, 1 MCT more
  :before (lambda (op) (and (isa.agc:agc-op-extra (find op (isa.agc:agc-ops) :key #'isa.agc:agc-op-name))
                            '((isa.agc::extend))))
  :cost (lambda (model op)
          (declare (ignore model))
          (let ((o (find op (isa.agc:agc-ops) :key #'isa.agc:agc-op-name)))
            (+ (isa.agc:agc-op-mct o) (if (isa.agc:agc-op-extra o) 1 0)))))
