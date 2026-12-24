;;;; wire.lisp - where each field of an IPC message lies, for both sides of one.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The wire format is Switchbrew's "IPC Marshalling" ([SWITCHBREW]). The kernel that answers a guest reads a message
;;;; with these (hipc.lisp); a kit that runs on Horizon writes one with them (tools/horizon/hzgen.lisp makes its C
;;;; from this file). A field is (name position width), a bit position in its word.
;;;;
;;;;   word 0, word 1    the message's header
;;;;   special           the special header
;;;;   x0                an X (send static) descriptor's word 0; word 1 is the address's low 32 bits
;;;;   map2              an A, B or W descriptor's word 2; word 0 is the size's low 32 bits, word 1 the address's
;;;;   c1                a C (receive list) entry's word 1; word 0 is the address's low 32 bits

(in-package :os.horizon.ipc)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *wire-fields*
    '((:type 0 16) (:nx 16 4) (:na 20 4) (:nb 24 4) (:nw 28 4)                                  ; word 0
      (:ndata 0 10) (:cmode 10 4) (:rloff 20 11) (:special 31 1)                                ; word 1
      (:pid 0 1) (:ncopy 1 4) (:nmove 5 4)                                                      ; special
      (:x-index-low 0 6) (:x-addr36 6 3) (:x-index-high 9 3) (:x-addr32 12 4) (:x-size 16 16)   ; x0
      (:map-flags 0 2) (:map-addr36 2 22) (:map-size32 24 4) (:map-addr32 28 4)                 ; map2
      (:c-addr32 0 16) (:c-size 16 16))                                                         ; c1
    "(name position width) of each field of a message")

  (defun wire-field (name)
    (or (assoc name *wire-fields*) (error "IPC: no wire field ~S" name))))

(defmacro wire-get (name word)
  "the field NAME of WORD"
  (let ((f (wire-field name)))
    `(ldb (byte ,(third f) ,(second f)) ,word)))

(defmacro wire-put (name value)
  "VALUE, which fits the field NAME, at the field's place"
  (let ((f (wire-field name)))
    `(ash ,value ,(second f))))

;; the message buffer's bytes, a thread's and the server's: the data and every reply fit in it
(defconstant +msg-size+ #x100)

;; the CMIF headers' magic ("SFCI", "SFCO") and the message types that a client sends
(defconstant +sfci+ #x49434653)
(defconstant +sfco+ #x4F434653)
(defconstant +type-close+ 2)
(defconstant +type-request+ 4)
