;;;; codewatch.lisp - a store over a word that the recompiler read code from is queued and stops a running block
;;;; (src/sys/gbads/board.lisp, src/sys/gba/bus.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A word of EWRAM and one of IWRAM are marked, a store of each size is made through the CPU's bus, and each line
;;;; printed says of each store how many lines it queued, the stop flag, and the address the queued line is read at.
;;;; Loaded without the build's own switches: a build that has only the interpreter keeps no watch.

(in-package :sys.gba)

(defun watch-queued ()
  (host-write-string " ") (host-write-udec sys.gbads::*code-ndirty*)
  (host-write-string "/") (host-write-udec *code-stored*)
  (host-write-string "/") (host-write-udec sys.gbads::*code-overflow*)
  (when (> sys.gbads::*code-ndirty* 0)
    (host-write-string "@") (host-write-hex (code-line-address (aref sys.gbads::*code-dirty* 0)) 8))
  nil)

(defun watch-store (at bits)
  (declare (type (unsigned-byte 32) at) (type (unsigned-byte 8) bits))
  (setq sys.gbads::*code-ndirty* 0 *code-stored* 0 sys.gbads::*code-overflow* 0)
  (code-mark #x02001200)
  (code-mark #x03001200)
  (case bits
    (8 (arm-bus-write8 at 1))
    (16 (arm-bus-write16 at 1))
    (32 (arm-bus-write32 at 1))
    (t (arm-bus-write64 at 1)))
  (host-write-string " ") (host-write-udec bits) (host-write-string ":")
  (watch-queued))

(defun watch-main ()
  (host-write-string "size: lines queued/stop flag/overflow@line's address") (host-newline)
  ;; EWRAM's word, a mirror of it, the words before and after; IWRAM's the same; ROM, a register, the palette
  (dolist (at '(#x02001200 #x02041200 #x020011F8 #x02001208 #x03001200 #x03009200 #x030011F8 #x03001208
                #x08001200 #x04000000 #x05001200))
    (host-write-hex at 8)
    (loop for bits of-type (unsigned-byte 8) in '(8 16 32 64) do (watch-store at bits))
    (host-newline))
  ;; the bytes and halfwords at both ends of a marked word
  (dolist (at '(#x020011FF #x02001200 #x02001203 #x02001204 #x030011FF #x03001203 #x03001204))
    (host-write-hex at 8) (watch-store at 8) (host-newline))
  ;; a line stored to twice is queued once; an unmarked one is not
  (setq sys.gbads::*code-ndirty* 0 *code-stored* 0 sys.gbads::*code-overflow* 0)
  (code-mark #x02002000)
  (arm-bus-write32 #x02002000 1)
  (arm-bus-write32 #x02002000 2)
  (arm-bus-write32 #x02002100 3)
  (host-write-string "twice") (watch-queued) (host-newline)
  ;; more lines than the queue holds
  (setq sys.gbads::*code-ndirty* 0 *code-stored* 0 sys.gbads::*code-overflow* 0)
  (dotimes (i 65)
    (code-mark (+ #x02003000 (* 4 i)))
    (arm-bus-write32 (+ #x02003000 (* 4 i)) 1)
    (when (>= i 63) (host-write-string "line ") (host-write-udec i) (watch-queued) (host-newline)))
  (setq sys.gbads::*code-ndirty* 0 *code-stored* 0 sys.gbads::*code-overflow* 0)
  (code-all-changed)
  (host-write-string "map changed") (watch-queued) (host-newline)
  nil)

(watch-main)
