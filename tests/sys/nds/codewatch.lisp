;;;; codewatch.lisp - a store over a word that the recompiler read code from is queued and stops a running block
;;;; (src/sys/gbads/board.lisp, src/sys/nds/bus.lisp, bus7.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A word of main memory and one of the ITCM are marked (the ITCM's once at its start, where a block's length
;;;; before it is no address), a store is made by the ARM9, by a DMA and by the ARM7, and each line printed says of
;;;; each how many lines it queued, the stop flag, and the address the queued line is read at. Loaded without the
;;;; build's own switches: a build that has only the interpreter keeps no watch.

(in-package :sys.nds)

(defun watch-queued ()
  (host-write-string " ") (host-write-udec sys.gbads::*code-ndirty*)
  (host-write-string "/") (host-write-udec *code-stored*)
  (host-write-string "/") (host-write-udec sys.gbads::*code-overflow*)
  (when (> sys.gbads::*code-ndirty* 0)
    (host-write-string "@") (host-write-hex (code-line-address (aref sys.gbads::*code-dirty* 0)) 8))
  nil)

(defun watch-store (marked at who bits)
  (declare (type (unsigned-byte 32) marked at) (type (unsigned-byte 8) who bits))
  (setq sys.gbads::*code-ndirty* 0 *code-stored* 0 sys.gbads::*code-overflow* 0)
  (code-mark marked)
  (case who
    (0 (bus-write bits at 1))
    (1 (dma-write bits at 1))
    (t (bus7-write bits at 1)))
  (host-write-string " ") (host-write-udec who) (host-write-string ".") (host-write-udec bits)
  (host-write-string ":")
  (watch-queued))

(defun watch-place (marked at last)
  (declare (type (unsigned-byte 32) marked at) (type (unsigned-byte 8) last))
  (host-write-hex marked 8) (host-write-string " ") (host-write-hex at 8)
  (loop for who of-type (unsigned-byte 8) below last
        do (loop for bits of-type (unsigned-byte 8) in '(8 16 32) do (watch-store marked at who bits)))
  (host-newline)
  nil)

(defun watch-main ()
  (host-write-string "store by 0 ARM9, 1 DMA, 2 ARM7, at each size: lines queued/stop flag/overflow@line's address")
  (host-newline)
  (setq *cp15-control* (logior *cp15-control* (ash 1 18)) *cp15-itcm* (ash 6 1)) ; 32 KiB of ITCM from 0
  ;; main memory, a mirror, the words before and after
  (dolist (at '(#x02001200 #x02401200 #x020011FC #x02001204))
    (watch-place #x02001200 at 3))
  ;; the ITCM, its mirror, the words beside it (the ARM9's alone), and its first word
  (dolist (at '(#x00001200 #x000011FC #x00001204))
    (watch-place #x00001200 at 1))
  (watch-place #x00000000 #x00000000 1)
  (watch-place #x00000010 #x00000010 1)
  (watch-place #x02001200 #x04000000 2)         ; a register, which the ARM7 has fewer of
  (setq sys.gbads::*code-ndirty* 0 *code-stored* 0 sys.gbads::*code-overflow* 0)
  (code-all-changed)
  (host-write-string "map changed") (watch-queued) (host-newline)
  nil)

(watch-main)
