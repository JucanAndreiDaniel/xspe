;;;; enc.lisp - the CDC 60-bit host role's encoders: an instruction's 30 bits at run time, from the same encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (M-enc/NAME field ...) for each instruction of model M, the fields in
;;;; the encoding's order -> the 30-bit instruction (a 15-bit one in bits
;;;; 29-15), or +ENC-REFUSED+ for a field too wide (docs/isa.md,
;;;; "Emitter"). (cdc60-emit code pos insn parcels) puts an instruction's
;;;; parcels at parcel position POS of CODE (60-bit words, as the memory
;;;; holds them: 64 bits big-endian each, parcel 0 the upper) -> the next
;;;; position; a 30-bit instruction does not cross a word (the caller pads
;;;; with passes, CDC60-PAD).

(in-package :isa.cdc60)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders nil :family cdc60 :per-model t :name-fn cdc60-encoder-name :type (unsigned-byte 32) :result-type (unsigned-byte 32) :refuse +enc-refused+)

(defun cdc60-emit (code pos insn parcels)
  "INSN's PARCELS (1 or 2) at parcel POS of CODE (8-byte big-endian words); -> the next parcel position"
  (declare (type (simple-array (unsigned-byte 8) (16384)) code)
           (type (unsigned-byte 32) pos insn) (type (unsigned-byte 8) parcels))
  (if (or (= insn +enc-refused+) (> (+ (logand pos 3) parcels) 4))
      pos
      (let* ((wa (* 8 (ash pos -2)))
             (bits (if (= parcels 2) insn (ash insn -15)))
             (sh (* 15 (- 4 (logand pos 3) parcels)))
             (w 0))
        (declare (type (unsigned-byte 64) w))
        (dotimes (k 8) (setq w (logior (ash w 8) (aref code (+ wa k)))))
        (setq w (logior w (ash bits sh)))
        (dotimes (k 8) (setf (aref code (+ wa k)) (ldb (byte 8 (* 8 (- 7 k))) w)))
        (+ pos parcels))))
